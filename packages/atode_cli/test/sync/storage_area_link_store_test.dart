import 'package:atode_cli/src/sync/storage_area_link_store.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:test/test.dart';

import 'fake_storage_area.dart';

Link link(int i, {String title = ''}) => Link.capture(
  url: 'https://example.com/$i',
  title: title,
  savedAt: DateTime.utc(2026, 12, 9, 0, 0, i),
  source: LinkSource.manual,
);

void main() {
  group('GH34-AC9: StorageAreaLinkStore meets the LinkStore contract', () {
    linkStoreContract(() async => StorageAreaLinkStore(FakeStorageArea()));
  });

  test('GH34-AC9: the store uses the storage key of the extension', () {
    expect(StorageAreaLinkStore.storageKey, 'atode.links.v1');
  });

  test('GH34-AC11: apply stores and removes many links with one read and '
      'one write', () async {
    final area = FakeStorageArea();
    final store = StorageAreaLinkStore(area);
    await store.save(link(1));
    await store.save(link(2));
    area
      ..reads = 0
      ..writes = 0;

    await store.apply(
      put: [link(2).markRead(DateTime.utc(2026, 12, 10)), link(3), link(4)],
      remove: [link(1).normalizedUrl, link(4).normalizedUrl, 'https://no/'],
    );

    expect(area.reads, 1);
    expect(area.writes, 1);
    final all = await store.readAll();
    expect(all.keys, {link(2).normalizedUrl, link(3).normalizedUrl});
    expect(all[link(2).normalizedUrl]!.isRead, isTrue);
  });

  test('GH34-AC11: apply with nothing to change does not write', () async {
    final area = FakeStorageArea();
    final store = StorageAreaLinkStore(area);
    await store.save(link(1));
    area.writes = 0;
    await store.apply(put: [link(1)], remove: ['https://no/']);
    expect(area.writes, 0);
  });

  test('GH34-AC9: apply keeps an entry that it cannot read', () async {
    final area = FakeStorageArea();
    await area.set(StorageAreaLinkStore.storageKey, {
      'https://broken.example/': {'url': 7},
    });
    final store = StorageAreaLinkStore(area);
    await store.apply(put: [link(1)]);
    final raw = await area.get(StorageAreaLinkStore.storageKey) as Map;
    expect(raw.keys, {'https://broken.example/', link(1).normalizedUrl});
    expect(await store.readAll(), hasLength(1));
  });
}
