// The list cache of KeyedLinkStore on bucket files (GH-77 decision 45).
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 15, 12);

Link link(int i) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Link $i',
  savedAt: noon.add(Duration(seconds: i)),
  source: LinkSource.manual,
);

/// Counts the partition reads of [inner].
final class CountingArea implements PartitionedStorageArea {
  CountingArea(this.inner);

  final BucketFileStorageArea inner;
  final partitionReads = <int>[];
  var prefixReads = 0;

  @override
  int get partitionCount => inner.partitionCount;

  @override
  Future<String?> partitionStamp(int partition) =>
      inner.partitionStamp(partition);

  @override
  Future<PartitionRead> readPartition(int partition) {
    partitionReads.add(partition);
    return inner.readPartition(partition);
  }

  @override
  Future<Object?> get(String key) => inner.get(key);

  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) =>
      inner.getMany(keys);

  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) {
    prefixReads++;
    return inner.getPrefixed(prefix);
  }

  @override
  Future<void> set(String key, Object? value) => inner.set(key, value);

  @override
  Future<void> setMany(Map<String, Object?> items) => inner.setMany(items);

  @override
  Future<void> remove(String key) => inner.remove(key);

  @override
  Future<void> removeMany(Iterable<String> keys) => inner.removeMany(keys);
}

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('atode-list-cache-');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  CountingArea open() => CountingArea(
    BucketFileStorageArea(folder.path, bucketPrefix: KeyedLinkStore.keyPrefix),
  );

  test('GH77-AC56: a second list reads only the bucket files that '
      'changed', () async {
    final area = open();
    final store = KeyedLinkStore(area);
    final links = [for (var i = 0; i < 2000; i++) link(i)];
    await store.writeAll(put: links);

    final first = await store.list(includeArchived: true);

    expect(first, hasLength(2000));
    expect(area.partitionReads, isNotEmpty);
    expect(area.partitionReads.toSet(), hasLength(area.partitionReads.length));
    expect(area.prefixReads, 0);
    area.partitionReads.clear();

    expect(await store.list(includeArchived: true), first);
    expect(area.partitionReads, isEmpty, reason: 'Nothing changed.');

    await store.save(link(5000));
    final second = await store.list(includeArchived: true);

    expect(area.partitionReads, hasLength(1));
    expect(second.first, link(5000));
    expect(second.skip(1).toList(), first);
  });

  test('GH77-AC56: a list with a limit, and a list with no archived link, '
      'come from the same cache', () async {
    final area = open();
    final store = KeyedLinkStore(area);
    await store.writeAll(put: [link(1), link(2).archive(noon), link(3)]);

    expect(await store.list(), [link(3), link(1)]);
    area.partitionReads.clear();
    expect(await store.list(limit: 1), [link(3)]);
    expect(await store.list(includeArchived: true), hasLength(3));
    expect(area.partitionReads, isEmpty);
  });

  test('GH77-AC57: a list sees the change of another program', () async {
    final first = KeyedLinkStore(open());
    final secondArea = open();
    final second = KeyedLinkStore(secondArea);
    await first.writeAll(put: [for (var i = 0; i < 300; i++) link(i)]);
    expect(await first.list(includeArchived: true), hasLength(300));
    expect(await second.list(includeArchived: true), hasLength(300));
    secondArea.partitionReads.clear();

    final read = link(7).markRead(noon);
    await first.save(link(900));
    await first.update(read);
    await first.delete(link(8).normalizedUrl);

    final listed = await second.list(includeArchived: true);

    expect(listed, hasLength(300));
    expect(listed.first, link(900));
    expect(
      listed.firstWhere((l) => l.normalizedUrl == read.normalizedUrl),
      read,
    );
    expect(
      listed.any((l) => l.normalizedUrl == link(8).normalizedUrl),
      isFalse,
    );
    expect(secondArea.partitionReads.length, lessThanOrEqualTo(3));
  });

  test('an entry that is not readable stays out of the list and stays '
      'stored', () async {
    final area = open();
    final store = KeyedLinkStore(area);
    await store.save(link(1));
    await area.set('${KeyedLinkStore.keyPrefix}https://example.com/broken', {
      'url': 7,
    });

    expect(await store.list(), [link(1)]);
    expect(await store.list(), [link(1)]);
    expect(
      await area.get('${KeyedLinkStore.keyPrefix}https://example.com/broken'),
      {'url': 7},
    );
  });
}
