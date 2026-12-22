@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:test/test.dart';

import 'format_test.dart' show content, createdAt, records;

void main() {
  group('the folder', () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('atode-backup-test-');
      addTearDown(() => root.deleteSync(recursive: true));
    });

    List<String> names() => [
      for (final entry in root.listSync())
        entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    ]..sort();

    test(
      'GH71-AC4: a backup gets its final name only when it is complete',
      () async {
        final seen = <String>[];
        final folder = BackupFolder(
          root,
          writeFile: (file, bytes) async {
            seen.add(
              file.parent.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
            );
            await file.writeAsBytes(bytes, flush: true);
          },
        );
        final result = await folder.write(content());
        expect(result, isA<BackupWritten>());
        expect(seen, everyElement(startsWith('.')));
        expect(names(), ['atode-backup-20261214T210005Z-desktop-macos']);
        final written = result as BackupWritten;
        expect(written.linkCount, 3);
        expect(
          written.path,
          '${root.path}/atode-backup-20261214T210005Z-desktop-macos',
        );
        expect(await folder.check(written.name), isEmpty);
        final manifest = File('${written.path}/manifest.json')
            .readAsStringSync();
        expect(manifest, contains('"sha256": "${written.linksSha256}"'));
        expect(written.linksSha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      },
    );

    test(
      'GH94-AC2: a backup from pages has the bytes of one from memory',
      () async {
        final texts = [
          for (final (i, text) in ['# One\n', 'Zwei "ü"\n'].indexed)
            BackupArticle.text(
              normalizedUrl: 'https://example.com/$i',
              source: 'goodlinks',
              text: text,
            ),
        ];
        for (final all in [
          records(0),
          records(1),
          {
            ...records(7),
            'https://example.com/odd': {
              'title': 'line\nend \\n "quote" \u2028 日本語',
              'empty': <String, Object?>{},
              'list': <Object?>[],
            },
            'https://example.com/text': 'not a map',
            'https://example.com/null': null,
          },
        ]) {
          final keys = all.keys.toList()..sort();
          final expected = buildBackup(
            records: all,
            createdAt: createdAt,
            device: 'desktop-macos',
            appVersion: '0.4.0',
            articles: texts,
          );
          for (final size in [1, 3, 100]) {
            final result = await BackupFolder(root).writePages(
              Stream.fromIterable([
                for (var i = 0; i < keys.length; i += size)
                  [for (final key in keys.skip(i).take(size)) all[key]],
                <Object?>[],
              ]),
              createdAt: createdAt,
              device: 'desktop-macos',
              appVersion: '0.4.0',
              articles: texts,
            );
            final written = result as BackupWritten;
            expect(written.linkCount, all.length);
            for (final file in expected.files) {
              expect(
                File('${written.path}/${file.name}').readAsBytesSync(),
                file.bytes,
                reason: '${file.name}, ${all.length} records, pages of $size',
              );
            }
            expect(
              written.linksSha256,
              digestOf(expected.files.first.bytes).sha256,
            );
            Directory(written.path).deleteSync(recursive: true);
          }
        }
      },
    );

    test('GH94-AC4: a read that fails leaves the older backup only', () async {
      final folder = BackupFolder(root, keep: 1);
      await folder.write(content());
      final before = names();
      final result = await folder.writePages(
        () async* {
          yield records(2).values.toList();
          throw const FileSystemException('The disk is gone');
        }(),
        createdAt: createdAt.add(const Duration(days: 1)),
        device: 'desktop-macos',
        appVersion: '0.4.0',
      );
      expect((result as BackupFailed).reason, contains('The disk is gone'));
      expect(names(), before);
    });

    test('GH71-AC4: a file that reads back wrong stops the rename', () async {
      final folder = BackupFolder(
        root,
        writeFile: (file, bytes) =>
            file.writeAsBytes(bytes.take(bytes.length - 1).toList()),
      );
      final result = await folder.write(content());
      expect(result, isA<BackupFailed>());
      expect((result as BackupFailed).reason, contains('links.json'));
      expect(names(), isEmpty);
    });

    test('GH71-AC5: a failed backup keeps the older backups', () async {
      final good = BackupFolder(root);
      for (final day in [12, 13]) {
        expect(
          await good.write(content(at: DateTime.utc(2026, 12, day))),
          isA<BackupWritten>(),
        );
      }
      final before = {
        for (final name in names())
          name: File('${root.path}/$name/links.json').readAsBytesSync(),
      };
      final failing = BackupFolder(
        root,
        writeFile: (file, bytes) async {
          if (file.path.endsWith('links.json')) {
            throw const FileSystemException('No space left on device');
          }
          await file.writeAsBytes(bytes);
        },
      );
      final result = await failing.write(content());
      expect(result, isA<BackupFailed>());
      expect(
        (result as BackupFailed).reason,
        contains('No space left on device'),
      );
      expect(names(), before.keys.toList());
      for (final MapEntry(:key, :value) in before.entries) {
        expect(File('${root.path}/$key/links.json').readAsBytesSync(), value);
      }
    });

    test('GH71-AC5: no folder is a failure with a reason', () async {
      final result = await BackupFolder(Directory('${root.path}/missing'))
          .write(content());
      expect(result, isA<BackupFailed>());
      expect((result as BackupFailed).reason, contains('missing'));
    });

    test('GH71-AC6: keep the newest 7 backups of this device', () async {
      final folder = BackupFolder(root);
      for (var day = 1; day <= 8; day++) {
        await folder.write(content(at: DateTime.utc(2026, 12, day)));
      }
      await folder.write(
        content(at: DateTime.utc(2026, 11, 1), device: 'iphone'),
      );
      expect(names().where((n) => n.endsWith('desktop-macos')), hasLength(7));
      final result = await folder.write(content(at: DateTime.utc(2026, 12, 9)));
      expect(result, isA<BackupWritten>());
      expect(
        names(),
        [
          for (var day = 3; day <= 9; day++)
            'atode-backup-202612${day.toString().padLeft(2, '0')}T000000Z-desktop-macos',
          'atode-backup-20261101T000000Z-iphone',
        ]..sort(),
      );
    });

    test('GH71-AC6: a failed backup deletes no older backup', () async {
      final folder = BackupFolder(root, keep: 2);
      for (var day = 1; day <= 2; day++) {
        await folder.write(content(at: DateTime.utc(2026, 12, day)));
      }
      final failing = BackupFolder(
        root,
        keep: 2,
        writeFile: (file, bytes) =>
            throw const FileSystemException('disk error'),
      );
      expect(
        await failing.write(content(at: DateTime.utc(2026, 12, 3))),
        isA<BackupFailed>(),
      );
      expect(names(), hasLength(2));
    });

    test('GH71-AC4: a temporary folder that a stopped run left goes', () async {
      Directory(
        '${root.path}/.atode-backup-20261201T000000Z-desktop-macos.partial',
      ).createSync();
      Directory('${root.path}/.atode-backup-20261201T000000Z-iphone.partial')
          .createSync();
      expect(await BackupFolder(root).write(content()), isA<BackupWritten>());
      expect(names(), [
        '.atode-backup-20261201T000000Z-iphone.partial',
        'atode-backup-20261214T210005Z-desktop-macos',
      ]);
    });

    test('GH71-AC4: a backup with the same name is a failure', () async {
      final folder = BackupFolder(root);
      expect(await folder.write(content()), isA<BackupWritten>());
      final again = await folder.write(content());
      expect(again, isA<BackupFailed>());
      expect((again as BackupFailed).reason, contains('exists'));
    });

    test('GH72-AC11: all lists the backups of every device, newest first, '
        'from their manifests', () async {
      final folder = BackupFolder(root);
      await folder.write(content(count: 2, at: DateTime.utc(2026, 12, 10)));
      await folder.write(
        content(count: 5, at: DateTime.utc(2026, 12, 12), device: 'cli-work'),
      );
      await folder.write(content(at: DateTime.utc(2026, 12, 11)));
      Directory('${root.path}/.atode-backup-20261213T000000Z-x.partial')
          .createSync();
      Directory('${root.path}/atode-backup-20261214T000000Z-damaged')
          .createSync();
      Directory('${root.path}/Other folder').createSync();
      final all = folder.all();
      expect(
        [for (final b in all) b.name],
        [
          'atode-backup-20261212T000000Z-cli-work',
          'atode-backup-20261211T000000Z-desktop-macos',
          'atode-backup-20261210T000000Z-desktop-macos',
        ],
      );
      expect(all.first.device, 'cli-work');
      expect(all.first.linkCount, 5);
      expect(all.first.createdAt, DateTime.utc(2026, 12, 12));
      expect(all.first.path, '${root.path}/${all.first.name}');
      expect(BackupFolder(Directory('${root.path}/none')).all(), isEmpty);
    });
  });
}
