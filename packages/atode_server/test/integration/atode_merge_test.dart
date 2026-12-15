@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/link_mapping.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

final saved = DateTime.utc(2026, 12, 7);
final t0 = DateTime.utc(2026, 12, 15, 9);
DateTime at(int minutes) => t0.add(Duration(minutes: minutes));

Link link(String path) => Link.capture(
  url: 'https://example.com/$path',
  title: 'Synthetic link $path',
  savedAt: saved,
  source: LinkSource.goodLinks,
);

AttributesUpdate put(String path, String namespace, Object value) =>
    AttributesUpdate(
      normalizedUrl: 'https://example.com/$path',
      namespace: namespace,
      value: jsonEncode(value),
    );

Map<String, Object?> highlight(String id, int minutes) =>
    withHighlight(const {}, 'Synthetic line $id.', id: id, at: at(minutes));

List<Object?> idsOf(Map<String, Object?> value) => [
  for (final item in (value['highlights'] as List?) ?? const [])
    (item! as Map)['id'],
];

void main() {
  withServerpod('Given the atode namespace on the server (GH-83)', (
    unauthenticated,
    endpoints,
  ) {
    late TestSessionBuilder client;

    setUp(() async {
      final accounts = Accounts(unauthenticated.build());
      final account = await accounts.findOrCreate(
        githubUserId: 83,
        githubLogin: 'tester83',
      );
      final created = await accounts.createClient(account.id!, 'GH-83');
      client = unauthenticated.copyWith(
        authentication: AuthenticationOverride.authenticationInfo(
          created.client.accountId.uuid,
          {},
          authId: created.client.id!.uuid,
        ),
      );
      await endpoints.link.save(client, [link('a').toData()]);
    });

    Future<Map<String, Object?>> attributesOf(String path) async {
      final page = await endpoints.link.list(client, null, 500);
      final data = page.links.singleWhere(
        (l) => l.normalizedUrl == 'https://example.com/$path',
      );
      return decodeCustomAttributes(data.customAttributes!);
    }

    Future<Map<String, Object?>> atodeOf(String path) async =>
        (await attributesOf(path))['atode']! as Map<String, Object?>;

    Future<List<Object?>> changeOf(String path) async {
      final result = await client.build().db.unsafeQuery(
        'SELECT "changeSeq", "attributesChangedAt" FROM link '
        "WHERE \"normalizedUrl\" = 'https://example.com/$path'",
      );
      return result.single.toList();
    }

    test('GH83-AC1: two writes of two devices both stay', () async {
      expect(
        await endpoints.link.putAttributes(client, [
          put('a', 'atode', highlight('ha', 1)),
        ]),
        [AttributesResult.updated],
      );
      expect(
        await endpoints.link.putAttributes(client, [
          put('a', 'atode', highlight('hb', 2)),
        ]),
        [AttributesResult.updated],
      );
      final atode = await atodeOf('a');
      expect(idsOf(atode), ['ha', 'hb']);
      expect(atode['source'], 'atode');
      expect(DateTime.parse(atode['importedAt']! as String).isUtc, isTrue);
    });

    test(
      'GH83-AC2: the later note and a tombstone win on the server',
      () async {
        final first = withNote(highlight('ha', 1), 'First', at: at(1));
        await endpoints.link.putAttributes(client, [put('a', 'atode', first)]);
        final later = withoutHighlight(
          withNote(first, 'Later', at: at(5)),
          'ha',
          at: at(5),
        );
        await endpoints.link.putAttributes(client, [put('a', 'atode', later)]);
        var atode = await atodeOf('a');
        expect(atode['note'], 'Later');
        expect(atode['highlights'], [
          {'id': 'ha', 'deletedAt': at(5).toIso8601String()},
        ]);

        final older = withNote(const {}, 'Older', at: at(3));
        await endpoints.link.putAttributes(client, [put('a', 'atode', older)]);
        atode = await atodeOf('a');
        expect(atode['note'], 'Later');
      },
    );

    test(
      'GH83-AC3: a write that merges to the stored value is unchanged',
      () async {
        final value = withNote(highlight('ha', 1), 'Kept', at: at(5));
        await endpoints.link.putAttributes(client, [put('a', 'atode', value)]);
        final before = await changeOf('a');
        final stored = await atodeOf('a');
        final older = withNote(const {}, 'Older', at: at(2));
        expect(
          await endpoints.link.putAttributes(client, [
            put('a', 'atode', older),
          ]),
          [AttributesResult.unchanged],
        );
        expect(await changeOf('a'), before);
        expect(await atodeOf('a'), stored);
      },
    );

    test('GH83-AC4: other namespaces still replace', () async {
      await endpoints.link.putAttributes(client, [
        put('a', 'goodlinks', {'x': 1, 'y': 2}),
      ]);
      await endpoints.link.putAttributes(client, [
        put('a', 'goodlinks', {'x': 1}),
      ]);
      final goodlinks =
          (await attributesOf('a'))['goodlinks']! as Map<String, Object?>;
      expect(goodlinks.containsKey('y'), isFalse);
      expect(goodlinks['x'], 1);
    });

    test(
      'GH83-AC5: a merge that breaks the size limit stores nothing',
      () async {
        Map<String, Object?> many(String prefix, int minutes) {
          var value = <String, Object?>{};
          for (var i = 0; i < 20; i++) {
            value = withHighlight(
              value,
              '$prefix$i ${'x' * 1900}',
              id: 'h$prefix${i.toString().padLeft(15, '0')}',
              at: at(minutes),
            );
          }
          return value;
        }

        final first = many('a', 1);
        expect(
          await endpoints.link.putAttributes(client, [
            put('a', 'atode', first),
          ]),
          [AttributesResult.updated],
        );
        final before = await changeOf('a');
        final stored = await atodeOf('a');
        await expectLater(
          endpoints.link.putAttributes(client, [
            put('a', 'atode', many('b', 2)),
          ]),
          throwsA(isA<InvalidAttributesRequest>()),
        );
        expect(await changeOf('a'), before);
        expect(await atodeOf('a'), stored);
      },
    );
  });

  withServerpod(
    'Given parallel writes to the atode namespace (GH-83)',
    rollbackDatabase: RollbackDatabase.disabled,
    (unauthenticated, endpoints) {
      late TestSessionBuilder client;

      setUpAll(() async {
        final accounts = Accounts(unauthenticated.build());
        final account = await accounts.findOrCreate(
          githubUserId: 8306,
          githubLogin: 'tester8306',
        );
        final created = await accounts.createClient(account.id!, 'GH-83');
        client = unauthenticated.copyWith(
          authentication: AuthenticationOverride.authenticationInfo(
            created.client.accountId.uuid,
            {},
            authId: created.client.id!.uuid,
          ),
        );
      });
      tearDownAll(() async {
        await LinkRow.db.deleteWhere(
          unauthenticated.build(),
          where: (t) => t.id.notEquals(null),
        );
        await AccountRow.db.deleteWhere(
          unauthenticated.build(),
          where: (t) => t.id.notEquals(null),
        );
      });

      test('GH83-AC6: parallel writes keep the work of each', () async {
        await endpoints.link.save(client, [link('a').toData()]);
        final results = await Future.wait([
          for (var i = 0; i < 10; i++)
            endpoints.link.putAttributes(client, [
              put('a', 'atode', highlight('h$i', i)),
            ]),
        ]);
        expect(
          results.expand((r) => r),
          everyElement(AttributesResult.updated),
        );
        final page = await endpoints.link.list(client, null, 500);
        final atode =
            decodeCustomAttributes(
                  page.links.single.customAttributes!,
                )['atode']!
                as Map<String, Object?>;
        expect(idsOf(atode), [for (var i = 0; i < 10; i++) 'h$i']);
      });
    },
  );
}
