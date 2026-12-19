import 'dart:async';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'device_sessions.dart';

/// How often the server runs [cleanUp] (GH54-AC17).
const cleanupInterval = Duration(hours: 24);

/// How many rows one [cleanUp] deleted.
typedef CleanupCount = ({
  int deviceSessions,
  int apiTokens,
  int webSessions,
  int clients,
  int signedOut,
  int signIn,
});

/// Deletes the rows that can never work again (GH54-AC15), so the tables
/// follow the number of devices in use:
///
/// - device sessions and `atode_` tokens with no use for [idleLimit],
/// - `atode_` tokens that an earlier version marked revoked,
/// - web sessions with no use for [idleLimit] (an admin session ends
///   sooner, and its row goes here too),
/// - clients revoked [idleLimit] ago or more,
/// - clients that are not revoked and have no token and no session.
///
/// A link names the client that saved it, and the database does not delete
/// a client that a link names. Such a client stays. When it has no token
/// and no session, the cleanup marks it revoked, so the device list shows
/// it as signed out (`signedOut` in the count).
///
/// A client that the server gave its own token at start stays
/// (`seedHash`): it stops the server from making that token again at its
/// next start. That token has no idle limit, so it stays too.
Future<CleanupCount> cleanUp(Session session, {DateTime? now}) async {
  final time = now ?? DateTime.now().toUtc();
  final limit = time.subtract(idleLimit);
  return session.db.transaction((transaction) async {
    // The driver refuses a value that the statement does not name.
    Future<int> run(String sql) => session.db.unsafeExecute(
      sql,
      parameters: QueryParameters.named({
        if (sql.contains('@limit')) 'limit': limit,
        if (sql.contains('@now')) 'now': time,
      }),
      transaction: transaction,
    );
    final deviceSessions = await run(
      'DELETE FROM device_session WHERE "lastUsedAt" <= @limit',
    );
    final apiTokens = await run(
      'DELETE FROM api_token t WHERE t."revokedAt" IS NOT NULL '
      'OR (coalesce(t."lastUsedAt", t."createdAt") <= @limit '
      'AND NOT EXISTS (SELECT 1 FROM client c '
      'WHERE c.id = t."clientId" AND c."seedHash" = t."tokenHash"))',
    );
    final webSessions = await run(
      'DELETE FROM web_session '
      'WHERE coalesce("lastUsedAt", "createdAt") <= @limit',
    );
    const noCredential =
        'NOT EXISTS (SELECT 1 FROM api_token t WHERE t."clientId" = c.id) '
        'AND NOT EXISTS '
        '(SELECT 1 FROM device_session d WHERE d."clientId" = c.id)';
    const hasLink = 'EXISTS (SELECT 1 FROM link l WHERE l."clientId" = c.id)';
    final clients = await run(
      'DELETE FROM client c WHERE c."seedHash" IS NULL AND NOT $hasLink '
      'AND (c."revokedAt" <= @limit '
      'OR (c."revokedAt" IS NULL AND $noCredential))',
    );
    final signedOut = await run(
      'UPDATE client c SET "revokedAt" = @now WHERE c."seedHash" IS NULL '
      'AND c."revokedAt" IS NULL AND $hasLink AND $noCredential',
    );
    // The rows of ended sign-ins (GH-53): hand-off requests and invites
    // that are a day past their use or their end. A challenge works for 10
    // minutes at most, and a call without a sign-in makes one, so it goes
    // after one hour.
    final dayAgo = time.subtract(const Duration(days: 1));
    Future<int> old(String sql) => session.db.unsafeExecute(
      sql,
      parameters: QueryParameters.named({'day': dayAgo}),
      transaction: transaction,
    );
    final signIn =
        await session.db.unsafeExecute(
          'DELETE FROM auth_challenge WHERE "createdAt" <= @hour',
          parameters: QueryParameters.named({
            'hour': time.subtract(const Duration(hours: 1)),
          }),
          transaction: transaction,
        ) +
        await old(
          'DELETE FROM authorization_request WHERE "createdAt" <= @day',
        ) +
        await old(
          'DELETE FROM invite WHERE "usedAt" <= @day '
          'OR "canceledAt" <= @day OR "expiresAt" <= @day',
        );
    // The rows with no foreign key that outlive a deleted account
    // (GH-105): a call that ran during the deletion can leave one.
    for (final table in ['auth_challenge', 'authorization_request', 'invite']) {
      await run(
        'DELETE FROM $table r WHERE r."accountId" IS NOT NULL AND NOT EXISTS '
        '(SELECT 1 FROM account a WHERE a.id = r."accountId")',
      );
    }
    // The MCP clients that nobody uses (GH51-AC10): a registered client
    // with no session a day after its registration, and a metadata
    // document with no session a day after its last fetch.
    await old(
      'DELETE FROM oauth_client o '
      'WHERE coalesce(o."fetchedAt", o."createdAt") <= @day '
      'AND NOT EXISTS (SELECT 1 FROM client c '
      'WHERE c."oauthClientId" = o."clientId")',
    );
    // The rows of the recovery email (GH55-AC20): the count of sent
    // messages, and address checks past their end.
    await old('DELETE FROM email_send WHERE "createdAt" <= @day');
    await session.db.unsafeExecute(
      'DELETE FROM email_verification WHERE "expiresAt" <= @now',
      parameters: QueryParameters.named({'now': time}),
      transaction: transaction,
    );
    return (
      signIn: signIn,
      deviceSessions: deviceSessions,
      apiTokens: apiTokens,
      webSessions: webSessions,
      clients: clients,
      signedOut: signedOut,
    );
  });
}

/// Runs [cleanUp] on a new session of [pod]. A failure, such as a server
/// that has stopped, writes one line to standard error and nothing more
/// (GH54-AC17).
Future<void> runCleanup(Serverpod pod) async {
  try {
    final session = await pod.createSession(enableLogging: false);
    try {
      await cleanUp(session);
    } finally {
      await session.close();
    }
  } on Object catch (error) {
    stderr.writeln('WARNING Could not clean up: ${error.runtimeType}');
  }
}
