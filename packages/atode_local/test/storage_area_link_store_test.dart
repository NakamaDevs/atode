import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:test/test.dart';

const key = StorageAreaLinkStore.storageKey;

Link link(String path) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: DateTime.utc(2026, 12, 7),
  source: LinkSource.chromeExtension,
);

void main() {
  group('M3-AC1: StorageAreaLinkStore', () {
    linkStoreContract(() async => StorageAreaLinkStore(FakeStorageArea()));
  });

  group('StorageAreaLinkStore', () {
    test(
      'M3-AC2: a new store over the same area lists the same links',
      () async {
        final area = FakeStorageArea();
        final first = StorageAreaLinkStore(area);
        await first.save(link('a'));
        await first.save(link('b'));
        final reopened = StorageAreaLinkStore(area);
        expect(await reopened.list(), await first.list());
        final stored = jsonDecode(area.values[key]!) as Map<String, Object?>;
        expect(stored.keys.toSet(), {
          link('a').normalizedUrl,
          link('b').normalizedUrl,
        });
        expect(stored[link('a').normalizedUrl], link('a').toJson());
      },
    );

    test('M3-AC3: a save to the key of an unreadable entry keeps it', () async {
      final area = FakeStorageArea();
      final broken = {'url': 'javascript:alert(1)', 'title': 'x'};
      area.values[key] = jsonEncode({'https://bad.example/': broken});
      final store = StorageAreaLinkStore(area);
      final same = Link.capture(
        url: 'https://bad.example/',
        title: 'Bad',
        savedAt: DateTime.utc(2026, 12, 7),
        source: LinkSource.chromeExtension,
      );
      expect(same.normalizedUrl, 'https://bad.example/');
      await expectLater(store.save(same), throwsFormatException);
      expect(jsonDecode(area.values[key]!), {'https://bad.example/': broken});
      expect(area.writes, 0);
    });

    test('M3-AC3: skips an unreadable entry and keeps it on writes', () async {
      final area = FakeStorageArea();
      final broken = {'url': 'javascript:alert(1)', 'title': 'x'};
      area.values[key] = jsonEncode({
        'https://bad.example/': broken,
        link('a').normalizedUrl: link('a').toJson(),
      });
      final store = StorageAreaLinkStore(area);
      expect(await store.list(includeArchived: true), [link('a')]);
      expect(await store.find('https://bad.example/'), isNull);
      await store.save(link('b'));
      await store.delete(link('a').normalizedUrl);
      final stored = jsonDecode(area.values[key]!) as Map<String, Object?>;
      expect(stored['https://bad.example/'], broken);
      expect(stored.keys.toSet(), {
        'https://bad.example/',
        link('b').normalizedUrl,
      });
    });

    test('GH69-AC1: deleteAll removes many links with one write', () async {
      final area = FakeStorageArea();
      final store = StorageAreaLinkStore(area);
      for (final path in ['a', 'b', 'c']) {
        await store.save(link(path));
      }
      area.writes = 0;
      final removed = await store.deleteAll([
        link('a').normalizedUrl,
        link('c').normalizedUrl,
        'https://example.com/missing',
      ]);
      expect(removed, {link('a').normalizedUrl, link('c').normalizedUrl});
      expect(await store.list(), [link('b')]);
      expect(area.writes, 1);
      area.writes = 0;
      expect(await store.deleteAll(['https://example.com/missing']), isEmpty);
      expect(area.writes, 0);
    });

    test('M3-AC3: refuses a stored value that is not an object', () async {
      for (final value in ['[]', '"text"', '42']) {
        final area = FakeStorageArea()..values[key] = value;
        final store = StorageAreaLinkStore(area);
        await expectLater(store.list(), throwsFormatException);
        await expectLater(store.save(link('a')), throwsFormatException);
        await expectLater(store.delete('x'), throwsFormatException);
        expect(area.values[key], value);
        expect(area.writes, 0);
      }
    });
  });

  test('GH41-AC16: a link keeps its customAttributes after a reopen', () async {
    final area = FakeStorageArea();
    final link =
        Link.capture(
          url: 'https://example.com/a',
          title: 'Synthetic link 000001',
          savedAt: DateTime.utc(2026, 12, 14),
          source: LinkSource.goodLinks,
        ).copyWith(
          customAttributes: {
            'goodlinks': {
              'fields': {'id': 'g1', 'wordCount': 1200},
            },
          },
        );
    await StorageAreaLinkStore(area).save(link);
    final reopened = await StorageAreaLinkStore(area).find(link.normalizedUrl);
    expect(reopened, link);
    expect(reopened!.customAttributes, link.customAttributes);
  });
}
