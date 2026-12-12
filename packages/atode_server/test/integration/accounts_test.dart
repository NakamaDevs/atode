@TestOn('vm')
library;

import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  withServerpod('Given accounts, clients, and tokens', (sessionBuilder, _) {
    Accounts accounts() => Accounts(sessionBuilder.build());

    test('M8-AC1: the unique indexes', () async {
      final result = await sessionBuilder.build().db.unsafeQuery('''
        SELECT c.relname, string_agg(a.attname, ',' ORDER BY a.attname)
        FROM pg_index i
        JOIN pg_class c ON c.oid = i.indrelid
        JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(i.indkey)
        WHERE c.relname IN ('link', 'account', 'api_token', 'web_session')
          AND i.indisunique AND NOT i.indisprimary
        GROUP BY c.relname, i.indexrelid
        ORDER BY c.relname, 2
      ''');
      expect(
        [for (final row in result) '${row[0]}(${row[1]})'],
        [
          // GH-55: one verified recovery email, one account.
          'account(email)',
          'account(githubUserId)',
          // GH-53: the WebAuthn user handle of a passkey account.
          'account(userHandle)',
          'api_token(tokenHash)',
          'link(accountId,normalizedUrl)',
          'web_session(sessionHash)',
        ],
      );
    });

    test(
      'M8-AC2: a new client gets a token whose hash only is stored',
      () async {
        final account = await accounts().findOrCreate(
          githubUserId: 101,
          githubLogin: 'ada',
        );
        final created = await accounts().createClient(account.id!, 'Laptop');
        expect(looksLikeToken(created.token), isTrue);
        expect(created.client.label, 'Laptop');
        final rows = await ApiTokenRow.db.find(
          sessionBuilder.build(),
          where: (t) => t.clientId.equals(created.client.id),
        );
        expect([for (final r in rows) r.tokenHash], [hashToken(created.token)]);
        final owner = await accounts().authenticateToken(created.token);
        expect(owner?.accountId, account.id);
        expect(owner?.clientId, created.client.id);
      },
    );

    group('M8-AC5: a token that does not authenticate', () {
      late NewClient created;
      setUp(() async {
        final account = await accounts().findOrCreate(
          githubUserId: 102,
          githubLogin: 'grace',
        );
        created = await accounts().createClient(account.id!, 'Phone');
      });

      test('an unknown token', () async {
        expect(await accounts().authenticateToken(generateToken()), isNull);
        expect(await accounts().authenticateToken('not-a-token'), isNull);
      });

      test('a revoked token', () async {
        final token = await ApiTokenRow.db.findFirstRow(
          sessionBuilder.build(),
          where: (t) => t.tokenHash.equals(hashToken(created.token)),
        );
        await ApiTokenRow.db.updateRow(
          sessionBuilder.build(),
          token!.copyWith(revokedAt: DateTime.now().toUtc()),
        );
        expect(await accounts().authenticateToken(created.token), isNull);
      });

      test('a token on a revoked client', () async {
        await ClientRow.db.updateRow(
          sessionBuilder.build(),
          created.client.copyWith(revokedAt: DateTime.now().toUtc()),
        );
        expect(await accounts().authenticateToken(created.token), isNull);
      });
    });

    test('M8-AC5: lastUsedAt is written at most once a minute', () async {
      final account = await accounts().findOrCreate(
        githubUserId: 103,
        githubLogin: 'linus',
      );
      final created = await accounts().createClient(account.id!, 'Desk');
      Future<DateTime?> lastUsed() async => (await ApiTokenRow.db.findFirstRow(
        sessionBuilder.build(),
        where: (t) => t.tokenHash.equals(hashToken(created.token)),
      ))!.lastUsedAt;

      final t0 = DateTime.utc(2026, 12, 7, 12);
      await accounts().authenticateToken(created.token, now: t0);
      expect(await lastUsed(), t0);
      await accounts().authenticateToken(
        created.token,
        now: t0.add(const Duration(seconds: 59)),
      );
      expect(await lastUsed(), t0);
      final t1 = t0.add(const Duration(seconds: 61));
      await accounts().authenticateToken(created.token, now: t1);
      expect(await lastUsed(), t1);
    });
  });
}
