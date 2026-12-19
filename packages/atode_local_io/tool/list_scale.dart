// Measures what a client with the whole library open pays (GH-108).
//
//     dart compile exe tool/list_scale.dart -o list_scale
//     list_scale fill <folder> <links> [--no-attributes]
//     list_scale full <folder>
//
// `fill` writes synthetic links into bucket files. `full` does, in a new
// process, what the desktop and mobile controllers did before GH-108: it
// lists every link, filters a tab, and lists again after one change and
// after one sync page of links that the store already has.
//
// The folder must be new or from this tool.
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';

Link syntheticLink(int index, {bool attributes = true}) {
  final at = DateTime.utc(2015).add(Duration(minutes: 20 * index));
  var link = Link.capture(
    url: 'https://site${index % 900}.example/articles/$index',
    title: 'Synthetic link $index with a title of a usual length',
    savedAt: at,
    source: LinkSource.goodLinks,
  );
  if (index % 10 < 3) link = link.archive(at.add(const Duration(days: 2)));
  if (index % 10 > 6) link = link.markRead(at.add(const Duration(days: 1)));
  if (!attributes) return link;
  return link.copyWith(
    customAttributes: {
      'goodlinks': {
        'source': 'goodlinks',
        'fields': {'id': 'id-$index', 'summary': 'summary text ' * 70},
        'highlights': <Object?>[],
      },
    },
  );
}

KeyedLinkStore _open(String folder) => KeyedLinkStore(
  BucketFileStorageArea(folder, bucketPrefix: KeyedLinkStore.keyPrefix),
);

Future<T> _time<T>(String label, Future<T> Function() step) async {
  final watch = Stopwatch()..start();
  final result = await step();
  stdout.writeln(
    '$label: ${(watch.elapsedMicroseconds / 1000).toStringAsFixed(1)} ms, '
    'rss ${ProcessInfo.currentRss >> 20} MiB',
  );
  return result;
}

Future<void> main(List<String> arguments) async {
  final [command, folder, ...rest] = arguments;
  final store = _open(folder);
  switch (command) {
    case 'fill':
      final count = int.parse(rest.first);
      final attributes = !rest.contains('--no-attributes');
      await _time('fill $count links', () async {
        for (var start = 0; start < count; start += 5000) {
          await store.writeAll(
            put: [
              for (var i = start; i < start + 5000 && i < count; i++)
                syntheticLink(i, attributes: attributes),
            ],
          );
        }
      });
    case 'full':
      final all = await _time(
        'first list of every link',
        () => store.list(includeArchived: true),
      );
      final unread = await _time(
        'filter the unread tab',
        () async => [
          for (final link in all)
            if (!link.isArchived && !link.isRead) link,
        ],
      );
      stdout.writeln('links ${all.length}, unread ${unread.length}');
      await _time('mark one link read, and list', () async {
        await store.update(unread.first.markRead(DateTime.utc(2026)));
        await store.list(includeArchived: true);
      });
      final page = [for (var i = 0; i < 500; i++) all[i * (all.length ~/ 500)]];
      await _time('sync page: find 500 stored links', () async {
        await store.findAll([for (final link in page) link.normalizedUrl]);
      });
      await _time('sync page: write 500 links', () async {
        await store.writeAll(
          put: [for (final link in page) link.copyWith(title: 'New title')],
        );
      });
      await _time(
        'list after the sync page',
        () => store.list(includeArchived: true),
      );
      stdout.writeln('peak rss ${ProcessInfo.maxRss >> 20} MiB');
    default:
      throw ArgumentError(command);
  }
}
