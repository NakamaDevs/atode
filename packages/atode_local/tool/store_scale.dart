// Measures the one-key link store with many links (GH-77).
//
//     dart run tool/store_scale.dart [links ...]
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

Future<void> main(List<String> arguments) async {
  final attributes = !arguments.contains('--no-attributes');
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
