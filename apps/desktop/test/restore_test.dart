import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final saved = DateTime.utc(2026, 12, 1, 8);

Link link(String path, {Map<String, Object?> attributes = const {}}) => Link(
  url: 'https://example.com/$path',
  normalizedUrl: 'https://example.com/$path',
  title: 'Synthetic $path',
  savedAt: saved,
  source: LinkSource.manual,
  customAttributes: attributes,
);

/// Writes a backup of [links] made at [at] by [device] into [folder].
Future<BackupWritten> writeBackup(
  Directory folder,
  List<Link> links, {
  required DateTime at,
  String device = 'desktop-macos',
}) async => await BackupFolder(folder).write(
  buildBackup(
    records: {for (final l in links) l.normalizedUrl: l.toJson()},
    createdAt: at,
    device: device,
    appVersion: '0.4.0',
  ),
) as BackupWritten;

void main() {
  late Directory place;

  setUp(() {
    place = Directory.systemTemp.createTempSync('atode-desktop-gh72-');
    addTearDown(() => place.deleteSync(recursive: true));
  });

  group('GH72-AC11: the restore view lists the backups and shows the plan', () {
    test('it lists the backups of the place, newest first', () async {
      final app = TestApp(backup: true, backupPlace: place);
      await app.signInBefore();
      await app.controller.load();
      await writeBackup(place, [link('a')], at: DateTime.utc(2026, 12, 10));
      await writeBackup(
        place,
        [link('a'), link('b')],
        at: DateTime.utc(2026, 12, 12),
        device: 'cli-work',
      );
      app.controller.openRestore();
      final view = app.controller.restore!;
      expect(
        [for (final b in view.backups) b.device],
        ['cli-work', 'desktop-macos'],
      );
      expect(view.backups.first.linkCount, 2);
      expect(view.plan, isNull);
    });

    test('a choice shows the plan, and writes nothing', () async {
      final app = TestApp(backup: true, backupPlace: place);
      await app.signInBefore();
      await app.controller.load();
      app.server.put(LinkState.created(link('a')));
      final backup = await writeBackup(place, [
        link(
          'a',
          attributes: {
            'pocket': {'importedAt': '2026-12-02T00:00:00.000Z', 'id': 1},
          },
        ),
        link('b'),
      ], at: DateTime.utc(2026, 12, 12));
      final calls = app.server.calls;
      app.controller.openRestore();
      await app.controller.chooseBackup(backup.path);
      final plan = app.controller.restore!.plan!;
      expect(plan.toJson(), {
        'add': 1,
        'merge': 1,
        'same': 0,
        'deleted': 0,
        'notValid': 0,
        'tooLarge': 0,
        'articles': {'add': 0, 'kept': 0, 'noLink': 0},
      });
      expect(app.controller.restore!.chosen, backup.path);
      expect(app.server.states.containsKey('https://example.com/b'), isFalse);
      expect(
        app.server.calls,
        greaterThan(calls),
        reason: 'it read the account',
      );
    });

    test(
      '"Open a backup folder…" plans the folder that the person picks',
      () async {
        final app = TestApp(backup: true, backupPlace: place);
        await app.signInBefore();
        await app.controller.load();
        final other = Directory.systemTemp.createTempSync('atode-other-');
        addTearDown(() => other.deleteSync(recursive: true));
        final backup = await writeBackup(other, [link('c')], at: saved);
        app.controller.openRestore();
        app.pickedFolder = backup.path;
        await app.controller.pickBackupFolder();
        expect(app.controller.restore!.plan!.count(RestoreGroup.add), 1);
        expect(app.controller.restore!.chosen, backup.path);
      },
    );

    test(
      'GH71-AC21: "Restore…" lists the backups of the chosen folder',
      () async {
        final app = TestApp(backup: true, backupPlace: place);
        await app.signInBefore();
        await app.controller.load();
        final chosen = Directory('${place.path}/chosen')..createSync();
        app.pickedFolder = chosen.path;
        await app.controller.chooseBackupPlace();
        final inChosen = Directory('${chosen.path}/Atode Backups')
          ..createSync();
        await writeBackup(inChosen, [link('a')], at: saved, device: 'chosen');
        await writeBackup(place, [link('b')], at: saved, device: 'icloud');
        app.controller.openRestore();
        expect(
          [for (final b in app.controller.restore!.backups) b.device],
          ['chosen'],
        );
      },
    );

    test('Cancel in the picker changes nothing', () async {
      final app = TestApp(backup: true, backupPlace: place);
      await app.signInBefore();
      await app.controller.load();
      app.controller.openRestore();
      await app.controller.pickBackupFolder();
      expect(app.pickFolderCalls, 1);
      expect(app.controller.restore!.chosen, isNull);
      expect(app.controller.restore!.error, isNull);
    });

    test('GH72-AC1: a damaged backup shows the reason', () async {
      final app = TestApp(backup: true, backupPlace: place);
      await app.signInBefore();
      await app.controller.load();
      final backup = await writeBackup(place, [link('a')], at: saved);
      File('${backup.path}/links.json').writeAsStringSync('[]');
      app.controller.openRestore();
      await app.controller.chooseBackup(backup.path);
      expect(app.controller.restore!.plan, isNull);
      expect(app.controller.restore!.error, contains('damaged'));
    });
  });

  group('GH72-AC12: the desktop app restores and syncs', () {
    test('"Restore" writes the plan, shows the result, and syncs', () async {
      final app = TestApp(backup: true, backupPlace: place);
      await app.signInBefore();
      await app.controller.load();
      final backup = await writeBackup(place, [
        link('a'),
        link('b'),
      ], at: saved);
      app.controller.openRestore();
      await app.controller.chooseBackup(backup.path);
      await app.controller.runRestore();
      expect(
        app.server.states.keys,
        containsAll(['https://example.com/a', 'https://example.com/b']),
      );
      expect(app.controller.restore!.result, 'Restored: 2 links written.');
      expect(app.controller.restore!.plan, isNull);
      final local = await app.service.list(includeArchived: true);
      expect(local, hasLength(2), reason: 'the sync got the links');
    });

    test(
      'signed out, the view says to sign in first and writes nothing',
      () async {
        final app = TestApp(backup: true, backupPlace: place);
        await app.controller.load();
        final backup = await writeBackup(place, [link('a')], at: saved);
        app.controller.openRestore();
        await app.controller.chooseBackup(backup.path);
        expect(app.controller.restore!.plan, isNull);
        expect(app.controller.restore!.error, contains('Sign in first'));
        expect(app.server.calls, 0);
      },
    );
  });
}
