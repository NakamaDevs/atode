@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:serverpod/serverpod.dart' show Session;
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

final saved = DateTime.utc(2026, 12, 7);

Link link(String path, {Map<String, Object?> attributes = const {}}) =>
    Link.capture(
      url: 'https://example.com/$path',
      title: 'Synthetic link $path',
      savedAt: saved,
      source: LinkSource.goodLinks,
    ).copyWith(customAttributes: attributes);

const goodlinks = {
  'goodlinks': {
    'fields': {'id': 'g1', 'author': 'Synthetic Author', 'wordCount': 1200},
  },
};

AttributesUpdate put(String path, String namespace, Object value) =>
    AttributesUpdate(
      normalizedUrl: 'https://example.com/$path',
      namespace: namespace,
      value: jsonEncode(value),
    );

Future<List<Map<String, Object?>>> rows(Session session, String sql) async {
  final result = await session.db.unsafeQuery(sql);
  return [for (final row in result) row.toColumnMap()];
}

void main() {
  withServerpod('Given customAttributes (GH-41)', (unauthenticated, endpoints) {
    late TestSessionBuilder client;
    setUp(() async {
      final accounts = Accounts(unauthenticated.build());
      final account = await accounts.findOrCreate(
        githubUserId: 41,
        githubLogin: 'tester41',
      );
      final created = await accounts.createClient(account.id!, 'GH-41');
      client = unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          created.client.accountId.uuid,
          {},
          authId: created.client.id!.uuid,
        ),
      );
    });

    Future<Map<String, Object?>> attributesOf(String path) async {
      final page = await endpoints.link.list(client, null, 500);
      final data = page.links.singleWhere(
        (l) => l.normalizedUrl == 'https://example.com/$path',
      );
      return decodeCustomAttributes(data.customAttributes!);
    }

    Future<int> changeSeqOf(String path) async {
      final result = await client.build().db.unsafeQuery(
        'SELECT "changeSeq" FROM link WHERE "normalizedUrl" = '
        "'https://example.com/$path'",
      );
      return result.single.single! as int;
    }

    test('GH41-AC8: the column is jsonb, NOT NULL, with a jsonb_path_ops '
        'GIN index, and a row written without it gets {}', () async {
      final session = client.build();
      final columns = await rows(
        session,
        "SELECT data_type, is_nullable, column_default FROM "
        "information_schema.columns WHERE table_name = 'link' AND "
        "column_name = 'customAttributes'",
      );
      expect(columns.single['data_type'], 'jsonb');
      expect(columns.single['is_nullable'], 'NO');
      expect('${columns.single['column_default']}', contains("'{}'::jsonb"));

      final indexes = await rows(
        session,
        "SELECT indexdef FROM pg_indexes WHERE tablename = 'link' AND "
        "indexname = 'link_custom_attributes_idx'",
      );
      expect(
        indexes.single['indexdef'],
        contains('USING gin ("customAttributes" jsonb_path_ops)'),
      );

      // A writer that does not name the column, like an old server image
      // (GH41-AC19), gets the default.
      await endpoints.link.save(client, [link('plain').toData()]);
      final plain = await rows(
        session,
        'SELECT "customAttributes"::text AS a FROM link '
        "WHERE \"normalizedUrl\" = 'https://example.com/plain'",
      );
      expect(plain.single['a'], '{}');
    });

    test('GH41-AC9: a @> query finds exactly the matching links, and '
        'uses the index', () async {
      await endpoints.link.save(client, [
        link('a', attributes: goodlinks).toData(),
        link(
          'b',
          attributes: {
            'goodlinks': {
              'fields': {'id': 'g2', 'author': 'Someone Else'},
            },
          },
        ).toData(),
        link('c').toData(),
      ]);
      final session = client.build();
      final found = await rows(
        session,
        'SELECT "normalizedUrl" FROM link WHERE "customAttributes" @> '
        '\'{"goodlinks": {"fields": {"author": "Synthetic Author"}}}\'',
      );
      expect(
        [for (final row in found) row['normalizedUrl']],
        ['https://example.com/a'],
      );

      await session.db.transaction((transaction) async {
        await session.db.unsafeExecute(
          'SET LOCAL enable_seqscan = off',
          transaction: transaction,
        );
        final plan = await session.db.unsafeQuery(
          'EXPLAIN SELECT id FROM link WHERE "customAttributes" @> '
          '\'{"goodlinks": {"fields": {"author": "Synthetic Author"}}}\'',
          transaction: transaction,
        );
        expect(
          plan.map((row) => row.single).join('\n'),
          contains('link_custom_attributes_idx'),
        );
      });
    });

    test(
      'GH41-AC10: save stores the attributes of a new link; list, '
      'changes, and the outcome return them; a second save keeps them',
      () async {
        final outcomes = await endpoints.link.save(client, [
          link('a', attributes: goodlinks).toData(),
        ]);
        expect(outcomes.single.created, isTrue);
        expect(
          outcomes.single.link.customAttributes,
          link('a', attributes: goodlinks).customAttributesJson,
        );
        expect(await attributesOf('a'), goodlinks);

        final changes = await endpoints.link.changes(client, null, 500);
        final state = changes.states.single;
        expect(decodeCustomAttributes(state.link.customAttributes!), goodlinks);
        expect(state.attributesChangedAt, saved);

        final again = await endpoints.link.save(client, [
          link(
            'a',
            attributes: {
              'other': {'x': 1},
            },
          ).toData(),
        ]);
        expect(again.single.created, isFalse);
        expect(await attributesOf('a'), goodlinks);
      },
    );

    test('GH41-AC11: update merges by the attributes clock; an old client '
        'state does not remove them', () async {
      await endpoints.link.save(client, [link('a').toData()]);
      final newer = LinkStateData(
        link: link('a', attributes: goodlinks).toData(),
        readChangedAt: saved,
        archivedChangedAt: saved,
        tagsChangedAt: saved,
        favoriteChangedAt: saved,
        attributesChangedAt: DateTime.utc(2026, 12, 8),
      );
      final merged = await endpoints.link.update(client, [newer]);
      expect(
        decodeCustomAttributes(merged.single.link.customAttributes!),
        goodlinks,
      );

      // An old client knows neither field, and changes the read time.
      final old = link('a').toData()
        ..customAttributes = null
        ..readAt = DateTime.utc(2026, 12, 9);
      final afterOld = await endpoints.link.update(client, [
        LinkStateData(
          link: old,
          readChangedAt: DateTime.utc(2026, 12, 9),
          archivedChangedAt: saved,
          tagsChangedAt: saved,
          favoriteChangedAt: saved,
        ),
      ]);
      expect(afterOld.single.link.readAt, DateTime.utc(2026, 12, 9));
      expect(await attributesOf('a'), goodlinks);
    });

    test('GH41-AC12: putAttributes replaces one namespace and keeps the '
        'rest and the link', () async {
      await endpoints.link.save(client, [
        link(
          'a',
          attributes: {
            'other': {'keep': true},
          },
        ).toData(),
      ]);
      final before = await changeSeqOf('a');
      final results = await endpoints.link.putAttributes(client, [
        put('a', 'goodlinks', {
          'fields': {'id': 'g1'},
          'importedAt': 'ignored',
        }),
      ]);
      expect(results, [AttributesResult.updated]);
      final after = await attributesOf('a');
      expect(after['other'], {'keep': true});
      final ns = after['goodlinks']! as Map<String, Object?>;
      expect(ns['fields'], {'id': 'g1'});
      expect(ns['source'], 'goodlinks');
      expect(DateTime.parse(ns['importedAt']! as String).isUtc, isTrue);
      expect(ns['importedAt'], isNot('ignored'));
      final moved = await changeSeqOf('a');
      expect(moved, greaterThan(before));

      final page = await endpoints.link.changes(client, null, 500);
      final state = page.states.single;
      expect(state.link.title, 'Synthetic link a');
      expect(state.link.savedAt, saved);
      expect(state.readChangedAt, saved);
      expect(state.attributesChangedAt!.isAfter(saved), isTrue);

      // The same value again: nothing changes, not even importedAt.
      final repeat = await endpoints.link.putAttributes(client, [
        put('a', 'goodlinks', {
          'fields': {'id': 'g1'},
        }),
      ]);
      expect(repeat, [AttributesResult.unchanged]);
      expect(await changeSeqOf('a'), moved);
      expect((await attributesOf('a'))['goodlinks'], ns);
    });

    test('GH41-AC12: a repeat is unchanged also when a key sorts after '
        '"source"', () async {
      await endpoints.link.save(client, [link('z').toData()]);
      final value = {
        'zeta': {'y': 2, 'x': 1},
        'alpha': true,
      };
      expect(
        await endpoints.link.putAttributes(client, [put('z', 'other', value)]),
        [AttributesResult.updated],
      );
      final moved = await changeSeqOf('z');
      expect(
        await endpoints.link.putAttributes(client, [put('z', 'other', value)]),
        [AttributesResult.unchanged],
      );
      expect(await changeSeqOf('z'), moved);
    });

    test('GH41-AC12: a missing link and a tombstone are notFound and stay '
        'as they are', () async {
      await endpoints.link.save(client, [link('gone').toData()]);
      await endpoints.link.update(client, [
        LinkStateData(
          link: link('gone').toData(),
          readChangedAt: saved,
          archivedChangedAt: saved,
          tagsChangedAt: saved,
          favoriteChangedAt: saved,
          deletedAt: DateTime.utc(2026, 12, 8),
        ),
      ]);
      final results = await endpoints.link.putAttributes(client, [
        put('missing', 'goodlinks', {}),
        put('gone', 'goodlinks', {}),
      ]);
      expect(results, [AttributesResult.notFound, AttributesResult.notFound]);
      final page = await endpoints.link.changes(client, null, 500);
      final gone = page.states.single;
      expect(gone.deletedAt, isNotNull);
      expect(decodeCustomAttributes(gone.link.customAttributes!), isEmpty);
      expect(page.states, hasLength(1));
    });

    test(
      'GH41-AC13: putAttributes refuses bad calls and changes nothing',
      () async {
        await endpoints.link.save(client, [link('a').toData()]);
        final before = await changeSeqOf('a');
        final bad = <List<AttributesUpdate>>[
          [for (var i = 0; i < 101; i++) put('a', 'goodlinks', {})],
          [put('a', 'Bad', {})],
          [put('a', 'a"b', {})],
          [put('a', 'goodlinks', [])],
          [
            AttributesUpdate(
              normalizedUrl: 'https://example.com/a',
              namespace: 'goodlinks',
              value: '{}, "x": {}',
            ),
          ],
          [
            AttributesUpdate(
              normalizedUrl: 'https://example.com/a',
              namespace: 'goodlinks',
              value: 'not json',
            ),
          ],
          // Valid first write, then a result over 64 KiB: all or nothing.
          [
            put('a', 'first', {'ok': true}),
            put('a', 'big', {'s': 'x' * 70000}),
          ],
        ];
        for (final call in bad) {
          await expectLater(
            endpoints.link.putAttributes(client, call),
            throwsA(isA<InvalidAttributesRequest>()),
          );
        }
        expect(await attributesOf('a'), isEmpty);
        expect(await changeSeqOf('a'), before);
      },
    );

    test(
      'GH41-AC14: save and update refuse attributes that break the rules',
      () async {
        final data = link('a').toData()..customAttributes = '{"Bad":{}}';
        await expectLater(
          endpoints.link.save(client, [data]),
          throwsA(isA<InvalidSaveRequest>()),
        );
        await expectLater(
          endpoints.link.update(client, [
            LinkStateData(
              link: data,
              readChangedAt: saved,
              archivedChangedAt: saved,
              tagsChangedAt: saved,
              favoriteChangedAt: saved,
            ),
          ]),
          throwsA(isA<InvalidUpdateRequest>()),
        );
      },
    );

    test('GH77-AC59: changes leaves the namespaces of omit out', () async {
      const atode = {
        'atode': {'note': 'a note'},
      };
      await endpoints.link.save(client, [
        link('a', attributes: {...goodlinks, ...atode}).toData(),
        link('b').toData(),
      ]);
      final all = await endpoints.link.changes(client, null, 500);
      final some = await endpoints.link.changes(
        client,
        null,
        500,
        omit: ['goodlinks'],
      );
      expect(decodeCustomAttributes(all.states.first.link.customAttributes!), {
        ...goodlinks,
        ...atode,
      });
      expect(
        decodeCustomAttributes(some.states.first.link.customAttributes!),
        atode,
      );
      expect(
        some.states.first.attributesChangedAt,
        all.states.first.attributesChangedAt,
      );
      expect(
        decodeCustomAttributes(some.states.last.link.customAttributes!),
        isEmpty,
      );
      expect(some.cursor, all.cursor);
      // Every other field is the same.
      expect(
        [
          for (final s in some.states)
            s.copyWith(link: s.link.copyWith(customAttributes: null)).toJson(),
        ],
        [
          for (final s in all.states)
            s.copyWith(link: s.link.copyWith(customAttributes: null)).toJson(),
        ],
      );
      // The database keeps the data.
      expect(await attributesOf('a'), {...goodlinks, ...atode});
      // An empty list is the same as no list.
      final none = await endpoints.link.changes(client, null, 500, omit: []);
      expect(
        none.states.first.link.customAttributes,
        all.states.first.link.customAttributes,
      );

      // The phone sends the smaller state back with a change of its own:
      // the server keeps every namespace (decision 51).
      final mine = some.states.first.toState();
      final readAt = saved.add(const Duration(days: 1));
      final merged = await endpoints.link.update(client, [
        mine
            .copyWith(link: mine.link.markRead(readAt), readChangedAt: readAt)
            .toData(),
      ]);
      expect(merged.single.link.readAt, readAt);
      expect(await attributesOf('a'), {...goodlinks, ...atode});
    });

    test('GH77-AC60: changes refuses an omit list that is not valid', () async {
      await expectLater(
        endpoints.link.changes(
          client,
          null,
          500,
          omit: [for (var i = 0; i < 9; i++) 'name$i'],
        ),
        throwsA(isA<InvalidListRequest>()),
      );
      await expectLater(
        endpoints.link.changes(client, null, 500, omit: ['Not A Name']),
        throwsA(isA<InvalidListRequest>()),
      );
    });
  });
}
