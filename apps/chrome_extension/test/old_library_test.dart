import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late FakeStorageArea area;
  late Outbox outbox;

  setUp(() {
    area = FakeStorageArea();
    outbox = Outbox(area);
  });

  Iterable<String> oldKeys() => area.values.keys.where(
    (key) =>
        key.startsWith(KeyedLinkStore.keyPrefix) ||
        key == StorageAreaLinkStore.storageKey ||
        key == SyncStateStore.key,
  );

  test(
    'GH77-AC42 the update removes the old library and keeps unsent work',
    () async {
      final store = KeyedLinkStore(area);
      for (final path in ['a', 'b', 'c', 'd']) {
        await store.save(link(path));
      }
      await store.update(link('b').markRead(later));
      await SyncStateStore(area).write(
        SyncState(
          cursor: 'c1',
          syncedAt: saved,
          // A new save, a read change, and a delete that the sync did not
          // send. Link d is on the server as it is.
          pending: [link('a').normalizedUrl],
          changes: {
            link('b').normalizedUrl: PendingChange(readChangedAt: later),
            link('gone').normalizedUrl: PendingChange.deleted(
              link('gone'),
              later,
            ),
          },
        ),
      );
      await StorageAreaSyncSettings(area).write(settings);

      expect(await removeOldLibrary(area, outbox), isTrue);

      final waiting = {
        for (final state in await outbox.read()) state.key: state,
      };
      expect(waiting.keys, {
        link('a').normalizedUrl,
        link('b').normalizedUrl,
        link('gone').normalizedUrl,
      });
      expect(waiting[link('b').normalizedUrl]!.link.readAt, later);
      expect(waiting[link('b').normalizedUrl]!.readChangedAt, later);
      expect(waiting[link('gone').normalizedUrl]!.deletedAt, later);
      expect(oldKeys(), isEmpty);
      // The settings stay: the person stays signed in.
      expect(await StorageAreaSyncSettings(area).read(), isNotNull);

      // A second start changes nothing.
      final before = Map.of(area.values);
      expect(await removeOldLibrary(area, outbox), isFalse);
      expect(area.values, before);
    },
  );

  test('GH77-AC43 an extension that never synced keeps every link', () async {
    // The single value of 0.11.0 and older.
    final old = StorageAreaLinkStore(area);
    for (final path in ['a', 'b', 'c']) {
      await old.save(link(path));
    }
    expect(await removeOldLibrary(area, outbox), isTrue);
    expect(
      {for (final state in await outbox.read()) state.link.url},
      {
        'https://example.com/a',
        'https://example.com/b',
        'https://example.com/c',
      },
    );
    expect(oldKeys(), isEmpty);
  });

  test('a new install has nothing to remove and sets the flag', () async {
    expect(await removeOldLibrary(area, outbox), isFalse);
    expect(await outbox.read(), isEmpty);
    expect(await area.get(oldLibraryRemovedKey), isTrue);
  });
}
