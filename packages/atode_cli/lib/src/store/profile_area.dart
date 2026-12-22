import 'dart:io';
import 'dart:math';

import 'package:atode_local_io/atode_local_io.dart';

import '../sync/storage_area.dart';
import 'file_storage_area.dart';

/// The key of the single value that held every link before the bucket
/// files. The store moves its entries at the first use (GH77-AC47).
const oldLinksKey = 'atode.links.v1';

/// Opens the storage of the profile in [folder] (GH-77 Part 5).
///
/// Each link lives in a bucket file, so a save writes one small file and
/// the profile stays fast with 150,000 links. Every other key is one
/// file, `<key>.json`, as in the versions before, so the settings and the
/// sync queue stay. The folder has mode `0700` and each file mode `0600`
/// (GH77-AC50).
///
/// Two processes must not write at the same time: hold the `ProfileLock`
/// of the folder.
KeyedStorageArea openProfileArea(Directory folder) => BucketFileStorageArea(
  folder.path,
  bucketPrefix: KeyedLinkStore.keyPrefix,
  plain: FileStorageArea(folder),
  prepareFolder: () => ensurePrivateFolder(folder),
  fileCreated: (path) => setMode(path, 0x180),
);

/// The stored record of each link of [area], as `Link.toJson` wrote it, in
/// the order of the normalized urls and in pages of [size], for a backup
/// (GH77-AC54, GH94-AC3). A record that is not readable is there too, as it
/// is stored. A record that goes while the caller reads is not there.
///
/// It moves the old single value first, when there is one, so the caller
/// holds the lock of the profile. Throws [FormatException] when the old
/// value is not a JSON object.
Future<Stream<List<Object?>>> storedLinkPages(
  KeyedStorageArea area, {
  int size = 1000,
}) async {
  await KeyedLinkStore(area).ready();
  if (area is! KeyListArea) {
    final stored = await area.getPrefixed(KeyedLinkStore.keyPrefix);
    final keys = stored.keys.toList()..sort();
    return Stream.value([for (final key in keys) stored[key]]);
  }
  final keys = await area.keysWithPrefix(KeyedLinkStore.keyPrefix)
    ..sort();
  return _pages(area, keys, size);
}

Stream<List<Object?>> _pages(
  KeyedStorageArea area,
  List<String> keys,
  int size,
) async* {
  for (var start = 0; start < keys.length; start += size) {
    final page = keys.sublist(start, min(start + size, keys.length));
    final stored = await area.getMany(page);
    yield [
      for (final key in page)
        if (stored.containsKey(key)) stored[key],
    ];
  }
}
