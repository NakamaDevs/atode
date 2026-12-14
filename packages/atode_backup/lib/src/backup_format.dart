import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The value of `format` in `manifest.json`.
const backupFormat = 'atode-backup';

/// The version of the format. A reader refuses another version.
const backupFormatVersion = 1;

/// The names of the two files of each backup.
const linksFile = 'links.json';
const manifestFile = 'manifest.json';

/// One file of a backup.
final class BackupFile {
  const BackupFile(this.name, this.bytes);

  final String name;
  final List<int> bytes;
}

/// A backup before it is written: the folder name and the files.
final class BackupContent {
  const BackupContent(this.name, this.linkCount, this.files);

  final String name;
  final int linkCount;
  final List<BackupFile> files;

  Map<String, List<int>> asMap() => {
    for (final file in files) file.name: file.bytes,
  };
}

/// The device part of a folder name: lowercase letters, digits, and
/// single hyphens. Throws [ArgumentError] when nothing is left.
String deviceSlug(String device) {
  final slug = device
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp('^-+|-+\$'), '');
  if (slug.isEmpty) {
    throw ArgumentError.value(device, 'device', 'has no letter or digit');
  }
  return slug;
}

/// The folder name of a backup of [device] at [createdAt], for example
/// `atode-backup-20261214T210005Z-desktop-macos`.
String backupName(DateTime createdAt, String device) {
  final at = createdAt.toUtc().toIso8601String();
  final stamp =
      '${at.substring(0, 4)}${at.substring(5, 7)}${at.substring(8, 10)}'
      'T${at.substring(11, 13)}${at.substring(14, 16)}${at.substring(17, 19)}Z';
  return 'atode-backup-$stamp-${deviceSlug(device)}';
}

const _encoder = JsonEncoder.withIndent('  ');

List<int> _json(Object? value) => utf8.encode('${_encoder.convert(value)}\n');

/// Builds a backup of [records] (GH71-AC1, GH71-AC2).
///
/// [records] maps the normalized URL of each link to its record, exactly
/// as the store of the device keeps it. `links.json` has the records as
/// they are, sorted by the key, so it carries each field, also one that
/// this code does not know.
BackupContent buildBackup({
  required Map<String, Object?> records,
  required DateTime createdAt,
  required String device,
  required String appVersion,
}) {
  final keys = records.keys.toList()..sort();
  final links = _json([for (final key in keys) records[key]]);
  final manifest = _json({
    'format': backupFormat,
    'formatVersion': backupFormatVersion,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'device': deviceSlug(device),
    'appVersion': appVersion,
    'linkCount': keys.length,
    'files': [
      {
        'name': linksFile,
        'bytes': links.length,
        'sha256': sha256.convert(links).toString(),
      },
    ],
  });
  return BackupContent(backupName(createdAt, device), keys.length, [
    BackupFile(linksFile, links),
    BackupFile(manifestFile, manifest),
  ]);
}

/// Checks the [files] of a backup against its manifest (GH71-AC3). Returns
/// one problem for each file that is missing, has another size, or has
/// another checksum. An empty list means the backup is complete.
List<String> checkBackup(Map<String, List<int>> files) {
  final raw = files[manifestFile];
  if (raw == null) return ['$manifestFile is missing'];
  final Object? manifest;
  try {
    manifest = jsonDecode(utf8.decode(raw));
  } on FormatException catch (error) {
    return ['$manifestFile is not JSON: ${error.message}'];
  }
  if (manifest is! Map<String, Object?> ||
      manifest['format'] != backupFormat ||
      manifest['formatVersion'] != backupFormatVersion ||
      manifest['files'] is! List<Object?>) {
    return [
      '$manifestFile is not an $backupFormat manifest of version '
          '$backupFormatVersion',
    ];
  }
  final problems = <String>[];
  for (final entry in manifest['files']! as List<Object?>) {
    if (entry is! Map<String, Object?> || entry['name'] is! String) {
      problems.add('$manifestFile has a file entry with no name');
      continue;
    }
    final name = entry['name']! as String;
    final bytes = files[name];
    if (bytes == null) {
      problems.add('$name is missing');
    } else if (bytes.length != entry['bytes']) {
      problems.add('$name has ${bytes.length} bytes, not ${entry['bytes']}');
    } else if (sha256.convert(bytes).toString() != entry['sha256']) {
      problems.add('$name has another SHA-256 than the manifest');
    }
  }
  return problems;
}
