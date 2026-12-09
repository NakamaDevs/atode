@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:atode_server/src/links/link_quota.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;
import 'package:serverpod/serverpod.dart' show UuidValue;
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

DateTime day(int d) => DateTime.utc(2026, 12, d);

Link link(String path, {int saved = 1}) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: day(saved),
  source: LinkSource.chromeExtension,
);

LinkState created(String path, {int saved = 1}) =>
    LinkState.created(link(path, saved: saved));

LinkState deleted(LinkState state, int at) =>
    state.copyWith(deletedAt: day(at));

/// The limit of these tests.
const limit = 5;

void main() {
  withServerpod('Given a limit of $limit live links', (
    unauthenticated,
    endpoints,
  ) {
    late TestSessionBuilder alice;
    late TestSessionBuilder bob;
    late UuidValue aliceAccount;
    final lines = <String>[];
    late LinkQuota before;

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
      before = LinkQuota.current;
      lines.clear();
      LinkQuota.current = LinkQuota(maxLinks: limit, log: lines.add);
      alice = await client(7, 'alice');
      bob = await client(8, 'bob');
      aliceAccount = UuidValue.withValidation(
        alice.build().authenticated!.userIdentifier,
      );
    });

    tearDown(() => LinkQuota.current = before);

    Future<List<SaveOutcome>> save(TestSessionBuilder who, List<Link> links) =>
        endpoints.link.save(who, [for (final l in links) l.toData()]);

    Future<List<LinkStateData>> update(
      TestSessionBuilder who,
      List<LinkState> states,
    ) => endpoints.link.update(who, [for (final s in states) s.toData()]);

    Future<List<LinkState>> states(TestSessionBuilder who) async => [
      for (final data in (await endpoints.link.changes(who, null, 500)).states)
        data.toState(),
    ];

    Future<int> live(TestSessionBuilder who) async =>
        (await states(who)).where((s) => s.deletedAt == null).length;

    Future<String> cursor(TestSessionBuilder who) async =>
        (await endpoints.link.changes(who, null, 500)).cursor;

    /// Saves `filler-1` to `filler-[count]` for [who].
    Future<void> fill(TestSessionBuilder who, int count) =>
        save(who, [for (var i = 1; i <= count; i++) link('filler-$i')]);

    Matcher refuses({required int liveLinks, int max = limit}) => throwsA(
      isA<LinkQuotaExceeded>()
          .having((e) => e.limit, 'limit', max)
          .having((e) => e.liveLinks, 'liveLinks', liveLinks),
    );

    test('GH40-AC3: links up to the limit are stored, and the next new link '
        'is refused', () async {
      await fill(alice, limit - 2);
      final outcomes = await save(alice, [link('a'), link('b')]);
      expect(outcomes.map((o) => o.created), [true, true]);
      expect(await live(alice), limit);

      await expectLater(save(alice, [link('c')]), refuses(liveLinks: limit));
      expect(await live(alice), limit);
      expect(
        (await states(alice)).map((s) => s.link.url),
        isNot(contains('https://example.com/c')),
      );
    });

    test('GH40-AC4: a batch that passes the limit stores none of its links, '
        'and the feed gets no position', () async {
      await fill(alice, limit - 1);
      final position = await cursor(alice);

      await expectLater(
        save(alice, [link('a'), link('b'), link('c')]),
        refuses(liveLinks: limit - 1),
      );
      expect(await live(alice), limit - 1);
      expect(await cursor(alice), position);
    });

    test('GH40-AC5: a repeated batch works at the limit', () async {
      await fill(alice, limit);
      final outcomes = await save(alice, [
        for (var i = 1; i <= limit; i++) link('filler-$i'),
      ]);
      expect(outcomes.map((o) => o.created), everyElement(isFalse));
      expect(await live(alice), limit);
    });

    test('GH40-AC6: a save again of a deleted link is refused at the '
        'limit, and the row stays a tombstone', () async {
      await update(alice, [deleted(created('gone'), 2)]);
      await fill(alice, limit);

      await expectLater(
        save(alice, [link('gone', saved: 3)]),
        refuses(liveLinks: limit),
      );
      final gone = (await states(alice))
          .singleWhere((s) => s.link.url == 'https://example.com/gone');
      expect(gone.deletedAt, day(2));
    });

    test('GH40-AC7: tombstones and the links of another account do not '
        'count', () async {
      await fill(alice, limit);
      await update(bob, [deleted(created('t1'), 2), deleted(created('t2'), 2)]);
      await fill(bob, limit - 1);

      final outcomes = await save(bob, [link('last')]);
      expect(outcomes.single.created, isTrue);
      expect(await live(bob), limit);
      expect(await live(alice), limit);
    });

    test('GH40-AC8: update refuses a live state for a new key at the '
        'limit', () async {
      await fill(alice, limit);
      final position = await cursor(alice);

      await expectLater(
        update(alice, [created('new')]),
        refuses(liveLinks: limit),
      );
      expect(await live(alice), limit);
      expect(await cursor(alice), position);
    });

    test('GH40-AC9: edits and tombstones work at the limit', () async {
      await fill(alice, limit);
      final first = created('filler-1');
      final third = created('filler-3');
      final fourth = created('filler-4');
      final fifth = created('filler-5');
      final merged = await update(alice, [
        first.copyWith(
          link: first.link.markRead(day(2)),
          readChangedAt: day(2),
        ),
        third.copyWith(
          link: third.link.archive(day(2)),
          archivedChangedAt: day(2),
        ),
        fourth.copyWith(
          link: fourth.link.copyWith(tags: ['t']),
          tagsChangedAt: day(2),
        ),
        fifth.copyWith(
          link: fifth.link.copyWith(favorite: true),
          favoriteChangedAt: day(2),
        ),
        deleted(created('filler-2'), 2),
        deleted(created('never-seen'), 2),
      ]);
      expect(merged, hasLength(6));
      expect(merged[0].link.readAt, day(2));
      expect(merged[1].link.archivedAt, day(2));
      expect(merged[2].link.tags, ['t']);
      expect(merged[3].link.favorite, isTrue);
      expect(merged[4].deletedAt, day(2));
      expect(merged[5].deletedAt, day(2));
      expect(await live(alice), limit - 1);
    });

    test('GH40-AC10: a tombstone makes room for one new link in the same '
        'call, in any order', () async {
      await fill(alice, limit);
      await update(alice, [created('new-1'), deleted(created('filler-1'), 2)]);
      expect(await live(alice), limit);
      await update(alice, [deleted(created('filler-2'), 2), created('new-2')]);
      expect(await live(alice), limit);
    });

    test('GH40-AC10: one tombstone does not make room for two new '
        'links, and the call changes nothing', () async {
      await fill(alice, limit);

      for (final order in [
        [deleted(created('filler-1'), 2), created('new-1'), created('new-2')],
        [created('new-1'), created('new-2'), deleted(created('filler-1'), 2)],
        [created('new-1'), deleted(created('filler-1'), 2), created('new-2')],
      ]) {
        await expectLater(update(alice, order), refuses(liveLinks: limit));
      }
      final all = await states(alice);
      expect(all.where((s) => s.deletedAt == null), hasLength(limit));
      expect(
        all.singleWhere((s) => s.link.url.endsWith('/filler-1')).deletedAt,
        isNull,
      );
    });

    test('GH40-AC11: above a lowered limit, deletes and edits work and a '
        'new link is refused', () async {
      await fill(alice, limit);
      LinkQuota.current = LinkQuota(maxLinks: 3, log: lines.add);

      await update(alice, [deleted(created('filler-1'), 2)]);
      expect(await live(alice), limit - 1);
      final third = created('filler-3');
      final edited = await update(alice, [
        third.copyWith(
          link: third.link.markRead(day(2)),
          readChangedAt: day(2),
        ),
      ]);
      expect(edited.single.link.readAt, day(2));
      await expectLater(
        save(alice, [link('new')]),
        refuses(liveLinks: limit - 1, max: 3),
      );
      await expectLater(
        update(alice, [created('new')]),
        refuses(liveLinks: limit - 1, max: 3),
      );
      await expectLater(
        update(alice, [deleted(created('filler-2'), 2), created('new')]),
        completes,
        reason: 'the count does not grow',
      );
    });

    test('GH40-AC2: the limit of one account replaces the setting', () async {
      final session = unauthenticated.build();
      final row = await AccountRow.db.findById(session, aliceAccount);
      await AccountRow.db.updateRow(session, row!.copyWith(maxLinks: 2));

      await save(alice, [link('a'), link('b')]);
      await expectLater(
        save(alice, [link('c')]),
        refuses(liveLinks: 2, max: 2),
      );
      // Bob has no limit of his own, so the setting applies.
      await fill(bob, limit);
      await expectLater(save(bob, [link('c')]), refuses(liveLinks: limit));
    });

    test('GH40-AC15: a refused call writes one link_quota_refused line with '
        'ids only', () async {
      await fill(alice, limit);
      await expectLater(save(alice, [link('x')]), refuses(liveLinks: limit));
      await expectLater(
        update(alice, [created('y')]),
        refuses(liveLinks: limit),
      );

      expect(lines, hasLength(1));
      final line = jsonDecode(lines.single) as Map<String, Object?>;
      expect(line, {
        'event': 'link_quota_refused',
        'account': aliceAccount.uuid,
        'client': alice.build().authenticated!.authId,
        'liveLinks': limit,
        'limit': limit,
        'method': 'save',
      });
      expect(lines.single, isNot(contains('example.com')));
      expect(lines.single, isNot(contains('alice')));
    });

    test('GH40-AC14: link_count has one line for each account, with live '
        'and deleted counts', () async {
      await fill(alice, 3);
      await update(alice, [deleted(created('filler-1'), 2)]);
      final session = unauthenticated.build();
      final bobAccount = bob.build().authenticated!.userIdentifier;
      final row = await AccountRow.db.findById(
        session,
        UuidValue.withValidation(bobAccount),
      );
      await AccountRow.db.updateRow(session, row!.copyWith(maxLinks: 9));

      await logLinkCounts(session, LinkQuota.current);

      final counts = {
        for (final line in lines)
          (jsonDecode(line) as Map<String, Object?>)['account']:
              jsonDecode(line) as Map<String, Object?>,
      };
      expect(counts[aliceAccount.uuid], {
        'event': 'link_count',
        'account': aliceAccount.uuid,
        'liveLinks': 2,
        'deleted': 1,
        'limit': limit,
      });
      expect(counts[bobAccount], {
        'event': 'link_count',
        'account': bobAccount,
        'liveLinks': 0,
        'deleted': 0,
        'limit': 9,
      });
      expect(lines.join(), isNot(contains('alice')));
      expect(lines.join(), isNot(contains('example.com')));
    });
  });
}
