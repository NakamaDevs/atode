import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import '../links/postgres_link_store.dart';

/// Thrown when the account holds the server's own token (`seedHash`).
///
/// The server makes that token, and its account, again at its next start
/// (`bootstrap.dart`). So a deletion here would not last. The operator
/// removes the token from the server settings first.
class AccountHasServerToken implements Exception {
  const AccountHasServerToken();
}

/// The number of rows that one [deleteAccount] removed, for each table.
typedef DeletionCount = Map<String, int>;

/// The Postgres error code of a deadlock.
const _deadlock = '40P01';

/// The rows that name an account with no foreign key, so the database does
/// not delete them with it.
const _loose = ['auth_challenge', 'authorization_request', 'invite'];

/// Deletes the account [accountId] and all its data from the database, in
/// one transaction. Nothing stays as a tombstone or a disabled row.
///
/// The transaction holds the write lock of the `link` table, and then the
/// lock of the account row. So a link or article write of the account waits
/// and then finds no account, and no new client, session, or passkey comes
/// (GH105-AC11). It deletes, in order:
///
/// - the links, tombstones included; each article goes with its link
///   (`ON DELETE CASCADE`);
/// - the rows that name the account with no foreign key: the backup
///   reports, the pending sign-in challenges, the sign-in requests of apps,
///   and the invites that the account used;
/// - the account. The database deletes with it the clients and, through
///   them, the tokens, the device sessions, and the backup reports; and
///   the web sessions, the passkeys, the recovery code, and the email rows.
///
/// A sign-in call that ran at the same time can write a row with no foreign
/// key after its turn. So those tables get a second pass after the commit,
/// and the daily cleanup takes any later row.
///
/// The invites that the account made stay, with no maker: they belong to
/// the server, and another person can still use one.
///
/// A sign-in can hold a row that the deletion needs, and wait for the
/// account. The database then stops one of the two. When it stops the
/// deletion, nothing is deleted yet, and the deletion runs again.
///
/// Returns the count for each table, or null when there is no such
/// account. Throws [AccountHasServerToken] for the account of the server's
/// own token.
Future<DeletionCount?> deleteAccount(
  Session session,
  UuidValue accountId,
) async {
  final parameters = QueryParameters.named({'account': accountId.uuid});
  Future<int> run(String sql, [Transaction? transaction]) => session.db
      .unsafeExecute(sql, parameters: parameters, transaction: transaction);

  Future<DeletionCount?> attempt() => PostgresLinkStore.writeLocked(session, (
    transaction,
  ) async {
    final account = await session.db.unsafeQuery(
      'SELECT 1 FROM account WHERE id = @account::uuid FOR UPDATE',
      parameters: parameters,
      transaction: transaction,
    );
    if (account.isEmpty) return null;
    final seeded = await ClientRow.db.count(
      session,
      where: (t) => t.accountId.equals(accountId) & t.seedHash.notEquals(null),
      transaction: transaction,
    );
    if (seeded > 0) throw const AccountHasServerToken();

    const clients = 'SELECT id FROM client WHERE "accountId" = @account::uuid';
    final count = <String, int>{
      'article': await run(
        'DELETE FROM article WHERE "linkId" IN '
        '(SELECT id FROM link WHERE "accountId" = @account::uuid)',
        transaction,
      ),
      'authorization_request of a client': await run(
        'DELETE FROM authorization_request WHERE "issuedClientId" IN '
        '($clients)',
        transaction,
      ),
      'invite createdBy': await run(
        'UPDATE invite SET "createdBy" = NULL '
        'WHERE "createdBy" = @account::uuid',
        transaction,
      ),
      for (final table in ['api_token', 'device_session'])
        table: await run(
          'DELETE FROM $table WHERE "clientId" IN ($clients)',
          transaction,
        ),
    };
    for (final table in [
      'link',
      'backup_report',
      ..._loose,
      'web_session',
      'passkey',
      'recovery_code',
      'email_send',
      'email_verification',
      'client',
    ]) {
      count[table] = await run(
        'DELETE FROM $table WHERE "accountId" = @account::uuid',
        transaction,
      );
    }
    count['account'] = await run(
      'DELETE FROM account WHERE id = @account::uuid',
      transaction,
    );
    return count;
  });

  DeletionCount? count;
  for (var left = 3; ; left--) {
    try {
      count = await attempt();
      break;
    } on DatabaseQueryException catch (error) {
      if (error.code != _deadlock || left == 0) rethrow;
    }
  }
  if (count == null) return null;
  for (final table in _loose) {
    await run('DELETE FROM $table WHERE "accountId" = @account::uuid');
  }
  return count;
}
