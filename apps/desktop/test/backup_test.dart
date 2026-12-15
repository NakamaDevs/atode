import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart' show BackupReportData;
import 'package:atode_desktop/src/backup.dart';
import 'package:atode_desktop/src/version.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_timers.dart';
import 'support.dart';

/// Synthetic records as the store keeps them, one with fields that the
/// Link model of today does not know.
final storedLinks = <String, Object?>{
  'https://example.com/a': {
    'url': 'https://example.com/a',
    'normalizedUrl': 'https://example.com/a',
    'title': 'A synthetic link',
    'savedAt': '2026-12-01T08:00:00.000Z',
    'tags': ['one'],
    'favorite': false,
    'source': 'manual',
  },
  'https://example.org/b': {
    'url': 'https://example.org/b',
    'normalizedUrl': 'https://example.org/b',
    'title': 'Another synthetic link',
    'savedAt': '2026-12-02T08:00:00.000Z',
    'tags': <String>[],
    'favorite': true,
    'readAt': '2026-12-03T08:00:00.000Z',
    'source': 'goodlinks',
    'customAttributes': {
      'goodlinks': {
        'fields': {'author': 'A. Writer'},
      },
    },
  },
};

void main() {
  late Directory home;
  late Directory icloud;
  late MemoryArea area;
  late FakeTimers timers;
  late DateTime now;
  late int syncs;

  setUp(() {
    home = Directory.systemTemp.createTempSync('atode-backup-home-');
    addTearDown(() => home.deleteSync(recursive: true));
    icloud = Directory(
      '${home.path}/Library/Mobile Documents/com~apple~CloudDocs',
    )..createSync(recursive: true);
    area = MemoryArea()..values[oldLinksKey] = storedLinks;
    timers = FakeTimers();
    now = DateTime.utc(2026, 12, 14, 21);
    syncs = 0;
  });

  DesktopBackup backup({
    Directory? place,
    Future<void> Function()? sync,
    Future<void> Function(BackupReportData report)? report,
    Future<List<BackupArticle>> Function()? articles,
  }) => DesktopBackup(
    area: area,
    place: place ?? Directory('${icloud.path}/Atode Backups'),
    device: 'desktop-macos',
    sync: sync ?? () async => syncs++,
    report: report,
    articles: articles,
    home: home.path,
    clock: () => now,
    startTimer: timers.start,
  );

  List<String> written() {
    final folder = Directory('${icloud.path}/Atode Backups');
    if (!folder.existsSync()) return [];
    return [
      for (final entry in folder.listSync())
        entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    ]..sort();
  }

  group('GH-41 step 3: articles in the desktop backup', () {
    test('GH41-AC43: the backup carries the articles', () async {
      final result = await backup(
        articles: () async => [
          BackupArticle.text(
            normalizedUrl: 'https://example.com/1',
            source: 'goodlinks',
            text: '# Synthetic article\n',
          ),
        ],
      ).now();
      final path = (result as BackupWritten).path;
      expect(
        File('$path/articles/${articleName('https://example.com/1')}.md')
            .readAsStringSync(),
        '# Synthetic article\n',
      );
      expect(await checkBackupFolder(Directory(path)), isEmpty);
    });

    test('a failed article update still writes the links', () async {
      final result = await backup(
        articles: () async => throw StateError('synthetic failure'),
      ).now();
      expect(result, isA<BackupWritten>());
      final manifest = jsonDecode(
        File('${(result as BackupWritten).path}/manifest.json')
            .readAsStringSync(),
      ) as Map;
      expect(manifest['articleCount'], 0);
    });
  });

  group('GH71-AC7: the place', () {
    test('is Atode Backups in iCloud Drive', () {
      expect(
        icloudBackupPlace(home: home.path, environment: const {})?.path,
        '${icloud.path}/Atode Backups',
      );
    });

    test('is null when iCloud Drive is off', () {
      icloud.deleteSync(recursive: true);
      expect(icloudBackupPlace(home: home.path, environment: const {}), isNull);
    });

    test('can come from ATODE_DESKTOP_ICLOUD_DRIVE, for a test profile', () {
      final other = Directory('${home.path}/other')..createSync();
      expect(
        icloudBackupPlace(
          home: home.path,
          environment: {'ATODE_DESKTOP_ICLOUD_DRIVE': other.path},
        )?.path,
        '${other.path}/Atode Backups',
      );
    });

    test('with no iCloud Drive, a backup fails and says why', () async {
      final control = DesktopBackup(
        area: area,
        place: null,
        device: 'desktop-macos',
        sync: () async => syncs++,
        clock: () => now,
        startTimer: timers.start,
      );
      await control.load();
      final result = await control.now();
      expect(result, isA<BackupFailed>());
      expect(control.status.lastError, 'iCloud Drive is off on this Mac.');
      expect(written(), isEmpty);
    });
  });

  group('GH-71 step 1b: a folder that the person chooses', () {
    late Directory chosen;

    setUp(() {
      chosen = Directory('${home.path}/Google Drive/My Drive')
        ..createSync(recursive: true);
    });

    test('GH71-AC16: the backup goes in Atode Backups in the chosen folder, '
        'not in iCloud Drive, and the choice stays', () async {
      final control = backup();
      await control.load();
      await control.setFolder(chosen.path);
      expect(control.place?.path, '${chosen.path}/Atode Backups');
      final result = await control.now();
      expect(result, isA<BackupWritten>(), reason: control.status.lastError);
      expect(
        (result as BackupWritten).path,
        startsWith('${chosen.path}/Atode Backups/atode-backup-'),
      );
      expect(written(), isEmpty);

      final again = backup();
      await again.load();
      expect(again.status.folder, chosen.path);
      expect(again.place?.path, '${chosen.path}/Atode Backups');
    });

    test('GH71-AC16 evidence: the schedule writes the due backup in the '
        'chosen folder, and the check of GH71-AC3 passes', () async {
      final control = backup();
      await control.load();
      await control.setEnabled(true);
      await control.setFolder(chosen.path);
      control.start();
      await control.idle;
      control.stop();
      final name = control.status.lastName;
      expect(name, isNotNull, reason: control.status.lastError);
      final folder = Directory('${chosen.path}/Atode Backups/$name');
      expect(await checkBackupFolder(folder), isEmpty);
      final links = jsonDecode(
        File('${folder.path}/links.json').readAsStringSync(),
      ) as List;
      expect(links, hasLength(storedLinks.length));
      expect(written(), isEmpty);
      // ignore: avoid_print
      print(
        'GH71-AC16 evidence: ${folder.path.replaceFirst(home.path, '~')} '
        'with ${links.length} links, check passed',
      );
    });

    test('GH71-AC17: a chosen folder with the name Atode Backups is the '
        'place', () async {
      final named = Directory('${chosen.path}/Atode Backups')..createSync();
      final control = backup();
      await control.load();
      await control.setFolder(named.path);
      expect(control.place?.path, named.path);
      final result = await control.now() as BackupWritten;
      expect(Directory(result.path).parent.path, named.path);
    });

    test('GH71-AC18: a chosen folder that is not there stops the backup and '
        'keeps the older ones', () async {
      final control = backup();
      await control.load();
      await control.setFolder(chosen.path);
      final first = await control.now() as BackupWritten;
      final gone = '${home.path}/Volumes/Backup disk';
      await control.setFolder(gone);
      now = now.add(const Duration(days: 1));
      final result = await control.now();
      expect(result, isA<BackupFailed>());
      expect(
        control.status.lastError,
        'The backup folder ~/Volumes/Backup disk is not there.',
      );
      expect(Directory(gone).existsSync(), isFalse);
      expect(written(), isEmpty);
      expect(Directory(first.path).existsSync(), isTrue);
    });

    test('GH71-AC19: "Use iCloud Drive" sets the place back, and the backups '
        'in the chosen folder stay', () async {
      final control = backup();
      await control.load();
      await control.setFolder(chosen.path);
      final first = await control.now() as BackupWritten;
      await control.setFolder(null);
      expect(control.status.folder, isNull);
      expect(control.place?.path, '${icloud.path}/Atode Backups');
      now = now.add(const Duration(days: 1));
      expect(await control.now(), isA<BackupWritten>());
      expect(written(), hasLength(1));
      expect(Directory(first.path).existsSync(), isTrue);
    });

    test(
      'GH71-AC22: a backup in the chosen folder has the article texts',
      () async {
        final control = backup(
          articles: () async => [
            BackupArticle.text(
              normalizedUrl: 'https://example.com/a',
              source: 'goodlinks',
              text: '# Synthetic article\n',
            ),
          ],
        );
        await control.load();
        await control.setFolder(chosen.path);
        final path = (await control.now() as BackupWritten).path;
        expect(
          File('$path/articles/${articleName('https://example.com/a')}.md')
              .readAsStringSync(),
          '# Synthetic article\n',
        );
        final manifest =
            jsonDecode(File('$path/manifest.json').readAsStringSync()) as Map;
        expect(manifest['articleCount'], 1);
        expect(await checkBackupFolder(Directory(path)), isEmpty);
      },
    );
  });

  group('a backup', () {
    test('GH71-AC1: carries each stored record exactly', () async {
      final control = backup();
      await control.load();
      final result = await control.now();
      expect(result, isA<BackupWritten>(), reason: control.status.lastError);
      final path = (result as BackupWritten).path;
      final links = jsonDecode(File('$path/links.json').readAsStringSync());
      expect(links, [
        storedLinks['https://example.com/a'],
        storedLinks['https://example.org/b'],
      ]);
      final manifest =
          jsonDecode(File('$path/manifest.json').readAsStringSync()) as Map;
      expect(manifest['appVersion'], desktopVersion);
      expect(manifest['device'], 'desktop-macos');
      expect(syncs, 1);
    });

    test('GH77-AC54: carries each record of the keyed store exactly, and '
        'the records of the old value after they move', () async {
      // One link has its own key, and one is still in the old value.
      area.values
        ..[oldLinksKey] = {
          'https://example.org/b': storedLinks['https://example.org/b'],
        }
        ..['${KeyedLinkStore.keyPrefix}https://example.com/a'] =
            storedLinks['https://example.com/a'];
      final control = backup();
      await control.load();
      final result = await control.now();
      expect(result, isA<BackupWritten>(), reason: control.status.lastError);
      final path = (result as BackupWritten).path;
      final links = jsonDecode(File('$path/links.json').readAsStringSync());
      expect(links, [
        storedLinks['https://example.com/a'],
        storedLinks['https://example.org/b'],
      ]);
      expect(area.values, isNot(contains(oldLinksKey)));
    });

    test('a failed sync does not stop the backup', () async {
      final control = backup(
        sync: () async => throw const SocketException('offline'),
      );
      await control.load();
      expect(await control.now(), isA<BackupWritten>());
    });

    test(
      'the status stays in the profile, and a failure keeps the last good time',
      () async {
        final control = backup();
        await control.load();
        await control.setEnabled(true);
        await control.setInterval(BackupInterval.week);
        await control.now();
        final good = control.status.lastGoodAt;
        expect(good, now);
        expect(control.status.lastError, isNull);

        now = now.add(const Duration(hours: 1));
        area.values[oldLinksKey] = 'not a map';
        expect(await control.now(), isA<BackupFailed>());
        expect(control.status.lastGoodAt, good);
        expect(control.status.lastAt, now);
        expect(control.status.lastError, contains('not a JSON object'));

        final again = backup();
        await again.load();
        expect(again.status.enabled, isTrue);
        expect(again.status.interval, BackupInterval.week);
        expect(again.status.lastGoodAt, good);
        expect(again.status.lastError, contains('not a JSON object'));
        expect(written(), hasLength(1));
      },
    );

    test('an empty store is a backup of 0 links', () async {
      area.values.remove(oldLinksKey);
      final control = backup();
      await control.load();
      final result = await control.now();
      expect((result as BackupWritten).linkCount, 0);
    });
  });

  group('GH71-AC15: the app reports each backup', () {
    test('a good backup reports the result and no link data', () async {
      final reports = <BackupReportData>[];
      final result = await backup(report: (r) async => reports.add(r)).now();
      final name = (result as BackupWritten).name;
      final report = reports.single;
      expect(report.ok, isTrue);
      expect(report.device, 'desktop-macos');
      expect(report.at, now);
      expect(report.linkCount, 2);
      expect(report.name, name);
      expect(report.error, isNull);
      expect(report.appVersion, desktopVersion);
      expect(report.formatVersion, backupFormatVersion);
      final manifest = jsonDecode(
        File('${icloud.path}/Atode Backups/$name/manifest.json')
            .readAsStringSync(),
      ) as Map<String, Object?>;
      final links = (manifest['files']! as List)
          .cast<Map<String, Object?>>()
          .singleWhere((file) => file['name'] == 'links.json');
      expect(report.linksSha256, links['sha256']);
      final sent = jsonEncode(report.toJson());
      expect(sent, isNot(contains('example.com')));
      expect(sent, isNot(contains('synthetic link')));
    });

    test(
      'a failed backup reports the reason with the home folder as ~',
      () async {
        final reports = <BackupReportData>[];
        final file = File('${icloud.path}/Atode Backups')
          ..writeAsStringSync('');
        final result = await backup(
          place: Directory(file.path),
          report: (r) async => reports.add(r),
        ).now();
        expect(result, isA<BackupFailed>());
        final report = reports.single;
        expect(report.ok, isFalse);
        expect(report.linkCount, 0);
        expect(report.name, isNull);
        expect(report.linksSha256, isNull);
        expect(report.error, isNotEmpty);
        expect(report.error, isNot(contains(home.path)));
        expect(report.error, contains('~/Library/Mobile Documents'));
      },
    );

    test('the report has the device name of the folder', () async {
      final reports = <BackupReportData>[];
      final result = await DesktopBackup(
        area: area,
        place: Directory('${icloud.path}/Atode Backups'),
        device: 'desktop-macos-Work_2',
        sync: () async {},
        report: (r) async => reports.add(r),
        clock: () => now,
        startTimer: timers.start,
      ).now();
      expect((result as BackupWritten).name, endsWith('-desktop-macos-work-2'));
      expect(reports.single.device, 'desktop-macos-work-2');
    });

    test('the backup ends before the report ends', () async {
      final sending = Completer<void>();
      final b = backup(report: (r) => sending.future);
      final result = b.now();
      await pumpEventQueue();
      await Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        return b.running;
      }).timeout(const Duration(seconds: 5));
      expect(
        b.running,
        isFalse,
        reason: 'the screen no longer says Backing up',
      );
      sending.complete();
      expect(await result, isA<BackupWritten>());
    });

    test('a report that fails does not change the backup', () async {
      final b = backup(report: (r) async => throw const SocketException('x'));
      final result = await b.now();
      expect(result, isA<BackupWritten>());
      expect(b.status.lastError, isNull);
      expect(b.status.lastGoodAt, now);
    });

    test('the controller reports only when signed in', () async {
      // Both apps have the same fixed clock, so each has its own folder.
      final out = TestApp(
        backup: true,
        backupPlace: Directory('${icloud.path}/Signed out'),
      );
      await out.controller.load();
      await out.controller.backupNow();
      expect(out.server.backupReports, isEmpty);

      final signedIn = TestApp(
        backup: true,
        backupPlace: Directory('${icloud.path}/Signed in'),
      );
      await signedIn.signInBefore();
      await signedIn.controller.load();
      await signedIn.controller.backupNow();
      expect(signedIn.server.backupReports.single.ok, isTrue);
    });
  });

  group('GH71-AC8: the schedule', () {
    Future<DesktopBackup> started({
      required Duration age,
      bool enabled = true,
    }) async {
      final control = backup();
      await control.load();
      await control.setEnabled(enabled);
      control.status.lastGoodAt = now.subtract(age);
      control.start();
      await timers.elapse(Duration.zero);
      await control.idle;
      return control;
    }

    test('a backup 25 hours old is due at start', () async {
      final control = await started(age: const Duration(hours: 25));
      expect(written(), hasLength(1));
      expect(syncs, 1);
      control.stop();
    });

    test(
      'a backup 23 hours old is not due; the hourly check makes it later',
      () async {
        final control = await started(age: const Duration(hours: 23));
        expect(written(), isEmpty);
        now = now.add(const Duration(hours: 1));
        await timers.elapse(const Duration(hours: 1));
        await control.idle;
        expect(written(), hasLength(1));
        now = now.add(const Duration(hours: 1));
        await timers.elapse(const Duration(hours: 1));
        await control.idle;
        expect(written(), hasLength(1), reason: 'the next one is due in a day');
        control.stop();
        expect(timers.waiting, 0);
      },
    );

    test('off makes no backup', () async {
      final control = await started(
        age: const Duration(days: 30),
        enabled: false,
      );
      await timers.elapse(const Duration(hours: 3));
      await control.idle;
      expect(written(), isEmpty);
      control.stop();
    });

    test('no backup yet is due', () async {
      final control = backup();
      await control.load();
      await control.setEnabled(true);
      control.start();
      await timers.elapse(Duration.zero);
      await control.idle;
      expect(written(), hasLength(1));
      control.stop();
    });

    test(
      'a last good backup in the future, after a clock change, is due',
      () async {
        final control = await started(age: const Duration(hours: -5));
        expect(written(), hasLength(1));
        control.stop();
      },
    );

    test('iCloud Drive that comes on while the app runs is found', () async {
      icloud.deleteSync(recursive: true);
      final control = DesktopBackup(
        area: area,
        findPlace: () =>
            icloudBackupPlace(home: home.path, environment: const {}),
        device: 'desktop-macos',
        sync: () async => syncs++,
        clock: () => now,
        startTimer: timers.start,
      );
      await control.load();
      expect(control.place, isNull);
      expect(await control.now(), isA<BackupFailed>());
      icloud.createSync(recursive: true);
      expect(control.place?.path, '${icloud.path}/Atode Backups');
      expect(await control.now(), isA<BackupWritten>());
    });

    test('a week interval waits a week', () async {
      final control = backup();
      await control.load();
      await control.setEnabled(true);
      await control.setInterval(BackupInterval.week);
      control.status.lastGoodAt = now.subtract(const Duration(days: 6));
      control.start();
      await timers.elapse(Duration.zero);
      await control.idle;
      expect(written(), isEmpty);
      control.stop();
    });

    test('a failed backup is tried again at the next hourly check', () async {
      final control = backup(
        place: Directory('${home.path}/no-such/Atode Backups'),
      );
      await control.load();
      await control.setEnabled(true);
      control.start();
      await timers.elapse(Duration.zero);
      await control.idle;
      expect(control.status.lastError, 'iCloud Drive is off on this Mac.');
      expect(syncs, 0, reason: 'no sync when there is no place');
      await timers.elapse(const Duration(hours: 1));
      await control.idle;
      expect(control.status.lastAt, isNotNull);
      Directory('${home.path}/no-such').createSync();
      now = now.add(const Duration(hours: 1));
      await timers.elapse(const Duration(hours: 1));
      await control.idle;
      expect(control.status.lastError, isNull);
      expect(syncs, 1);
      control.stop();
    });
  });

  test('desktopVersion is the version in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      RegExp(
        r'^version: (\S+)$',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1),
      desktopVersion,
    );
  });
}
