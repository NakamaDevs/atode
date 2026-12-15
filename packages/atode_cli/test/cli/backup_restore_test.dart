@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'harness.dart';

final saved = DateTime.utc(2026, 12, 1, 8);

Link link(String path, {Map<String, Object?> attributes = const {}}) => Link(
  url: 'https://example.com/$path',
  normalizedUrl: 'https://example.com/$path',
  title: 'Synthetic $path',
  savedAt: saved,
  source: LinkSource.manual,
  tags: const ['gh72'],
  customAttributes: attributes,
);

Map<String, Object?> pocket(int id) => {
  'pocket': {
    'importedAt': '2026-12-02T00:00:00.000Z',
    'fields': {'id': id},
  },
};

void main() {
  late Harness h;
  late Directory folder;

  setUp(() {
    h = Harness();
    folder = Directory.systemTemp.createTempSync('atode-gh72-');
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  /// Writes a backup of [links] into [folder] and returns its path.
  Future<String> backupOf(List<Link> links) async {
    final result = await BackupFolder(folder).write(
      buildBackup(
        records: {for (final l in links) l.normalizedUrl: l.toJson()},
        createdAt: DateTime.utc(2026, 12, 14, 21),
        device: 'desktop-macos',
        appVersion: '0.4.0',
      ),
    );
    return (result as BackupWritten).path;
  }

  group('GH72-AC9: atode backup', () {
    test('writes a checked backup of the local copy', () async {
      await h.signIn();
      h.server
        ..put(LinkState.created(link('a', attributes: pocket(1))))
        ..put(LinkState.created(link('b')));
      final target = '${folder.path}/Atode Backups';
      expect(await h.run(['backup', target]), 0, reason: '${h.err}');
      final backups = BackupFolder(Directory(target)).backups('cli-default');
      expect(backups, hasLength(1));
      expect(
        await BackupFolder(Directory(target)).check(backups.single),
        isEmpty,
      );
      final links = jsonDecode(
        File('$target/${backups.single}/links.json').readAsStringSync(),
      ) as List;
      expect(
        [for (final l in links) (l as Map)['url']],
        ['https://example.com/a', 'https://example.com/b'],
      );
      expect('${h.out}', contains('2 links'));
    });

    test('--json gives the name, the path, and the count', () async {
      await h.signIn();
      h.server.put(LinkState.created(link('a')));
      expect(await h.run(['backup', folder.path, '--json']), 0);
      final backup = h.json['backup']! as Map;
      expect(backup['linkCount'], 1);
      expect(backup['name'], startsWith('atode-backup-'));
    });
  });

  group('GH72-AC10: atode restore', () {
    late String backup;
    late int pushesBefore;

    setUp(() async {
      await h.signIn();
      h.server
        ..put(LinkState.created(link('a')))
        ..put(LinkState.created(link('b')));
      backup = await backupOf([
        link('a', attributes: pocket(1)),
        link('b'),
        link('c'),
      ]);
      pushesBefore = h.server.pushes.length;
    });

    test('--dry-run prints the plan and writes nothing', () async {
      expect(
        await h.run(['restore', backup, '--dry-run']),
        0,
        reason: '${h.err}',
      );
      final out = '${h.out}';
      expect(out, contains('Add: 1'));
      expect(out, contains('Merge: 1'));
      expect(out, contains('Same: 1'));
      expect(h.server.pushes, hasLength(pushesBefore));
      expect(h.server.states.containsKey('https://example.com/c'), isFalse);
    });

    test('it asks first, and "no" writes nothing', () async {
      h.answers.add('no');
      expect(await h.run(['restore', backup]), ExitCodes.usage);
      expect(h.questions.last, contains('yes'));
      expect(h.server.pushes, hasLength(pushesBefore));
    });

    test('"yes" writes the plan and syncs', () async {
      h.answers.add('yes');
      expect(await h.run(['restore', backup]), 0, reason: '${h.err}');
      expect(h.server.states['https://example.com/c']!.isDeleted, isFalse);
      expect(
        h.server.states['https://example.com/a']!.link.customAttributes,
        pocket(1),
      );
      expect('${h.out}', contains('Restored: 2 links written.'));
      expect(await h.run(['list', '--json']), 0);
      expect('${h.out}', contains('https://example.com/c'));
    });

    test('--json --yes gives the plan and the result', () async {
      expect(await h.run(['restore', backup, '--json', '--yes']), 0);
      expect(h.json['plan'], {
        'add': 1,
        'merge': 1,
        'same': 1,
        'deleted': 0,
        'notValid': 0,
        'tooLarge': 0,
      });
      expect(h.json['written'], 2);
    });

    test('--json with no --yes and no --dry-run is refused', () async {
      expect(await h.run(['restore', backup, '--json']), ExitCodes.usage);
      expect(h.server.pushes, hasLength(pushesBefore));
    });

    test('GH72-AC1: a damaged backup is refused', () async {
      File('$backup/links.json').writeAsStringSync('[]');
      expect(await h.run(['restore', backup, '--yes']), ExitCodes.usage);
      expect('${h.err}', contains('damaged'));
      expect(h.server.pushes, hasLength(pushesBefore));
    });

    test('a folder with no backup is refused', () async {
      expect(
        await h.run(['restore', folder.path, '--yes']),
        ExitCodes.notFound,
      );
    });
  });

  test('restore needs a sign-in', () async {
    final backup = await backupOf([link('a')]);
    expect(await h.run(['restore', backup, '--yes']), ExitCodes.signIn);
  });
}
