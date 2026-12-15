/// GH-97: `link.find`, the search and the filters of all links
/// (GH97-AC1 to AC14).
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:serverpod/serverpod.dart' show QueryParameters, Session;
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

final start = DateTime.utc(2026, 12, 1);

String url(String path) => 'https://example.com/$path';

void main() {
  withServerpod('Given links to find (GH-97)', (unauthenticated, endpoints) {
    late TestSessionBuilder client;
    late TestSessionBuilder other;

    Future<TestSessionBuilder> signIn(int githubId) async {
      final accounts = Accounts(unauthenticated.build());
      final account = await accounts.findOrCreate(
        githubUserId: githubId,
        githubLogin: 'tester$githubId',
      );
      final created = await accounts.createClient(account.id!, 'GH-97 find');
      return unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          created.client.accountId.uuid,
          {},
          authId: created.client.id!.uuid,
        ),
      );
    }

    setUp(() async {
      client = await signIn(9701);
      other = await signIn(9702);
    });

    /// Saves the link [path] for [owner], [minutes] after [start], and
    /// sets the other columns with SQL.
    Future<void> put(
      String path, {
      String? title,
      int minutes = 0,
      List<String> tags = const [],
      LinkSource source = LinkSource.chromeExtension,
      bool read = false,
      bool archived = false,
      Map<String, Object?> attributes = const {},
      String? article,
      TestSessionBuilder? owner,
    }) async {
      final who = owner ?? client;
      final savedAt = start.add(Duration(minutes: minutes));
      await endpoints.link.save(who, [
        Link.capture(
          url: url(path),
          title: title ?? 'Synthetic $path',
          savedAt: savedAt,
          source: source,
        ).toData(),
      ]);
      final session = who.build();
      await session.db.unsafeExecute(
        'UPDATE link SET tags = @tags::json, source = @source, '
        '"readAt" = CASE WHEN @read THEN @saved::timestamp END, '
        '"archivedAt" = CASE WHEN @archived THEN @saved::timestamp END, '
        '"customAttributes" = @attributes::jsonb '
        'WHERE "normalizedUrl" = @key',
        parameters: QueryParameters.named({
          'tags': jsonEncode(tags),
          'source': source.name,
          'saved': savedAt.toIso8601String(),
          'read': read,
          'archived': archived,
          'attributes': jsonEncode(attributes),
          'key': normalizeUrl(url(path)),
        }),
      );
      if (article != null) {
        await endpoints.article.put(who, [
          ArticleUpdate(
            normalizedUrl: normalizeUrl(url(path)),
            markdown: article,
            source: 'goodlinks',
          ),
        ], false);
      }
    }

    /// The paths of every page of [query], in order, [limit] a page.
    Future<List<String>> find(LinkQuery query, {int limit = 100}) async {
      final paths = <String>[];
      String? cursor;
      do {
        final page = await endpoints.link.find(
          client,
          query,
          limit,
          cursor: cursor,
        );
        paths.addAll([
          for (final state in page.states)
            state.link.url.replaceFirst('https://example.com/', ''),
        ]);
        cursor = page.cursor;
      } while (cursor != null);
      return paths;
    }

    Map<String, Object?> highlight(String content, {String? note}) => {
      'id': 'h${content.hashCode.toUnsigned(32)}',
      'content': content,
      'note': ?note,
      'createdAt': '2026-12-01T00:00:00.000Z',
    };

    test('GH97-AC1: a text word finds a link by each of its texts', () async {
      await put('title', title: 'The zephyr blows', minutes: 1);
      await put('zephyr-in-url', minutes: 2);
      await put('tag', tags: ['zephyr'], minutes: 3);
      await put(
        'summary',
        minutes: 4,
        attributes: {
          'goodlinks': {
            'fields': {'summary': 'A warm zephyr.'},
          },
        },
      );
      await put(
        'note',
        minutes: 5,
        attributes: {
          'atode': {'note': 'Read about the zephyr.'},
        },
      );
      await put(
        'highlight',
        minutes: 6,
        attributes: {
          'goodlinks': {
            'highlights': [highlight('The zephyr came.')],
          },
        },
      );
      await put(
        'highlight-note',
        minutes: 7,
        attributes: {
          'atode': {
            'highlights': [highlight('Wind', note: 'a zephyr')],
          },
        },
      );
      await put('article', minutes: 8, article: '# Winds\n\nA zephyr.');
      await put('none', title: 'Calm air', minutes: 9);

      expect(await find(LinkQuery(text: 'zephyr')), [
        'article',
        'highlight-note',
        'highlight',
        'note',
        'summary',
        'tag',
        'zephyr-in-url',
        'title',
      ]);
    });

    test(
      'GH97-AC2: a word matches the start of a word in any letter case',
      () async {
        await put('trains', title: 'Night Trains across Europe');
        expect(await find(LinkQuery(text: 'TRAI')), ['trains']);
        expect(await find(LinkQuery(text: 'ains')), isEmpty);
      },
    );

    test('GH97-AC3: each word must match, in the link text or in the '
        'article text', () async {
      await put('pools', title: 'Tide pools', article: 'A starfish here.');
      expect(await find(LinkQuery(text: 'tide starfish')), ['pools']);
      expect(await find(LinkQuery(text: 'tide octopus')), isEmpty);
    });

    test('GH97-AC4: a deleted highlight is not found', () async {
      await put(
        'deleted',
        attributes: {
          'atode': {
            'highlights': [
              {'id': 'h1', 'deletedAt': '2026-12-02T00:00:00.000Z'},
              highlight('Calm words'),
            ],
          },
        },
      );
      expect(await find(LinkQuery(text: 'zephyr')), isEmpty);
      expect(await find(LinkQuery(text: 'calm')), ['deleted']);
    });

    test('GH97-AC5: the state filters', () async {
      await put('unread', minutes: 1);
      await put('read', minutes: 2, read: true);
      await put('archived', minutes: 3, read: true, archived: true);
      expect(await find(LinkQuery(archived: false, read: true)), ['read']);
      expect(await find(LinkQuery(archived: false, read: false)), ['unread']);
      expect(await find(LinkQuery(archived: true)), ['archived']);
      expect(await find(LinkQuery()), ['archived', 'read', 'unread']);
    });

    test('GH97-AC6: the tag, highlight, article, and source filters', () async {
      await put('travel', minutes: 1, tags: ['travel', 'rail']);
      await put(
        'marked',
        minutes: 2,
        attributes: {
          'goodlinks': {
            'highlights': [highlight('A line')],
          },
        },
      );
      await put(
        'only-deleted',
        minutes: 3,
        attributes: {
          'atode': {
            'highlights': [
              {'id': 'h1', 'deletedAt': '2026-12-02T00:00:00.000Z'},
            ],
          },
        },
      );
      await put('text', minutes: 4, article: 'Some text.');
      await put('imported', minutes: 5, source: LinkSource.goodLinks);

      expect(await find(LinkQuery(tags: ['travel'])), ['travel']);
      expect(await find(LinkQuery(tags: ['travel', 'sea'])), isEmpty);
      expect(await find(LinkQuery(hasHighlights: true)), ['marked']);
      expect(await find(LinkQuery(hasHighlights: false)), [
        'imported',
        'text',
        'only-deleted',
        'travel',
      ]);
      expect(await find(LinkQuery(hasArticle: true)), ['text']);
      expect(await find(LinkQuery(hasArticle: false)), [
        'imported',
        'only-deleted',
        'marked',
        'travel',
      ]);
      expect(await find(LinkQuery(source: 'goodLinks')), ['imported']);
    });

    test('GH97-AC7: the saved date range', () async {
      await put('first', minutes: 0);
      await put('second', minutes: 24 * 60);
      await put('third', minutes: 2 * 24 * 60);
      expect(
        await find(
          LinkQuery(
            savedFrom: DateTime.utc(2026, 12, 2),
            savedBefore: DateTime.utc(2026, 12, 3),
          ),
        ),
        ['second'],
      );
    });

    test('GH97-AC8: a filter on any customAttributes key', () async {
      await put(
        'ada',
        attributes: {
          'goodlinks': {
            'fields': {'author': 'Ada', 'wordCount': 1200},
          },
        },
      );
      String json(Map<String, Object?> value) => jsonEncode(value);
      expect(
        await find(
          LinkQuery(
            attributes: json({
              'goodlinks': {
                'fields': {'author': 'Ada'},
              },
            }),
          ),
        ),
        ['ada'],
      );
      expect(
        await find(
          LinkQuery(
            attributes: json({
              'goodlinks': {
                'fields': {'wordCount': 1200},
              },
            }),
          ),
        ),
        ['ada'],
      );
      expect(
        await find(
          LinkQuery(
            attributes: json({
              'goodlinks': {
                'fields': {'author': 'Bob'},
              },
            }),
          ),
        ),
        isEmpty,
      );
    });

    test('GH97-AC9: the filters combine', () async {
      final ada = {
        'goodlinks': {
          'fields': {'author': 'Ada'},
        },
      };
      await put(
        'all',
        minutes: 1,
        title: 'Rail maps',
        tags: ['travel'],
        attributes: ada,
      );
      await put('no-tag', minutes: 2, title: 'Rail maps', attributes: ada);
      await put('no-text', minutes: 3, tags: ['travel'], attributes: ada);
      await put('no-author', minutes: 4, title: 'Rail maps', tags: ['travel']);
      expect(
        await find(
          LinkQuery(
            text: 'rail',
            tags: ['travel'],
            attributes: jsonEncode(ada),
          ),
        ),
        ['all'],
      );
    });

    test('GH97-AC10: pages in the order of the list', () async {
      for (var i = 0; i < 7; i++) {
        await put('page-$i', minutes: i, title: 'Paged item $i');
      }
      // Two links with one savedAt: the key orders them.
      await put('page-same', minutes: 3, title: 'Paged item same');
      final pages = <List<String>>[];
      String? cursor;
      do {
        final page = await endpoints.link.find(
          client,
          LinkQuery(text: 'paged'),
          3,
          cursor: cursor,
        );
        pages.add([
          for (final state in page.states)
            state.link.url.replaceFirst('https://example.com/', ''),
        ]);
        cursor = page.cursor;
      } while (cursor != null);
      expect(pages, [
        ['page-6', 'page-5', 'page-4'],
        ['page-3', 'page-same', 'page-2'],
        ['page-1', 'page-0'],
      ]);
    });

    test('GH97-AC10: pages with an attributes filter keep the order', () async {
      final tagged = {
        'goodlinks': {
          'fields': {'author': 'Ada'},
        },
      };
      for (var i = 0; i < 5; i++) {
        await put('ada-$i', minutes: i, attributes: tagged);
      }
      await put('ada-same', minutes: 2, attributes: tagged);
      await put('other', minutes: 9);
      expect(await find(LinkQuery(attributes: jsonEncode(tagged)), limit: 2), [
        'ada-4',
        'ada-3',
        'ada-2',
        'ada-same',
        'ada-1',
        'ada-0',
      ]);
    });

    test('GH97-AC11: the answer keeps customAttributes', () async {
      await put(
        'noted',
        attributes: {
          'atode': {'note': 'Keep this.'},
        },
      );
      final page = await endpoints.link.find(client, LinkQuery(), 10);
      final attributes =
          jsonDecode(page.states.single.link.customAttributes!) as Map;
      expect(attributes['atode'], {'note': 'Keep this.'});
    });

    test('GH97-AC12: the server refuses a query that is not valid', () async {
      final bad = <(LinkQuery, int, String?)>[
        (LinkQuery(), 0, null),
        (LinkQuery(), 101, null),
        (LinkQuery(), 10, 'not-a-cursor'),
        (LinkQuery(text: 'a' * 201), 10, null),
        (LinkQuery(text: List.filled(17, 'w').join(' ')), 10, null),
        (LinkQuery(source: 'fax'), 10, null),
        (LinkQuery(attributes: '[1]'), 10, null),
        (LinkQuery(attributes: '{"a":'), 10, null),
        (
          LinkQuery(
            savedFrom: DateTime.utc(2026, 12, 2),
            savedBefore: DateTime.utc(2026, 12, 2),
          ),
          10,
          null,
        ),
      ];
      for (final (query, limit, cursor) in bad) {
        await expectLater(
          endpoints.link.find(client, query, limit, cursor: cursor),
          throwsA(isA<InvalidListRequest>()),
          reason: '${query.toJson()} $limit $cursor',
        );
      }
    });

    test('GH97-AC13: only the links of the account', () async {
      await put('mine', title: 'Zephyr mine');
      await put(
        'theirs',
        title: 'Zephyr theirs',
        owner: other,
        article: 'zephyr',
      );
      expect(await find(LinkQuery(text: 'zephyr')), ['mine']);
    });

    Future<String> plan(Session session, String where) async {
      await session.db.unsafeExecute('SET enable_seqscan = off');
      try {
        final rows = await session.db.unsafeQuery(
          'EXPLAIN SELECT id FROM link '
          'WHERE $where',
        );
        return [for (final row in rows) row.single].join('\n');
      } finally {
        await session.db.unsafeExecute('SET enable_seqscan = on');
      }
    }

    test('GH97-AC14: the migration makes the search indexes', () async {
      final session = client.build();
      final indexes = await session.db.unsafeQuery(
        "SELECT indexname, indexdef FROM pg_indexes "
        "WHERE indexname IN ('link_search_idx', 'article_search_idx') "
        'ORDER BY indexname',
      );
      expect(
        [for (final row in indexes) row[0]],
        ['article_search_idx', 'link_search_idx'],
      );
      for (final row in indexes) {
        expect(row[1], contains('USING gin'));
      }
      final text = await plan(
        session,
        "id IN (SELECT id FROM link WHERE atode_link_search(title, url, "
        "tags, \"customAttributes\") @@ to_tsquery('simple', 'zephyr:*') "
        "UNION ALL SELECT \"linkId\" FROM article WHERE "
        "to_tsvector('simple'::regconfig, left(markdown, 100000)) @@ "
        "to_tsquery('simple', 'zephyr:*'))",
      );
      expect(text, contains('link_search_idx'));
      expect(text, contains('article_search_idx'));
      final attributes = await plan(
        session,
        '"customAttributes" @> \'{"goodlinks": {"fields": {"author": "Ada"}}}\'',
      );
      expect(attributes, contains('link_custom_attributes_idx'));
    });
  });
}
