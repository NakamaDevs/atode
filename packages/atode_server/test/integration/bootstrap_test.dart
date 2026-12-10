@TestOn('vm')
library;

import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/bootstrap.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/device_sessions.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

const _legacyToken =
    'legacy-token-of-sixty-four-characters-0123456789abcdef0123456789';

void main() {
  withServerpod('Given the M7 data after the M8 migration', (
    sessionBuilder,
    _,
  ) {
    Session session() => sessionBuilder.build();

    Future<void> insertMigratedRows() async {
      // What the migration SQL writes when link has rows, with the M11
      // columns that the M11 migration fills.
      await session().db.unsafeExecute('''
        INSERT INTO account (id, "createdAt")
          VALUES ('$migratedAccountId', now());
        INSERT INTO client (id, "accountId", label, "createdAt")
          VALUES ('$migratedClientId', '$migratedAccountId', 'Migrated client', now());
        INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags,
            favorite, source, "accountId", "clientId", "readChangedAt",
            "archivedChangedAt", "tagsChangedAt", "favoriteChangedAt",
            "changeSeq")
          VALUES ('https://example.com/m', 'https://example.com/m', 'm', now(),
            '[]', false, 'chromeExtension', '$migratedAccountId',
            '$migratedClientId', now(), now(), now(), now(),
            nextval('link_id_seq'));
      ''');
    }

    Future<Map<String, int>> counts() async => {
      for (final table in ['account', 'client', 'api_token', 'link'])
        table:
            (await session().db.unsafeQuery('SELECT count(*) FROM $table'))
                    .single
                    .single!
                as int,
    };

    test('M8-AC17: the owner claims the migrated account and token', () async {
      await insertMigratedRows();
      await bootstrapOwner(
        session(),
        legacyToken: _legacyToken,
        owner: const Owner(githubUserId: 303818, githubLogin: 'owner'),
      );

      final account = await AccountRow.db.findById(
        session(),
        migratedAccountId,
      );
      expect(account?.githubUserId, 303818);
      expect(account?.githubLogin, 'owner');
      final tokenOwner = await Accounts(session())
          .authenticateToken(_legacyToken);
      expect(tokenOwner?.accountId, migratedAccountId);
      expect(tokenOwner?.clientId, migratedClientId);

      final before = await counts();
      await bootstrapOwner(
        session(),
        legacyToken: _legacyToken,
        owner: const Owner(githubUserId: 303818, githubLogin: 'owner'),
      );
      expect(await counts(), before);
      expect(before, {'account': 1, 'client': 1, 'api_token': 1, 'link': 1});
    });

    group('GH-54: the M7 token does not come back', () {
      const owner = Owner(githubUserId: 303818, githubLogin: 'owner');
      Future<void> bootstrap() =>
          bootstrapOwner(session(), legacyToken: _legacyToken, owner: owner);

      test('the own token of the server is not traded and has no idle '
          'limit', () async {
        await bootstrap();
        final result = await DeviceSessions(session()).start(_legacyToken);
        expect(result, (tokens: null, keep: true));
        final later = DateTime.now().toUtc().add(const Duration(days: 400));
        await cleanUp(session(), now: later);
        expect(
          await Accounts(session()).authenticateToken(_legacyToken, now: later),
          isNotNull,
        );
        expect((await counts())['api_token'], 1);
      });

      test('after a revoke and a cleanup 30 days later', () async {
        await bootstrap();
        final found = await Accounts(session()).authenticateToken(_legacyToken);
        await Accounts(session())
            .revokeClient(found!.accountId, found.clientId);
        await cleanUp(
          session(),
          now: DateTime.now().toUtc().add(const Duration(days: 31)),
        );
        await bootstrap();
        expect(
          await Accounts(session()).authenticateToken(_legacyToken),
          isNull,
        );
        expect((await counts())['api_token'], 0);
      });

      test('a token from before GH-54 marks its client at start', () async {
        await bootstrap();
        await session().db.unsafeExecute('UPDATE client SET "seedHash" = NULL');
        await bootstrap();
        final client = (await ClientRow.db.find(session())).single;
        expect(client.seedHash, hashToken(_legacyToken));
        expect((await counts())['api_token'], 1);
      });
    });

    test(
      'M8-AC17: on a new database the owner gets a migrated client',
      () async {
        await bootstrapOwner(
          session(),
          legacyToken: _legacyToken,
          owner: const Owner(githubUserId: 303818, githubLogin: 'owner'),
        );
        final tokenOwner = await Accounts(session())
            .authenticateToken(_legacyToken);
        final client = await ClientRow.db.findById(
          session(),
          tokenOwner!.clientId,
        );
        expect(client?.label, 'Migrated client');
        final account = await AccountRow.db.findById(
          session(),
          client!.accountId,
        );
        expect(account?.githubUserId, 303818);
      },
    );

    test('M8-AC17: an owner who already signed in keeps the account', () async {
      final existing = await Accounts(session())
          .findOrCreate(githubUserId: 303818, githubLogin: 'owner');
      // The owner saved the same page with a new client before the merge.
      final own = await Accounts(session()).createClient(existing.id!, 'New');
      await session().db.unsafeExecute('''
        INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags,
            favorite, source, "accountId", "clientId", "readChangedAt",
            "archivedChangedAt", "tagsChangedAt", "favoriteChangedAt",
            "changeSeq")
          VALUES ('https://example.com/m', 'https://example.com/m', 'own',
            now(), '[]', false, 'chromeExtension', '${existing.id}',
            '${own.client.id}', now(), now(), now(), now(),
            nextval('link_id_seq'));
      ''');
      await insertMigratedRows();
      Future<void> bootstrap() => bootstrapOwner(
        session(),
        legacyToken: _legacyToken,
        owner: const Owner(githubUserId: 303818, githubLogin: 'owner'),
      );
      await bootstrap();

      final tokenOwner = await Accounts(session())
          .authenticateToken(_legacyToken);
      expect(tokenOwner?.accountId, existing.id);
      final links = await LinkRow.db.find(session());
      expect(
        [for (final l in links) l.normalizedUrl],
        ['https://example.com/m'],
      );
      expect(links.single.accountId, existing.id);
      expect(
        await AccountRow.db.findById(session(), migratedAccountId),
        isNull,
      );

      final before = await counts();
      await bootstrap();
      expect(await counts(), before, reason: 'a second start changes nothing');
    });

    test('M8-AC18: no legacy token, no migrated client', () async {
      await bootstrapOwner(session(), legacyToken: null, owner: null);
      expect(await counts(), {
        'account': 0,
        'client': 0,
        'api_token': 0,
        'link': 0,
      });
    });
  });
}
