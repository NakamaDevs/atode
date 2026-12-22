@TestOn('vm')
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;
import 'package:serverpod/serverpod.dart' show UuidValue;
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

DateTime day(int d, [int hour = 0]) => DateTime.utc(2026, 12, d, hour);

Link link(String path, {int saved = 1, String title = ''}) => Link.capture(
  url: 'https://example.com/$path',
  title: title.isEmpty ? path : title,
  savedAt: day(saved),
  source: LinkSource.chromeExtension,
);

LinkState created(String path, {int saved = 1}) =>
    LinkState.created(link(path, saved: saved));

LinkState read(LinkState state, int at) =>
    state.copyWith(link: state.link.markRead(day(at)), readChangedAt: day(at));

LinkState deleted(LinkState state, int at) =>
    state.copyWith(deletedAt: day(at));

void main() {
  withServerpod('Given the M11 link endpoint', (unauthenticated, endpoints) {
    late TestSessionBuilder alice;
    late TestSessionBuilder bob;
    late UuidValue aliceAccount;
    late UuidValue aliceClient;

    Future<TestSessionBuilder> client(int githubId, String login) async {
      final accounts = Accounts(unauthenticated.build());
      final account = await accounts.findOrCreate(
        githubUserId: githubId,
        githubLogin: login,
      );
      final made = await accounts.createClient(account.id!, '$login client');
      return unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          made.client.accountId.uuid,
          {},
          authId: made.client.id!.uuid,
        ),
      );
    }

    setUp(() async {
      alice = await client(7, 'alice');
      bob = await client(8, 'bob');
      final info = alice.build().authenticated;
      aliceAccount = UuidValue.withValidation(info!.userIdentifier);
      aliceClient = UuidValue.withValidation(info.authId);
    });

    Future<List<LinkState>> update(
      TestSessionBuilder who,
      List<LinkState> states,
    ) async => [
      for (final data in await endpoints.link.update(who, [
        for (final s in states) s.toData(),
      ]))
        data.toState(),
    ];

    Future<void> save(TestSessionBuilder who, List<Link> links) =>
        endpoints.link.save(who, [for (final l in links) l.toData()]);

    Future<List<LinkState>> allChanges(TestSessionBuilder who) async => [
      for (final data in (await endpoints.link.changes(who, null, 500)).states)
        data.toState(),
    ];

    Future<List<Link>> allListed(TestSessionBuilder who) async => [
      for (final data in (await endpoints.link.list(who, null, 500)).links)
        data.toLink(),
    ];

    Future<LinkRow> row(String path, {UuidValue? account}) async =>
        (await LinkRow.db.findFirstRow(
          alice.build(),
          where: (t) =>
              t.accountId.equals(account ?? aliceAccount) &
              t.normalizedUrl.equals(link(path).normalizedUrl),
        ))!;

    PostgresLinkStore store() => PostgresLinkStore(
      alice.build(),
      accountId: aliceAccount,
      clientId: aliceClient,
    );

    test('M11-AC5: a later clock changes the row and its changeSeq', () async {
      await save(alice, [link('a')]);
      final before = await row('a');
      expect(before.changeSeq, greaterThan(0));
      expect(before.readChangedAt, day(1));

      final merged = await update(alice, [read(created('a'), 3)]);
      expect(merged.single.link.readAt, day(3));
      expect(merged.single.readChangedAt, day(3));
      final after = await row('a');
      expect(after.readAt, day(3));
      expect(after.readChangedAt, day(3));
      expect(after.changeSeq, greaterThan(before.changeSeq));

      final again = await update(alice, [created('a')]);
      expect(again.single.link.readAt, day(3));
      expect((await row('a')).changeSeq, after.changeSeq);
    });

    test(
      'M11-AC6: a state for an unknown key is stored, also a tombstone',
      () async {
        final live = read(created('a'), 2);
        final gone = deleted(created('b'), 3);
        expect(await update(alice, [live, gone]), [live, gone]);
        expect(await allChanges(alice), [live, gone]);
        expect(await allListed(alice), [live.link]);
      },
    );

    test('M11-AC7: a tombstone hides the link from list and find', () async {
      await save(alice, [link('a'), link('b')]);
      final merged = await update(alice, [deleted(created('a'), 4)]);
      expect(merged.single.deletedAt, day(4));
      expect(await allListed(alice), [link('b')]);
      expect(await store().find(link('a').normalizedUrl), isNull);
      final changes = await allChanges(alice);
      expect(changes.last.key, link('a').normalizedUrl);
      expect(changes.last.isDeleted, isTrue);
      expect((await row('a')).deletedAt, day(4));
    });

    group('M11-AC8: a refused update changes nothing', () {
      Future<void> refused(List<LinkStateData> states) async {
        await save(alice, [link('a')]);
        final before = await row('a');
        await expectLater(
          endpoints.link.update(alice, states),
          throwsA(isA<InvalidUpdateRequest>()),
        );
        final after = await row('a');
        expect(after.readAt, before.readAt);
        expect(after.changeSeq, before.changeSeq);
      }

      test('more than 100 states', () async {
        await refused([
          read(created('a'), 2).toData(),
          for (var i = 0; i < 100; i++) created('n$i').toData(),
        ]);
      });

      test('a clock before savedAt', () async {
        final data = read(created('a'), 2).toData();
        await refused([
          data,
          created('b', saved: 5).toData().copyWith(readChangedAt: day(4)),
        ]);
      });

      test('a deletedAt before savedAt', () async {
        await refused([
          read(created('a'), 2).toData(),
          created('b', saved: 5).toData().copyWith(deletedAt: day(4)),
        ]);
      });

      test('a link that atode_core rejects', () async {
        final bad = created('b').toData();
        await refused([
          read(created('a'), 2).toData(),
          bad.copyWith(link: bad.link.copyWith(source: 'carrierPigeon')),
        ]);
      });
    });

    test(
      'M11-AC8: a clock far in the future is set to the server clock',
      () async {
        final now = DateTime.now().toUtc();
        final future = now.add(const Duration(days: 1));
        final state = created('a').copyWith(
          link: link('a').copyWith(favorite: true),
          favoriteChangedAt: future,
        );
        final merged = (await update(alice, [state])).single;
        expect(merged.link.favorite, isTrue);
        expect(merged.favoriteChangedAt.isBefore(future), isTrue);
        expect(
          merged.favoriteChangedAt.difference(now).inMinutes.abs(),
          lessThan(5),
        );
      },
    );

    test(
      'M11-AC8: a clock past the limit is never set before a kept savedAt',
      () async {
        final now = DateTime.now().toUtc();
        final saved = now.add(const Duration(minutes: 4));
        final base = Link.capture(
          url: 'https://example.com/fast',
          title: 'fast',
          savedAt: saved,
          source: LinkSource.chromeExtension,
        );
        final read = now.add(const Duration(days: 1));
        final merged = (await update(alice, [
          LinkState.created(base)
              .copyWith(link: base.markRead(read), readChangedAt: read),
        ])).single;
        expect(merged.link.savedAt, saved);
        expect(merged.readChangedAt, saved);
      },
    );

    test('M11-AC8: save sets a savedAt far in the future to the server '
        'clock', () async {
      final now = DateTime.now().toUtc();
      final future = Link.capture(
        url: 'https://example.com/future',
        title: 'future',
        savedAt: now.add(const Duration(days: 1)),
        source: LinkSource.chromeExtension,
      );
      final outcome = await endpoints.link.save(alice, [future.toData()]);
      final stored = outcome.single.link.toLink().savedAt;
      expect(stored.difference(now).inMinutes.abs(), lessThan(5));
      final row = (await LinkRow.db.findFirstRow(
        alice.build(),
        where: (t) => t.normalizedUrl.equals(future.normalizedUrl),
      ))!;
      expect(row.savedAt.difference(now).inMinutes.abs(), lessThan(5));
      expect(row.readChangedAt, row.savedAt);
    });

    test('GH111-AC5: the state of a later save changes no field of a stored '
        'link', () async {
      final base = created('a');
      final full = LinkState(
        link: base.link
            .copyWith(
              tags: ['dart'],
              favorite: true,
              customAttributes: const {
                'atode': {'note': 'n'},
              },
            )
            .markRead(day(2))
            .archive(day(2)),
        readChangedAt: day(2),
        archivedChangedAt: day(2),
        tagsChangedAt: day(2),
        favoriteChangedAt: day(2),
        attributesChangedAt: day(2),
      );
      await update(alice, [full]);
      final before = await row('a');
      expect(await update(alice, [created('a', saved: 5)]), [full]);
      expect((await row('a')).changeSeq, before.changeSeq);
      expect(await allChanges(alice), [full]);
    });

    test('M11-AC9: an update changes only the account of the token', () async {
      await save(alice, [link('a')]);
      await save(bob, [link('a')]);
      await update(bob, [read(created('a'), 3)]);
      expect((await row('a')).readAt, isNull);
      final bobRows = await LinkRow.db.find(
        alice.build(),
        where: (t) =>
            t.normalizedUrl.equals(link('a').normalizedUrl) &
            t.accountId.notEquals(aliceAccount),
      );
      expect(bobRows.single.readAt, day(3));
      expect(await allChanges(alice), [created('a')]);
    });

    test('M11-AC10: changes pages in change order, each link once', () async {
      await save(alice, [link('a'), link('b'), link('c')]);
      await update(alice, [read(created('a'), 2)]);
      await update(alice, [read(created('a'), 3)]);
      await update(alice, [deleted(created('b'), 4)]);

      final first = await endpoints.link.changes(alice, null, 2);
      expect([for (final s in first.states) s.link.title], ['c', 'a']);
      expect(first.hasMore, isTrue);
      final second = await endpoints.link.changes(alice, first.cursor, 2);
      expect([for (final s in second.states) s.link.title], ['b']);
      expect(second.states.single.deletedAt, day(4));
      expect(second.hasMore, isFalse);
      final none = await endpoints.link.changes(alice, second.cursor, 2);
      expect(none.states, isEmpty);
      expect(none.cursor, second.cursor);

      // The list cursor is the same kind.
      final listed = await endpoints.link.list(alice, null, 1);
      final fromList = await endpoints.link.changes(alice, listed.cursor, 10);
      expect([for (final s in fromList.states) s.link.title], ['a', 'b']);

      for (final limit in [0, 501]) {
        await expectLater(
          endpoints.link.changes(alice, null, limit),
          throwsA(isA<InvalidListRequest>()),
        );
      }
      await expectLater(
        endpoints.link.changes(alice, 'not-a-cursor', 10),
        throwsA(isA<InvalidListRequest>()),
      );
    });

    test(
      'M11-AC11: a reset gets the tombstone, and an old state stays deleted',
      () async {
        await save(alice, [link('a')]);
        await update(alice, [deleted(created('a'), 3)]);
        final reset = await allChanges(alice);
        expect(reset.single.deletedAt, day(3));

        final merged = await update(alice, [read(created('a'), 5)]);
        expect(merged.single.isDeleted, isTrue);
        expect(await allListed(alice), isEmpty);
      },
    );

    test(
      'M11-AC12: list returns a changed link again and skips tombstones',
      () async {
        await save(alice, [link('a'), link('b')]);
        final cursor = (await endpoints.link.list(alice, null, 500)).cursor;
        await update(alice, [read(created('a'), 2), deleted(created('b'), 2)]);
        final page = await endpoints.link.list(alice, cursor, 500);
        expect(
          [for (final l in page.links) l.toLink()],
          [link('a').markRead(day(2))],
        );
      },
    );

    test(
      'M11-AC13: save brings a deleted link back only if saved later',
      () async {
        await save(alice, [link('a')]);
        await update(alice, [deleted(created('a'), 3)]);

        final old = await endpoints.link.save(alice, [link('a').toData()]);
        expect(old.single.created, isFalse);
        expect((await row('a')).deletedAt, day(3));

        final again = link('a', saved: 4, title: 'again');
        final outcome = await endpoints.link.save(alice, [again.toData()]);
        expect(outcome.single.created, isTrue);
        expect(outcome.single.link.toLink(), again);
        final revived = await row('a');
        expect(revived.deletedAt, isNull);
        expect(revived.title, 'again');
        expect(revived.readChangedAt, day(4));
        expect(await allListed(alice), [again]);
      },
    );
  });
}
