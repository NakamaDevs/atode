import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 15, 12);

Link link(String path, {DateTime? savedAt}) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: savedAt ?? noon,
  source: LinkSource.chromeExtension,
);

String keyOf(Link link) => '${KeyedLinkStore.keyPrefix}${link.normalizedUrl}';

void main() {
  late FakeStorageArea area;
  late KeyedLinkStore store;

  setUp(() {
    area = FakeStorageArea();
    store = KeyedLinkStore(area);
  });

  group('GH76-AC2: one key for each link', () {
    test(
      'saves, finds, lists, changes, and deletes as the old store',
      () async {
        final a = link('a', savedAt: noon);
        final b = link('b', savedAt: noon.add(const Duration(hours: 1)));
        expect((await store.save(a)).created, isTrue);
        expect((await store.save(a)).created, isFalse);
        await store.save(b);
        expect(await store.find(a.normalizedUrl), a);
        expect(await store.list(), [b, a]);
        await store.update(a.archive(noon));
        expect(await store.list(), [b]);
        expect(await store.list(includeArchived: true, limit: 1), [b]);
        expect(await store.delete(b.normalizedUrl), isTrue);
        expect(await store.delete(b.normalizedUrl), isFalse);
        expect(await store.list(includeArchived: true), [a.archive(noon)]);
        await expectLater(
          store.update(link('missing')),
          throwsA(isA<LinkNotFoundException>()),
        );
      },
    );

    test(
      'keeps each link under its own key, and a change writes one key',
      () async {
        final a = link('a');
        final b = link('b');
        await store.save(a);
        await store.save(b);
        expect(area.values.keys, containsAll([keyOf(a), keyOf(b)]));
        expect(area.values, isNot(contains(StorageAreaLinkStore.storageKey)));
        area.writtenKeys.clear();
        await store.update(a.markRead(noon));
        expect(area.writtenKeys, [keyOf(a)]);
      },
    );
  });

  group('GH76-AC3: the move from the old single value', () {
    test('moves every entry once, in writes of at most 500', () async {
      final old = StorageAreaLinkStore(area);
      final links = [for (var i = 0; i < 1001; i++) link('old/$i')];
      await old.writeAll(put: links);
      final raw = area.values[StorageAreaLinkStore.storageKey]!;
      area.values[StorageAreaLinkStore.storageKey] = raw.replaceFirst(
        '{',
        '{"https://example.com/broken":{"url":7},',
      );
      area.writes = 0;
      area.writtenKeys.clear();

      final listed = await store.list(includeArchived: true);

      expect(listed, hasLength(1001));
      expect(area.values, isNot(contains(StorageAreaLinkStore.storageKey)));
      final linkKeys = [
        for (final key in area.values.keys)
          if (key.startsWith(KeyedLinkStore.keyPrefix)) key,
      ];
      expect(linkKeys, hasLength(1002));
      expect(area.batchSizes.every((n) => n <= 500), isTrue);
      expect(area.batchSizes.fold<int>(0, (a, b) => a + b), 1002);

      area.writes = 0;
      final again = await KeyedLinkStore(area).list(includeArchived: true);
      expect(again, hasLength(1001));
      expect(area.writes, 0);
    });
  });

  group('GH77-AC49: the move never replaces a link with its own key', () {
    test('keeps the keyed link and moves the other entries', () async {
      final kept = link('a').markRead(noon.add(const Duration(hours: 1)));
      await store.save(kept);
      final other = link('b');
      // An older program wrote the old value again after the move.
      await StorageAreaLinkStore(area).writeAll(put: [link('a'), other]);

      final next = KeyedLinkStore(area);

      expect(await next.find(kept.normalizedUrl), kept);
      expect(await next.find(other.normalizedUrl), other);
      expect(area.values, isNot(contains(StorageAreaLinkStore.storageKey)));
    });

    test('GH77-AC48: a move that stopped starts again and stores each link '
        'one time', () async {
      final links = [for (var i = 0; i < 700; i++) link('old/$i')];
      await StorageAreaLinkStore(area).writeAll(put: links);
      // The first 500 entries moved before the stop.
      await area.setMany({
        for (final link in links.take(500)) keyOf(link): link.toJson(),
      });

      final listed = await store.list(includeArchived: true);

      expect(listed, hasLength(700));
      expect(area.values, isNot(contains(StorageAreaLinkStore.storageKey)));
    });
  });

  group('GH76-AC8: a store that does not move the old value', () {
    test('reads the old value too, and never writes', () async {
      final a = link('a');
      await StorageAreaLinkStore(area).writeAll(put: [a]);
      final reader = KeyedLinkStore(area, moveOldValue: false);
      area.writes = 0;

      expect(await reader.list(), [a]);
      expect(await reader.find(a.normalizedUrl), a);
      expect(area.writes, 0);
      expect(area.values, contains(StorageAreaLinkStore.storageKey));
    });
  });

  group('GH76-AC4: batches', () {
    for (final kind in ['StorageAreaLinkStore', 'KeyedLinkStore']) {
      test('$kind reads and writes once for a batch', () async {
        final BatchLinkStore batch = kind == 'KeyedLinkStore'
            ? store
            : StorageAreaLinkStore(area);
        final a = link('a');
        final b = link('b');
        final c = link('c');
        await batch.writeAll(put: [a, b, c]);
        // The first call of a KeyedLinkStore checks for the old value.
        await batch.find(a.normalizedUrl);
        area
          ..writes = 0
          ..reads = 0;

        await batch.writeAll(
          put: [a.markRead(noon), link('d')],
          remove: [b.normalizedUrl],
        );

        // Chrome has no call that sets and removes keys at once, so the
        // keyed store makes one set call and one remove call.
        expect(area.writes, kind == 'KeyedLinkStore' ? 2 : 1);
        expect(area.reads, lessThanOrEqualTo(1));
        area.reads = 0;
        final found = await batch.findAll([
          a.normalizedUrl,
          b.normalizedUrl,
          c.normalizedUrl,
          link('d').normalizedUrl,
        ]);
        expect(area.reads, 1);
        expect(found.keys.toSet(), {
          a.normalizedUrl,
          c.normalizedUrl,
          link('d').normalizedUrl,
        });
        expect(found[a.normalizedUrl], a.markRead(noon));
      });
    }
  });
}
