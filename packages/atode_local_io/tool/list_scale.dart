// Measures what a client with the whole library open pays (GH-108).
//
//     dart compile exe tool/list_scale.dart -o list_scale
//     list_scale fill <folder> <links> [--no-attributes]
//     list_scale full <folder>
//     list_scale paged <folder>
//
// `fill` writes synthetic links into bucket files. `full` does, in a new
// process, what the desktop and mobile controllers did before GH-108: it
// lists every link, filters a tab, and lists again after one change and
// after one sync page of links that the store already has. `paged` does the
// same steps with the pages of `KeyedLinkStore.snapshot`. Run it two times:
// the first run makes the file links.index.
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

/// The peak memory of this process in MiB. On Linux, [ProcessInfo.maxRss]
/// also has the peak of the program that started this one, so a test runner
/// of 220 MiB shows as 220 MiB here. `VmHWM` starts at zero with the program.
int get _peakRss {
  final status = File('/proc/self/status');
  if (!status.existsSync()) return ProcessInfo.maxRss >> 20;
  final line = status.readAsLinesSync().firstWhere(
    (line) => line.startsWith('VmHWM:'),
  );
  return int.parse(RegExp(r'\d+').firstMatch(line)![0]!) >> 10;
}

/// Appends the bytes of one sync page to 256 files and flushes each one, as
/// the store does. This is the part of a write that only the disk decides.
Future<void> _flushFiles(Directory folder) async {
  final bytes = List.filled(2600, 32);
  for (var i = 0; i < 256; i++) {
    await File('${folder.path}/$i')
        .writeAsBytes(bytes, mode: FileMode.append, flush: true);
  }
}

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
      stdout.writeln('peak rss $_peakRss MiB');
    case 'paged':
      final live = await _time('first snapshot and page', () async {
        final live = await store.snapshot(LinkView.live);
        await live.read(0, 100);
        return live;
      });
      stdout.writeln('links ${live.length}');
      final times = <int>[];
      for (var i = 0; i < 200; i++) {
        final watch = Stopwatch()..start();
        await live.read((i * 7919 * 100) % live.length, 100);
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      stdout.writeln(
        'page of 100 at any place: median ${times[100] / 1000} ms, '
        'p95 ${times[190] / 1000} ms, max ${times.last / 1000} ms',
      );
      final first = (await live.read(0, 1)).single!;
      await _time('mark one link read, and first page', () async {
        await store.update(first.markRead(DateTime.utc(2026)));
        await (await store.snapshot(LinkView.unread)).read(0, 100);
      });
      final disk = Directory('$folder-disk')..createSync();
      for (var round = 0; round <= 5; round++) {
        final page = [
          for (var i = 0; i < 500; i++)
            (await live.read(i * (live.length ~/ 500), 1)).single!,
        ];
        await _time('sync page $round: find 500 stored links', () async {
          await store.findAll([for (final link in page) link.normalizedUrl]);
        });
        await _time('sync page $round: write 500 links', () async {
          await store.writeAll(
            put: [
              for (final link in page) link.copyWith(title: 'Round $round'),
            ],
          );
        });
        await _time('sync page $round: snapshot and first page', () async {
          await (await store.snapshot(LinkView.live)).read(0, 100);
        });
        await _time(
          'sync page $round: only the disk flushes of a write',
          () => _flushFiles(disk),
        );
      }
      disk.deleteSync(recursive: true);
      stdout.writeln('peak rss $_peakRss MiB');
    default:
      throw ArgumentError(command);
  }
}
