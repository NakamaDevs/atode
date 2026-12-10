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
/// A client that the server gave its own token at start stays
/// (`seedHash`): it stops the server from making that token again at its
/// next start. That token has no idle limit, so it stays too.
Future<CleanupCount> cleanUp(Session session, {DateTime? now}) async {
  final limit = (now ?? DateTime.now().toUtc()).subtract(idleLimit);
  final parameters = QueryParameters.named({'limit': limit});
  return session.db.transaction((transaction) async {
    Future<int> run(String sql) => session.db.unsafeExecute(
      sql,
      parameters: parameters,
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
    final clients = await run(
      'DELETE FROM client c WHERE c."seedHash" IS NULL AND ('
      'c."revokedAt" <= @limit OR (c."revokedAt" IS NULL '
      'AND NOT EXISTS (SELECT 1 FROM api_token t WHERE t."clientId" = c.id) '
      'AND NOT EXISTS '
      '(SELECT 1 FROM device_session d WHERE d."clientId" = c.id)))',
    );
    return (
      deviceSessions: deviceSessions,
      apiTokens: apiTokens,
      webSessions: webSessions,
      clients: clients,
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
