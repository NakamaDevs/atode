// Measures a CLI profile folder with many links (GH77-AC55).
//
//     dart run tool/profile_scale.dart fill <folder> [links]
//     dart run tool/profile_scale.dart fill-old <folder> [links]
//     dart run tool/profile_scale.dart measure <folder>
//
// `fill` writes synthetic links, each with about 1 KiB of
// `customAttributes`, into bucket files. `fill-old` writes them as the one
// file of the versions before, `atode.links.v1.json`. `measure` opens the
// folder as one `atode` command does, in a new process, and times the
// steps of a person: a save, a change by URL, a find, a list, the list again, and a
// search. On a folder from `fill-old`, its first step also moves the links.
//
// The folder must be new or from this tool. The default is 150,000 links.
import 'dart:io';

import 'package:atode_cli/src/store/file_storage_area.dart';
import 'package:atode_cli/src/store/profile.dart';
import 'package:atode_cli/src/store/profile_area.dart';
import 'package:atode_cli/src/sync/link_sync.dart';
import 'package:atode_cli/src/sync/storage_area.dart';
import 'package:atode_cli/src/sync/sync_state.dart';
import 'package:atode_core/atode_core.dart';

Link _link(int index) =>
    Link.capture(
      url: 'https://load.example/a/$index',
      title: 'Load link $index with a title of a usual length',
      savedAt: DateTime.utc(2015).add(Duration(minutes: 40 * index)),
      source: LinkSource.goodLinks,
    ).copyWith(
      customAttributes: {
        'goodlinks': {
          'source': 'goodlinks',
          'summary': 'A summary of load link $index. ${'word ' * 150}',
          'fields': {
            'author': 'Author $index',
            'wordCount': 1200 + index % 900,
          },
        },
      },
    );

Future<Duration> _time(String label, Future<Object?> Function() step) async {
  final watch = Stopwatch()..start();
  final result = await step();
  watch.stop();
  final note = result is List ? ', ${result.length} links' : '';
  stdout.writeln('$label: ${watch.elapsedMilliseconds} ms$note');
  return watch.elapsed;
}

String _megabytes(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} MiB';

int _folderBytes(Directory folder) => folder.listSync().whereType<File>().fold(
  0,
  (sum, file) => sum + file.lengthSync(),
);

Future<void> main(List<String> arguments) async {
  if (arguments.length < 2 ||
      !{'fill', 'fill-old', 'measure'}.contains(arguments[0])) {
    stderr.writeln(
      'Usage: profile_scale.dart fill|fill-old|measure <folder> [links]',
    );
    exitCode = 64;
    return;
  }
  final folder = Directory(arguments[1]);
  final count = arguments.length > 2 ? int.parse(arguments[2]) : 150000;
  switch (arguments[0]) {
    case 'fill':
      final store = KeyedLinkStore(openProfileArea(folder));
      await _time('fill of $count links', () async {
        for (var start = 0; start < count; start += 500) {
          await store.writeAll(
            put: [
              for (var i = start; i < start + 500 && i < count; i++) _link(i),
            ],
          );
        }
        return null;
      });
    case 'fill-old':
      await FileStorageArea(folder).set(oldLinksKey, {
        for (var i = 0; i < count; i++)
          _link(i).normalizedUrl: _link(i).toJson(),
      });
    case 'measure':
      final area = openProfileArea(folder);
      final sync = LinkSync(
        store: KeyedLinkStore(area),
        state: SyncStateStore(area),
        lock: ProfileLock(folder),
      );
      final moved = File('${folder.path}/$oldLinksKey.json').existsSync();
      if (moved) {
        await _time('first use, with the move of the old file', () async {
          await sync.store.ready();
          return null;
        });
      }
      final fresh = Link.capture(
        url:
            'https://load.example/new/${DateTime.now().microsecondsSinceEpoch}',
        title: 'A new link',
        savedAt: DateTime.now().toUtc(),
        source: LinkSource.manual,
      );
      await _time('one save', () => sync.saveLocal(fresh));
      final target = _link(77777 % count).normalizedUrl;
      await _time(
        'one change by URL (mark read)',
        () => sync.changeLocal(
          target,
          (link) =>
              link.isRead ? link.markUnread() : link.markRead(DateTime.now()),
          DateTime.now(),
        ),
      );
      await _time('one find by URL', () => sync.store.find(target));
      stdout.writeln(
        'memory after the save, the change, and the find: '
        '${_megabytes(ProcessInfo.currentRss)}',
      );
      await _time('the first list of every link', () => sync.store.list());
      await _time('the list again, nothing changed', () => sync.store.list());
      final second = Link.capture(
        url:
            'https://load.example/new/${DateTime.now().microsecondsSinceEpoch}',
        title: 'A second new link',
        savedAt: DateTime.now().toUtc(),
        source: LinkSource.manual,
      );
      await _time('one more save', () => sync.saveLocal(second));
      await _time('the list after that save', () => sync.store.list());
      await _time('a search of title and URL in that list', () async {
        final all = await sync.store.list(includeArchived: true);
        return [
          for (final link in all)
            if ('${link.title}\n${link.url}'.toLowerCase().contains('77777'))
              link,
        ];
      });
      stdout.writeln(
        'memory with the list in memory: ${_megabytes(ProcessInfo.currentRss)}',
      );
      stdout.writeln(
        'memory, the most in this process: ${_megabytes(ProcessInfo.maxRss)}',
      );
  }
  stdout.writeln('folder: ${_megabytes(_folderBytes(folder))}');
}
