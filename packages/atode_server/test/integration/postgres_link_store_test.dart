@TestOn('vm')
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  // M2-AC13 overlaps transactions, which serverpod_test allows only with
  // rollbacks off. So each store starts from an emptied table instead.
  withServerpod(
    'M4-AC14, M8-AC6: PostgresLinkStore of one account',
    rollbackDatabase: RollbackDatabase.disabled,
    (sessionBuilder, endpoints) {
      tearDownAll(() async {
        await LinkRow.db.deleteWhere(
          sessionBuilder.build(),
          where: (t) => t.id.notEquals(null),
        );
      });

      tearDownAll(() async {
        await LinkRow.db.deleteWhere(
          sessionBuilder.build(),
          where: (t) => t.id.notEquals(null),
        );
        await AccountRow.db.deleteWhere(
          sessionBuilder.build(),
          where: (t) => t.id.notEquals(null),
        );
      });

      // M8-AC6: every store is one account's. Each run also gives a second
      // account a link with the same key, which must never show.
      var run = 0;
      linkStoreContract(() async {
        final session = sessionBuilder.build();
        await LinkRow.db.deleteWhere(
          session,
          where: (t) => t.id.notEquals(null),
        );
        run++;
        final accounts = Accounts(session);
        Future<PostgresLinkStore> storeOf(int githubUserId) async {
          final account = await accounts.findOrCreate(
            githubUserId: githubUserId,
            githubLogin: 'user$githubUserId',
          );
          final created = await accounts.createClient(account.id!, 'Store');
          return PostgresLinkStore(
            session,
            accountId: account.id!,
            clientId: created.client.id!,
          );
        }

        final other = await storeOf(1000000 + run);
        await other.save(
          Link.capture(
            url: 'https://example.com/a',
            title: 'Other account',
            savedAt: DateTime.utc(2030),
            source: LinkSource.manual,
          ),
        );
        return _HidesOther(await storeOf(2000000 + run), other);
      });

      test('M10-AC6: listOf reads one account without a client', () async {
        final session = sessionBuilder.build();
        final accounts = Accounts(session);
        Future<PostgresLinkStore> storeOf(int githubUserId) async {
          final account = await accounts.findOrCreate(
            githubUserId: githubUserId,
            githubLogin: 'reader$githubUserId',
          );
          final created = await accounts.createClient(account.id!, 'Reader');
          return PostgresLinkStore(
            session,
            accountId: account.id!,
            clientId: created.client.id!,
          );
        }

        Link link(String path, int day) => Link.capture(
          url: 'https://example.com/$path',
          title: path,
          savedAt: DateTime.utc(2030, 1, day),
          source: LinkSource.manual,
        );
        final mine = await storeOf(3000000);
        final other = await storeOf(3000001);
        await mine.saveAll([link('old', 1), link('new', 2)]);
        await other.save(link('other', 3));

        final listed = await PostgresLinkStore.listOf(
          session,
          accountId: mine.accountId,
          includeArchived: true,
          limit: 1,
        );
        expect([for (final l in listed) l.title], ['new']);
        expect(
          await PostgresLinkStore.listOf(session, accountId: mine.accountId),
          await mine.list(),
        );
      });
    },
  );
}

/// The store under test. After each call it checks that the other
/// account's link is still there and unchanged, so a store that leaks or
/// writes across accounts fails the contract.
final class _HidesOther implements LinkStore {
  _HidesOther(this._store, this._other);

  final PostgresLinkStore _store;
  final PostgresLinkStore _other;

  Future<T> _checked<T>(Future<T> Function() body) async {
    final result = await body();
    final others = await _other.list(includeArchived: true);
    if (others.length != 1 || others.single.title != 'Other account') {
      throw StateError('The other account changed: $others');
    }
    return result;
  }

  @override
  Future<SaveResult> save(Link link) => _checked(() => _store.save(link));

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) =>
      _checked(
        () => _store.list(includeArchived: includeArchived, limit: limit),
      );

  @override
  Future<Link?> find(String normalizedUrl) =>
      _checked(() => _store.find(normalizedUrl));

  @override
  Future<void> update(Link link) => _checked(() => _store.update(link));

  @override
  Future<bool> delete(String normalizedUrl) =>
      _checked(() => _store.delete(normalizedUrl));
}
