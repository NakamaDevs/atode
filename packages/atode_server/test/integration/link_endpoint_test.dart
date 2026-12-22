@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

Link link(String path, {DateTime? savedAt, String title = ''}) => Link.capture(
  url: 'https://example.com/$path',
  title: title,
  savedAt: savedAt ?? DateTime.utc(2026, 12, 7),
  source: LinkSource.chromeExtension,
);

LinkData data(String path) => link(path).toData();

/// Creates an account and a client, and returns a builder of sessions that
/// are authenticated as that client, as the authentication handler would.
Future<TestSessionBuilder> asClient(TestSessionBuilder unauthenticated) async {
  final accounts = Accounts(unauthenticated.build());
  final account = await accounts.findOrCreate(
    githubUserId: 7,
    githubLogin: 'tester',
  );
  final created = await accounts.createClient(account.id!, 'Test client');
  return unauthenticated.copyWith(
    authentication: AuthenticationOverride.authenticationInfo(
      created.client.accountId.uuid,
      {},
      authId: created.client.id!.uuid,
    ),
  );
}

void main() {
  withServerpod('Given the link endpoint', (unauthenticated, endpoints) {
    // The endpoint needs a token. These tests call it as one client of one
    // account, as the authentication handler would.
    late TestSessionBuilder sessionBuilder;
    setUp(() async {
      final created = await Accounts(unauthenticated.build()).createClient(
        (await Accounts(
          unauthenticated.build(),
        ).findOrCreate(githubUserId: 7, githubLogin: 'tester')).id!,
        'Test client',
      );
      sessionBuilder = unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          created.client.accountId.uuid,
          {},
          authId: created.client.id!.uuid,
        ),
      );
    });
    Future<List<SaveOutcome>> save(List<Link> links) => endpoints.link.save(
      sessionBuilder,
      [for (final l in links) l.toData()],
    );

    Future<LinkPage> list(String? cursor, int limit) =>
        endpoints.link.list(sessionBuilder, cursor, limit);

    Future<List<Link>> all() async => [
      for (final d in (await list(null, 500)).links) d.toLink(),
    ];

    Future<int> rows() => LinkRow.db.count(sessionBuilder.build());

    test('M4-AC3: the link table has one unique index, on normalizedUrl (M8: '
        'with accountId)', () async {
      final result = await sessionBuilder.build().db.unsafeQuery('''
        SELECT a.attname
        FROM pg_index i
        JOIN pg_class c ON c.oid = i.indrelid
        JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(i.indkey)
        WHERE c.relname = 'link' AND i.indisunique AND NOT i.indisprimary
      ''');
      expect(
        {for (final row in result) row.first},
        {'accountId', 'normalizedUrl'},
      );
    });

    test('M4-AC4: saving a new link creates it and lists it', () async {
      final a = link('a', title: 'A')
          .copyWith(tags: ['dart', 'web'], favorite: true)
          .markRead(DateTime.utc(2026, 12, 7, 10, 30, 15, 123, 456));
      final outcomes = await save([a]);
      expect(outcomes, hasLength(1));
      expect(outcomes.single.created, isTrue);
      expect(outcomes.single.link.toLink(), a);
      expect(await all(), [a]);
    });

    test(
      'GH102-AC5: two ybp values of a YouTube plan page are one link',
      () async {
        Link plan(String ybp) => Link.capture(
          url: 'https://www.youtube.com/premium/student?ybp=$ybp',
          title: 'YouTube Premium',
          savedAt: DateTime.utc(2026, 12, 7),
          source: LinkSource.chromeExtension,
        );
        expect((await save([plan('one')])).single.created, isTrue);
        final again = (await save([plan('two')])).single;
        expect(again.created, isFalse);
        expect(again.link.url, endsWith('ybp=one'));
        expect(await rows(), 1);
      },
    );

    test('M4-AC5: saving a duplicate keeps one unchanged row', () async {
      final first = link(
        'a',
        title: 'First',
        savedAt: DateTime.utc(2026, 12, 1),
      ).copyWith(tags: ['dart']).markRead(DateTime.utc(2026, 12, 2));
      await save([first]);
      final again = Link.capture(
        url: 'https://EXAMPLE.com/a?utm_source=newsletter#top',
        title: 'Second',
        savedAt: DateTime.utc(2026, 12, 7),
        source: LinkSource.manual,
      ).copyWith(tags: ['other']);
      expect(again.normalizedUrl, first.normalizedUrl);

      final outcome = (await save([again])).single;
      expect(outcome.created, isFalse);
      expect(outcome.link.toLink(), first);
      expect(await all(), [first]);
      expect(await rows(), 1);
    });

    test(
      'M4-AC6: one call with two links of one key creates it once',
      () async {
        final a = link('a', title: 'First');
        final dup = link(
          'a',
          title: 'Second',
          savedAt: DateTime.utc(2026, 12, 8),
        );
        final outcomes = await save([a, dup]);
        expect([for (final o in outcomes) o.created], [true, false]);
        expect([for (final o in outcomes) o.link.toLink()], [a, a]);
        expect(await save([]), isEmpty);
        expect(await rows(), 1);
      },
    );

    group('M4-AC7: a refused save stores nothing', () {
      test('more than 100 links', () async {
        final links = [for (var i = 0; i <= 100; i++) link('$i')];
        await expectLater(save(links), throwsA(isA<InvalidSaveRequest>()));
        expect(await rows(), 0);
        expect(await save(links.take(100).toList()), hasLength(100));
      });

      test('a url that is not absolute http or https', () async {
        final bad = data('b')..url = 'ftp://example.com/b';
        await expectLater(
          endpoints.link.save(sessionBuilder, [data('a'), bad]),
          throwsA(isA<InvalidSaveRequest>()),
        );
        expect(await rows(), 0);
      });

      test('an unknown source', () async {
        final bad = data('b')..source = 'carrierPigeon';
        await expectLater(
          endpoints.link.save(sessionBuilder, [data('a'), bad]),
          throwsA(
            isA<InvalidSaveRequest>().having(
              (e) => e.message,
              'message',
              contains('source'),
            ),
          ),
        );
        expect(await rows(), 0);
      });
    });

    test('M4-AC9: list pages oldest first, with archived links', () async {
      final a = link('a', savedAt: DateTime.utc(2026, 12, 7));
      final b = link(
        'b',
        savedAt: DateTime.utc(2026, 12, 1),
      ).archive(DateTime.utc(2026, 12, 2));
      final c = link('c', savedAt: DateTime.utc(2026, 12, 5));
      for (final l in [a, b, c]) {
        await save([l]);
      }

      final first = await list(null, 2);
      expect([for (final d in first.links) d.toLink()], [a, b]);
      expect(first.hasMore, isTrue);

      final second = await list(first.cursor, 2);
      expect([for (final d in second.links) d.toLink()], [c]);
      expect(second.hasMore, isFalse);
    });

    test('M4-AC10: a cursor returns only links stored after it', () async {
      final empty = await list(null, 10);
      expect(empty.links, isEmpty);
      expect(empty.hasMore, isFalse);

      await save([link('a'), link('b')]);
      final page = await list(empty.cursor, 10);
      expect(
        [for (final d in page.links) d.normalizedUrl],
        ['https://example.com/a', 'https://example.com/b'],
      );

      final nothing = await list(page.cursor, 10);
      expect(nothing.links, isEmpty);
      expect(nothing.cursor, page.cursor);
      expect(nothing.hasMore, isFalse);

      await save([link('c'), link('a')]);
      final next = await list(page.cursor, 10);
      expect(
        [for (final d in next.links) d.normalizedUrl],
        ['https://example.com/c'],
      );
    });

    test('M4-AC11: list refuses a bad limit or cursor', () async {
      for (final limit in [0, -1, 501]) {
        await expectLater(
          list(null, limit),
          throwsA(isA<InvalidListRequest>()),
          reason: 'limit $limit',
        );
      }
      for (final cursor in ['', 'garbage', 'bGluazotMQ', '42']) {
        await expectLater(
          list(cursor, 10),
          throwsA(isA<InvalidListRequest>()),
          reason: 'cursor $cursor',
        );
      }
      expect((await list(null, 1)).links, isEmpty);
      expect((await list(null, 500)).links, isEmpty);
    });

    test(
      'M4-AC11: list refuses a well-formed cursor it never issued',
      () async {
        await save([link('a')]);
        final issued = await list(null, 10);
        String cursorFor(int id) =>
            base64Url.encode(utf8.encode('link:$id')).replaceAll('=', '');
        await expectLater(
          list(cursorFor(1000000000000000), 10),
          throwsA(isA<InvalidListRequest>()),
        );
        expect((await list(issued.cursor, 10)).links, isEmpty);
      },
    );
  });

  withServerpod(
    'Given overlapping saves',
    rollbackDatabase: RollbackDatabase.disabled,
    (unauthenticated, endpoints) {
      late TestSessionBuilder sessionBuilder;
      setUpAll(() async => sessionBuilder = await asClient(unauthenticated));
      tearDown(() async {
        await LinkRow.db.deleteWhere(
          sessionBuilder.build(),
          where: (t) => t.id.notEquals(null),
        );
      });
      tearDownAll(() async {
        await AccountRow.db.deleteWhere(
          unauthenticated.build(),
          where: (t) => t.id.notEquals(null),
        );
      });

      Future<List<SaveOutcome>> save(Link l) =>
          endpoints.link.save(sessionBuilder, [l.toData()]);

      test('M4-AC8: two saves of one key create it once', () async {
        final outcomes = await Future.wait([
          save(link('a', title: 'One')),
          save(link('a', title: 'Two')),
          save(link('a', title: 'Three')),
        ]);
        final created = [for (final o in outcomes) o.single.created];
        expect(created.where((c) => c), hasLength(1));
        final stored = outcomes.firstWhere((o) => o.single.created).single.link;
        for (final o in outcomes) {
          expect(o.single.link.title, stored.title);
        }
        expect(await LinkRow.db.count(sessionBuilder.build()), 1);
      });

      test('M4-AC8: saves of different links store all of them', () async {
        await Future.wait([for (var i = 0; i < 20; i++) save(link('$i'))]);
        expect(await LinkRow.db.count(sessionBuilder.build()), 20);
      });
    },
  );
}
