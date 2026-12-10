import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

import 'fixtures/storage_before_move.dart';

/// A [FakeStorageArea] that holds what extension 0.6.0 stored.
FakeStorageArea _before() {
  final area = FakeStorageArea();
  final values = jsonDecode(storageBeforeMove) as Map<String, Object?>;
  for (final entry in values.entries) {
    area.values[entry.key] = jsonEncode(entry.value);
  }
  return area;
}

void main() {
  group('GH17-AC6: the moved code reads the storage of 0.6.0', () {
    final t = DateTime.utc(2026, 12, 9, 10);

    test('the keys stay the same', () {
      expect(StorageAreaLinkStore.storageKey, 'atode.links.v1');
      expect(SyncStateStore.key, 'atode.sync.v1');
      expect(StorageAreaSyncSettings.key, 'atode.settings.v1');
    });

    test('every link, with its fields', () async {
      final links = await StorageAreaLinkStore(_before())
          .list(includeArchived: true);
      expect(links.map((link) => link.normalizedUrl), {
        'https://example.com/a',
        'https://example.org/b?x=1',
        'https://example.net/c',
      });
      final b = links.singleWhere((link) => link.title == 'B');
      expect(b.favorite, isTrue);
      expect(b.tags, ['news', 'dart']);
      expect(b.readAt, t);
      expect(b.source, LinkSource.chromeExtension);
    });

    test('the settings', () async {
      final settings = await StorageAreaSyncSettings(_before()).read();
      expect(settings?.serverUrl, 'https://atode.example/');
      expect(settings?.token, 'fake-test-token-0123456789abcdefghij');
    });

    test('the sync state: queue, changes, cursor, and backoff', () async {
      final state = await SyncStateStore(_before()).read();
      expect(state.serverUrl, 'https://atode.example/');
      expect(state.cursor, 'cursor-1');
      expect(state.pending, ['https://example.com/a']);
      expect(state.tracksChanges, isTrue);
      expect(state.changes.keys, {
        'https://example.org/b?x=1',
        'https://example.com/gone',
      });
      expect(
        state.changes['https://example.org/b?x=1'],
        PendingChange(
          favoriteChangedAt: t.add(const Duration(minutes: 1)),
          tagsChangedAt: t.add(const Duration(minutes: 2)),
        ),
      );
      final gone = state.changes['https://example.com/gone']!;
      expect(gone.isDelete, isTrue);
      expect(gone.deletedAt, t.add(const Duration(minutes: 3)));
      expect(gone.link?.title, 'Gone');
      expect(state.syncedAt, t.add(const Duration(minutes: 4)));
      expect(state.error, 'The server is not reachable.');
      expect(state.retryAt, t.add(const Duration(minutes: 5)));
      expect(state.retries, 2);
      expect(state.unsynced, ['https://example.net/c']);
    });

    test('a write keeps the same JSON', () async {
      final area = _before();
      final before = jsonDecode(storageBeforeMove) as Map<String, Object?>;
      final state = SyncStateStore(area);
      await state.write(await state.read());
      final settings = StorageAreaSyncSettings(area);
      await settings.write((await settings.read())!);
      final links = StorageAreaLinkStore(area);
      final b = (await links.find('https://example.org/b?x=1'))!;
      await links.update(b);
      for (final key in before.keys) {
        expect(jsonDecode(area.values[key]!), before[key], reason: key);
      }
    });
  });
}
