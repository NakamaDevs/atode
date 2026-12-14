import 'dart:convert';

import 'package:atode_backup/atode_backup.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

/// Synthetic stored records, keyed by the normalized URL, as a store
/// keeps them. The second one has fields that the Link model of today
/// does not know.
Map<String, Map<String, Object?>> records(int count) => {
  for (var i = 1; i <= count; i++)
    'https://example.com/$i': {
      'url': 'https://example.com/$i?ref=a',
      'normalizedUrl': 'https://example.com/$i',
      'title': 'Synthetic link $i',
      'savedAt': '2026-12-0${i % 9 + 1}T08:00:00.000Z',
      'tags': ['tag-$i', 'shared'],
      'favorite': i.isEven,
      'readAt': i == 1 ? '2026-12-10T09:00:00.000Z' : null,
      'archivedAt': i == 3 ? '2026-12-11T09:00:00.000Z' : null,
      'source': 'manual',
      if (i == 2) ...{
        'customAttributes': {
          'goodlinks': {
            'fields': {'author': 'A. Writer', 'wordCount': 1200},
            'highlights': [
              {'text': 'A synthetic highlight', 'time': 1765700000},
            ],
          },
        },
        'aFieldOfLater': [1, 'two', null],
      },
    },
};

final createdAt = DateTime.utc(2026, 12, 14, 21, 0, 5);

BackupContent content({
  int count = 3,
  DateTime? at,
  String device = 'desktop-macos',
}) => buildBackup(
  records: records(count),
  createdAt: at ?? createdAt,
  device: device,
  appVersion: '0.4.0',
);

Object? decode(BackupContent backup, String name) => jsonDecode(
  utf8.decode(backup.files.singleWhere((file) => file.name == name).bytes),
);

void main() {
  group('the format', () {
    test('GH71-AC1: links.json has each stored record, key by key', () {
      final stored = records(3);
      final links = decode(content(), 'links.json')! as List<Object?>;
      expect(links, hasLength(3));
      expect(links, [
        for (final key in stored.keys.toList()..sort()) stored[key],
      ]);
      final second = links[1]! as Map<String, Object?>;
      expect(
        second['customAttributes'],
        stored['https://example.com/2']!['customAttributes'],
      );
      expect(second['aFieldOfLater'], [1, 'two', null]);
      expect(second.keys, stored['https://example.com/2']!.keys);
    });

    test('GH71-AC1: links.json is sorted by the normalized URL', () {
      final backup = buildBackup(
        records: {
          'https://example.org/b': {'normalizedUrl': 'https://example.org/b'},
          'https://example.net/a': {'normalizedUrl': 'https://example.net/a'},
        },
        createdAt: createdAt,
        device: 'desktop-macos',
        appVersion: '0.4.0',
      );
      final links = decode(backup, 'links.json')! as List<Object?>;
      expect(
        [for (final link in links) (link! as Map)['normalizedUrl']],
        ['https://example.net/a', 'https://example.org/b'],
      );
    });

    test('GH71-AC2: the manifest describes the backup', () {
      final backup = content();
      expect(backup.name, 'atode-backup-20261214T210005Z-desktop-macos');
      final manifest = decode(backup, 'manifest.json')! as Map<String, Object?>;
      final links = backup.files.singleWhere((f) => f.name == 'links.json');
      expect(manifest, {
        'format': 'atode-backup',
        'formatVersion': 1,
        'createdAt': '2026-12-14T21:00:05.000Z',
        'device': 'desktop-macos',
        'appVersion': '0.4.0',
        'linkCount': 3,
        'files': [
          {
            'name': 'links.json',
            'bytes': links.bytes.length,
            'sha256': sha256.convert(links.bytes).toString(),
          },
        ],
      });
    });

    test('GH71-AC2: a device name becomes a safe part of the folder name', () {
      expect(
        content(device: 'Desktop on macOS').name,
        'atode-backup-20261214T210005Z-desktop-on-macos',
      );
      expect(() => content(device: '  '), throwsArgumentError);
    });

    test('GH71-AC3: the check passes on a complete backup', () {
      expect(checkBackup(content().asMap()), isEmpty);
    });

    test('GH71-AC3: the check names a changed or missing file', () {
      final files = content().asMap();
      final changed = Map.of(files)
        ..['links.json'] = [...files['links.json']!]
        ..['links.json']![5] ^= 1;
      expect(checkBackup(changed), [contains('links.json')]);
      final missing = Map.of(files)..remove('links.json');
      expect(checkBackup(missing), [contains('links.json')]);
      final noManifest = Map.of(files)..remove('manifest.json');
      expect(checkBackup(noManifest), [contains('manifest.json')]);
      final otherFormat = Map.of(files)
        ..['manifest.json'] = utf8.encode(
          '{"format":"zip","formatVersion":1,"files":[]}',
        );
      expect(checkBackup(otherFormat), [contains('manifest.json')]);
    });
  });
}
