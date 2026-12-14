/// GH71-AC10: one scheduled backup of synthetic links in iCloud Drive.
///
/// Skipped unless ATODE_GH71_EVIDENCE names a folder for the output. It
/// opens no window. It writes in the iCloud Drive of this Mac, or in the
/// folder that ATODE_DESKTOP_ICLOUD_DRIVE names. The device name is
/// `desktop-macos-gh71-evidence`, so it never deletes a backup of the app.
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_desktop/src/backup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _out = Platform.environment['ATODE_GH71_EVIDENCE'];

/// 25 synthetic links on example hosts. Each fifth one has
/// customAttributes, and one has a field that the Link model does not know.
Map<String, Object?> syntheticLinks() => {
  for (var i = 1; i <= 25; i++)
    'https://example.com/gh71/$i': {
      'url': 'https://example.com/gh71/$i',
      'normalizedUrl': 'https://example.com/gh71/$i',
      'title': 'Synthetic backup link $i',
      'savedAt': '2026-12-14T08:${i.toString().padLeft(2, '0')}:00.000Z',
      'tags': ['gh71', if (i.isEven) 'even'],
      'favorite': i % 3 == 0,
      'readAt': i % 4 == 0 ? '2026-12-14T09:00:00.000Z' : null,
      'archivedAt': i % 7 == 0 ? '2026-12-14T10:00:00.000Z' : null,
      'source': i % 5 == 0 ? 'goodlinks' : 'manual',
      if (i % 5 == 0)
        'customAttributes': {
          'goodlinks': {
            'fields': {'author': 'Synthetic author $i', 'wordCount': i * 100},
            'highlights': [
              {'text': 'Synthetic highlight $i'},
            ],
          },
        },
      if (i == 25) 'aFieldOfLater': {'kept': true},
    },
};

void main() {
  test('GH71-AC10: a scheduled backup in iCloud Drive is complete', () async {
    final out = Directory(_out!)..createSync(recursive: true);
    final log = StringBuffer();
    void say(String line) {
      log.writeln(line);
      // ignore: avoid_print
      print(line);
    }

    final place = icloudBackupPlace(
      home: Platform.environment['HOME']!,
      environment: Platform.environment,
    );
    expect(place, isNotNull, reason: 'iCloud Drive is off on this Mac.');
    final records = syntheticLinks();
    final area = MemoryArea()
      ..values[StorageAreaLinkStore.storageKey] = records;
    final backup = DesktopBackup(
      area: area,
      findPlace: () => place,
      device: 'desktop-macos-gh71-evidence',
      sync: () async {},
    );
    await backup.load();
    await backup.setEnabled(true);
    say(
      'Atode GH71-AC10 evidence, ${DateTime.now().toUtc().toIso8601String()}',
    );
    say('place: ${place!.path}');
    say(
      'enabled: ${backup.status.enabled}, interval: ${backup.status.interval.name}, '
      'last good backup: ${backup.status.lastGoodAt}',
    );
    say('due: ${backup.due(DateTime.now())}');

    // The schedule: start() checks at once, and the backup is due.
    backup.start();
    await backup.idle;
    backup.stop();
    final name = backup.status.lastName;
    say('last result: ${backup.status.lastError ?? 'good'}, folder: $name');
    expect(backup.status.lastError, isNull);

    final folder = BackupFolder(place);
    final problems = await folder.check(name!);
    say(
      'check of the manifest: ${problems.isEmpty ? 'passed' : problems.join('; ')}',
    );
    expect(problems, isEmpty);

    final path = '${place.path}/$name';
    final links =
        jsonDecode(File('$path/links.json').readAsStringSync()) as List;
    final keys = records.keys.toList()..sort();
    final equal =
        links.length == keys.length &&
        [
          for (var i = 0; i < keys.length; i++)
            jsonEncode(links[i]) == jsonEncode(records[keys[i]]),
        ].every((same) => same);
    say(
      'links.json: ${links.length} records, each equal to the stored record: $equal',
    );
    expect(equal, isTrue);
    say('files:');
    for (final entry in Directory(
      path,
    ).listSync()..sort((a, b) => a.path.compareTo(b.path))) {
      say(
        '  ${entry.uri.pathSegments.last} ${(entry as File).lengthSync()} bytes',
      );
    }
    final manifest = File('$path/manifest.json').readAsStringSync();
    say('manifest.json:');
    say(manifest.trimRight());
    File('${out.path}/icloud-backup-output.txt').writeAsStringSync('$log');
    File('${out.path}/manifest.json').writeAsStringSync(manifest);
  }, skip: _out == null ? 'Set ATODE_GH71_EVIDENCE to run it.' : false);
}
