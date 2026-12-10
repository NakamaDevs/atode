import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import 'accounts.dart';

/// The placeholder account that the M8 migration makes when `link` has
/// rows. [bootstrapOwner] claims it for the owner.
final migratedAccountId = UuidValue.fromString(
  '00000000-0000-4000-8000-000000000001',
);

/// The "Migrated client" of the placeholder account. The M7 links belong to
/// it, and the M7 env-file token becomes its token.
final migratedClientId = UuidValue.fromString(
  '00000000-0000-4000-8000-000000000002',
);

/// The label of the client that holds the M7 token.
const migratedClientLabel = 'Migrated client';

/// The GitHub user who owns the M7 data.
final class Owner {
  const Owner({required this.githubUserId, required this.githubLogin});

  final int githubUserId;
  final String githubLogin;
}

/// The owner in the test run mode, when the environment names none. Like
/// the committed test token, it exists only for tests.
const testOwner = Owner(githubUserId: 1, githubLogin: 'atode-test-owner');

/// Reads the owner from `ATODE_OWNER_GITHUB_ID` and
/// `ATODE_OWNER_GITHUB_LOGIN` in [environment].
///
/// Returns null when there is no [legacyToken]. Throws [StateError] when
/// there is a legacy token but no valid owner, except in the test run mode,
/// which falls back on [testOwner].
Owner? readOwner(
  Map<String, String> environment, {
  required String? legacyToken,
  required String runMode,
}) {
  if (legacyToken == null) return null;
  final id = environment['ATODE_OWNER_GITHUB_ID'];
  final login = environment['ATODE_OWNER_GITHUB_LOGIN'];
  if (id == null && login == null && runMode == 'test') return testOwner;
  final githubUserId = int.tryParse(id ?? '');
  if (githubUserId == null ||
      githubUserId <= 0 ||
      login == null ||
      login.isEmpty) {
    throw StateError(
      'The atodeApiToken password is set, so the server needs the owner of '
      'the M7 data: set ATODE_OWNER_GITHUB_ID to the numeric GitHub user id '
      'and ATODE_OWNER_GITHUB_LOGIN to the login.',
    );
  }
  return Owner(githubUserId: githubUserId, githubLogin: login);
}

/// Moves the M7 data to the owner's account (M8-AC17). It runs at every
/// start and changes nothing the second time.
///
/// - The owner claims the placeholder account of the migration, or, when
///   the owner already has an account, the placeholder's clients and links
///   move to it and the placeholder is deleted.
/// - The hash of [legacyToken] becomes a token of the owner's
///   "Migrated client", which is created when it does not exist.
Future<void> bootstrapOwner(
  Session session, {
  required String? legacyToken,
  required Owner? owner,
}) async {
  if (legacyToken == null || owner == null) return;
  await session.db.transaction((transaction) async {
    final account = await _claimAccount(session, owner, transaction);
    final hash = hashToken(legacyToken);
    // A client that got this token at an earlier start. Its token can be
    // gone: traded for a device session, revoked, or idle (GH-54). The
    // server must not make it again.
    final seeded = await ClientRow.db.findFirstRow(
      session,
      where: (t) => t.seedHash.equals(hash),
      transaction: transaction,
    );
    if (seeded != null) return;
    final existing = await ApiTokenRow.db.findFirstRow(
      session,
      where: (t) => t.tokenHash.equals(hash),
      include: ApiTokenRow.include(client: ClientRow.include()),
      transaction: transaction,
    );
    if (existing != null) {
      // A token from before GH-54: mark its client now.
      await ClientRow.db.updateRow(
        session,
        existing.client!.copyWith(seedHash: hash),
        columns: (t) => [t.seedHash],
        transaction: transaction,
      );
      return;
    }
    var client = await ClientRow.db.findFirstRow(
      session,
      where: (t) =>
          t.accountId.equals(account.id) &
          t.label.equals(migratedClientLabel) &
          t.revokedAt.equals(null),
      orderBy: (t) => t.createdAt,
      transaction: transaction,
    );
    client ??= await ClientRow.db.insertRow(
      session,
      ClientRow(
        accountId: account.id!,
        label: migratedClientLabel,
        createdAt: DateTime.now().toUtc(),
      ),
      transaction: transaction,
    );
    await ClientRow.db.updateRow(
      session,
      client.copyWith(seedHash: hash),
      columns: (t) => [t.seedHash],
      transaction: transaction,
    );
    await Accounts(session)
        .addToken(client.id!, legacyToken, transaction: transaction);
  });
}

Future<AccountRow> _claimAccount(
  Session session,
  Owner owner,
  Transaction transaction,
) async {
  final accounts = Accounts(session);
  final placeholder = await AccountRow.db.findById(
    session,
    migratedAccountId,
    transaction: transaction,
  );
  final unclaimed = placeholder != null && placeholder.githubUserId == null;
  final ownAccount = await AccountRow.db.findFirstRow(
    session,
    where: (t) => t.githubUserId.equals(owner.githubUserId),
    transaction: transaction,
  );
  if (unclaimed && ownAccount == null) {
    return AccountRow.db.updateRow(
      session,
      placeholder.copyWith(
        githubUserId: owner.githubUserId,
        githubLogin: owner.githubLogin,
      ),
      transaction: transaction,
    );
  }
  final account = await accounts.findOrCreate(
    githubUserId: owner.githubUserId,
    githubLogin: owner.githubLogin,
    transaction: transaction,
  );
  if (unclaimed) {
    // The owner signed in before the claim. Their links win on a duplicate
    // key; a placeholder link with the same key is dropped.
    await session.db.unsafeExecute(
      'DELETE FROM link p USING link o '
      'WHERE p."accountId" = @placeholder AND o."accountId" = @owner '
      'AND p."normalizedUrl" = o."normalizedUrl"',
      parameters: QueryParameters.named({
        'placeholder': migratedAccountId.uuid,
        'owner': account.id!.uuid,
      }),
      transaction: transaction,
    );
    for (final table in ['client', 'link']) {
      await session.db.unsafeExecute(
        'UPDATE $table SET "accountId" = @owner '
        'WHERE "accountId" = @placeholder',
        parameters: QueryParameters.named({
          'placeholder': migratedAccountId.uuid,
          'owner': account.id!.uuid,
        }),
        transaction: transaction,
      );
    }
    await AccountRow.db.deleteRow(
      session,
      placeholder,
      transaction: transaction,
    );
  }
  return account;
}
