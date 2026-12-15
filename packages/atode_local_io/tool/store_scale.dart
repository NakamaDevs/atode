// Measures the client link stores with many links (GH-77).
//
//     dart run tool/store_scale.dart [--no-attributes] [links ...]
//     dart run tool/store_scale.dart --keyed [--no-attributes] [links ...]
//
// With `--keyed` it measures the keyed store on bucket files. Without it,
// it measures the one-key store, as follows.
//
// For each size it fills a store that keeps its value as one JSON file, as
// the mobile app and the CLI do. Then it times what the sync engine does
// for one link that it pulls: one `find` and one `save`. The links are
// synthetic, with about 1 KiB of `customAttributes`, or none with
// `--no-attributes`.
import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';

/// Keeps each key as one JSON file, like `FileStorageArea` of the apps.
final class _FileArea implements StorageArea {
  _FileArea(this.folder);

  final Directory folder;

  File _file(String key) => File('${folder.path}/$key.json');

  @override
  Future<Object?> get(String key) async {
    final file = _file(key);
    if (!file.existsSync()) return null;
    return jsonDecode(await file.readAsString());
  }

  @override
  Future<void> set(String key, Object? value) async {
    final temporary = File('${_file(key).path}.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(_file(key).path);
  }

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    if (file.existsSync()) await file.delete();
  }
}

Map<String, Object?> _link(int index, {required bool attributes}) => {
  ...Link.capture(
    url: 'https://load.example/a/$index',
    title: 'Load link $index with a title of a usual length',
    savedAt: DateTime.utc(2015).add(Duration(minutes: 40 * index)),
    source: LinkSource.goodLinks,
  ).toJson(),
  if (attributes)
    'customAttributes': {
      'goodlinks': {
        'source': 'goodlinks',
        'importedAt': '2026-12-14T10:00:00.000Z',
        'fields': {'id': 'id-$index', 'summary': 'summary text ' * 70},
        'highlights': <Object?>[],
      },
    },
};

/// Times the keyed store on bucket files: a first sync in pages of 500,
/// then one save, one find, and one list of every link.
Future<void> _keyed(List<int> sizes, {required bool attributes}) async {
  stdout.writeln(
    'Keyed link store on bucket files, '
    '${attributes ? 'with' : 'without'} customAttributes',
  );
  stdout.writeln(
    'links, folder MB, all pages s, last page ms, save ms, find ms, list ms',
  );
  for (final size in sizes) {
    final folder = Directory.systemTemp.createTempSync('atode-store-scale-');
    try {
      final store = KeyedLinkStore(
        BucketFileStorageArea(
          folder.path,
          bucketPrefix: KeyedLinkStore.keyPrefix,
        ),
      );
      final all = Stopwatch()..start();
      var lastPage = 0;
      for (var start = 0; start < size; start += 500) {
        final page = Stopwatch()..start();
        final links = [
          for (var i = start; i < start + 500 && i < size; i++)
            Link.fromJson(_link(i, attributes: attributes)),
        ];
        await store.findAll([for (final link in links) link.normalizedUrl]);
        await store.writeAll(put: links);
        lastPage = page.elapsedMilliseconds;
      }
      all.stop();
      var bytes = 0;
      for (final entity in folder.listSync()) {
        if (entity is File) bytes += entity.lengthSync();
      }
      final save = Stopwatch()..start();
      await store.save(Link.fromJson(_link(size, attributes: attributes)));
      save.stop();
      final find = Stopwatch()..start();
      await store.find('https://load.example/a/7');
      find.stop();
      final list = Stopwatch()..start();
      final links = await store.list(includeArchived: true);
      list.stop();
      if (links.length != size + 1) throw StateError('${links.length} links');
      stdout.writeln(
        '$size, ${(bytes / 1e6).toStringAsFixed(1)}, '
        '${(all.elapsedMilliseconds / 1000).toStringAsFixed(1)}, $lastPage, '
        '${save.elapsedMilliseconds}, ${find.elapsedMilliseconds}, '
        '${list.elapsedMilliseconds}',
      );
    } finally {
      folder.deleteSync(recursive: true);
    }
  }
}

Future<void> main(List<String> arguments) async {
  final attributes = !arguments.contains('--no-attributes');
  if (arguments.contains('--keyed')) {
    return _keyed([
      for (final argument in arguments)
        if (int.tryParse(argument) case final int size) size,
    ], attributes: attributes);
  }
  final sizes = [
    for (final argument in arguments)
      if (int.tryParse(argument) case final int size) size,
  ];
  if (sizes.isEmpty) sizes.addAll([1000, 5000, 20000]);
  stdout.writeln(
    'One-key link store, ${attributes ? 'with' : 'without'} customAttributes',
  );
  stdout.writeln('links, file MB, find ms, save ms, one pulled link ms');
  for (final size in sizes) {
    final folder = Directory.systemTemp.createTempSync('atode-store-scale-');
    try {
      final area = _FileArea(folder);
      await area.set(StorageAreaLinkStore.storageKey, {
        for (var i = 0; i < size; i++)
          'https://load.example/a/$i': _link(i, attributes: attributes),
      });
      final megabytes =
          File('${folder.path}/${StorageAreaLinkStore.storageKey}.json')
              .lengthSync() /
          1e6;
      final store = StorageAreaLinkStore(area);
      const rounds = 3;
      final find = Stopwatch()..start();
      for (var i = 0; i < rounds; i++) {
        await store.find('https://load.example/new/$i');
      }
      find.stop();
      final save = Stopwatch()..start();
      for (var i = 0; i < rounds; i++) {
        final json = _link(size + i, attributes: attributes);
        await store.save(Link.fromJson(json));
      }
      save.stop();
      final findMs = find.elapsedMilliseconds / rounds;
      final saveMs = save.elapsedMilliseconds / rounds;
      stdout.writeln(
        '$size, ${megabytes.toStringAsFixed(1)}, '
        '${findMs.toStringAsFixed(0)}, ${saveMs.toStringAsFixed(0)}, '
        '${(findMs + saveMs).toStringAsFixed(0)}',
      );
    } finally {
      folder.deleteSync(recursive: true);
    }
  }
}
