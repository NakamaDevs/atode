import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'backup_format.dart';
import 'restore.dart';

/// The result of [BackupFolder.write].
sealed class BackupResult {
  const BackupResult();
}

/// A complete and checked backup under its final name.
final class BackupWritten extends BackupResult {
  const BackupWritten(this.name, this.path, this.linkCount, this.linksSha256);

  final String name;
  final String path;
  final int linkCount;

  /// The hex SHA-256 of `links.json`, as in the manifest.
  final String linksSha256;
}

/// A backup that was not written. No older backup changed.
final class BackupFailed extends BackupResult {
  const BackupFailed(this.reason);

  final String reason;
}

/// Writes one file. A test replaces it to make a write fail.
typedef WriteFile = Future<void> Function(File file, List<int> bytes);

Future<void> _writeFile(File file, List<int> bytes) =>
    file.writeAsBytes(bytes, flush: true);

/// The folder that holds the backups, for example `Atode Backups` in
/// iCloud Drive (GH71-AC4 to GH71-AC6).
final class BackupFolder {
  BackupFolder(this.directory, {this.keep = 7, WriteFile? writeFile})
    : _write = writeFile ?? _writeFile {
    if (keep < 1) throw ArgumentError.value(keep, 'keep', 'is less than 1');
  }

  final Directory directory;

  /// How many complete backups of one device stay.
  final int keep;

  final WriteFile _write;

  String _path(String name) => '${directory.path}/$name';

  /// Writes [content] under a temporary name that starts with a dot,
  /// checks each file, and then renames the folder (GH71-AC4). Then it
  /// deletes the oldest backups of the same device, so [keep] stay
  /// (GH71-AC6). A failure deletes only the temporary folder (GH71-AC5).
  Future<BackupResult> write(BackupContent content) => _commit(content.name, (
    folder,
  ) async {
    await _writeFiles(folder, content.files);
    final links = content.files.firstWhere((file) => file.name == linksFile);
    return (count: content.linkCount, links: digestOf(links.bytes));
  });

  /// Writes a backup whose records come in [pages], as [write] does, and
  /// never holds more than one page (GH94-AC2). The records are in the
  /// order of their keys.
  Future<BackupResult> writePages(
    Stream<List<Object?>> pages, {
    required DateTime createdAt,
    required String device,
    required String appVersion,
    List<BackupArticle> articles = const [],
  }) => _commit(backupName(createdAt, device), (folder) async {
    var count = 0;
    var bytes = 0;
    late final Digest digest;
    final hash = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((all) => digest = all.single),
    );
    final file = await File('${folder.path}/$linksFile')
        .open(mode: FileMode.writeOnly);
    try {
      Future<void> add(List<int> part) async {
        hash.add(part);
        bytes += part.length;
        await file.writeFrom(part);
      }

      await for (final page in pages) {
        if (page.isEmpty) continue;
        await add(linksPart(page, first: count == 0));
        count += page.length;
      }
      await add(linksEnd(empty: count == 0));
      await file.flush();
    } finally {
      await file.close();
    }
    hash.close();
    final links = (bytes: bytes, sha256: '$digest');
    await _writeFiles(
      folder,
      articlesAndManifest(
        createdAt: createdAt,
        device: device,
        appVersion: appVersion,
        linkCount: count,
        links: links,
        articles: articles,
      ),
    );
    return (count: count, links: links);
  });

  Future<void> _writeFiles(Directory folder, List<BackupFile> files) async {
    if (files.any((file) => file.name.startsWith('$articlesFolder/'))) {
      await Directory('${folder.path}/$articlesFolder').create();
    }
    for (final file in files) {
      final target = File('${folder.path}/${file.name}');
      if (file.copyFrom case final source?) {
        await File(source).copy(target.path);
      } else {
        await _write(target, file.bytes);
      }
    }
  }

  /// Runs [fill] on a temporary folder, checks it, and gives it [name].
  Future<BackupResult> _commit(
    String name,
    Future<({int count, FileDigest links})> Function(Directory folder) fill,
  ) async {
    if (!directory.existsSync()) {
      return BackupFailed('The folder ${directory.path} does not exist.');
    }
    final device = _device(name);
    final target = Directory(_path(name));
    if (target.existsSync()) {
      return BackupFailed('A backup $name already exists.');
    }
    _removeTemporary(device);
    final temporary = Directory(_path('.$name.partial'));
    final ({int count, FileDigest links}) written;
    try {
      await temporary.create();
      written = await fill(temporary);
      final problems = await _check(temporary.path);
      if (problems.isNotEmpty) {
        throw StateError(
          'The check after the write failed: ${problems.join('; ')}.',
        );
      }
      await temporary.rename(target.path);
    } on Object catch (error) {
      if (temporary.existsSync()) temporary.deleteSync(recursive: true);
      return BackupFailed('The backup $name failed: ${_reason(error)}');
    }
    _removeOld(device);
    return BackupWritten(
      name,
      target.path,
      written.count,
      written.links.sha256,
    );
  }

  /// Checks the backup [name] in this folder (GH71-AC3).
  Future<List<String>> check(String name) => _check(_path(name));

  /// The names of the complete backups of [device], newest first.
  List<String> backups(String device) {
    final pattern = RegExp(
      '^atode-backup-\\d{8}T\\d{6}Z-${RegExp.escape(device)}\$',
    );
    return [
      for (final entry in directory.listSync())
        if (entry is Directory && pattern.hasMatch(_name(entry))) _name(entry),
    ]..sort((a, b) => b.compareTo(a));
  }

  /// The complete backups of every device in this folder, newest first
  /// (GH72-AC11). A folder whose manifest does not read is not in the list.
  List<BackupSummary> all() {
    if (!directory.existsSync()) return const [];
    final pattern = RegExp(r'^atode-backup-\d{8}T\d{6}Z-[a-z0-9-]+$');
    final found = <BackupSummary>[];
    for (final entry in directory.listSync()) {
      if (entry is! Directory || !pattern.hasMatch(_name(entry))) continue;
      final summary = BackupSummary._read(entry, _name(entry));
      if (summary != null) found.add(summary);
    }
    return found..sort((a, b) {
      final time = b.createdAt.compareTo(a.createdAt);
      return time != 0 ? time : b.name.compareTo(a.name);
    });
  }

  Future<List<String>> _check(String path) async {
    final folder = Directory(path);
    if (!folder.existsSync()) return ['$path does not exist'];
    return checkBackupFolder(folder);
  }

  void _removeOld(String device) {
    for (final name in backups(device).skip(keep)) {
      Directory(_path(name)).deleteSync(recursive: true);
    }
  }

  void _removeTemporary(String device) {
    final pattern = RegExp(
      '^\\.atode-backup-\\d{8}T\\d{6}Z-${RegExp.escape(device)}\\.partial\$',
    );
    for (final entry in directory.listSync()) {
      if (entry is Directory && pattern.hasMatch(_name(entry))) {
        entry.deleteSync(recursive: true);
      }
    }
  }

  static String _device(String name) =>
      name.replaceFirst(RegExp(r'^atode-backup-\d{8}T\d{6}Z-'), '');

  static String _name(FileSystemEntity entity) =>
      entity.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);

  static String _reason(Object error) => switch (error) {
    FileSystemException(:final message, :final osError) =>
      osError == null ? message : '$message (${osError.message})',
    StateError(:final message) => message,
    _ => '$error',
  };
}

/// A folder that has no `manifest.json` and no `links.json`.
final class NoBackupHere implements Exception {
  const NoBackupHere(this.path);

  final String path;

  @override
  String toString() => '$path is not a backup folder: it has no manifest.json.';
}

/// Checks the backup folder [backup] against its manifest, as
/// [checkBackup] does. It reads each file as a stream, so a large backup
/// is never in memory as a whole.
Future<List<String>> checkBackupFolder(Directory backup) async {
  final manifest = File('${backup.path}/$manifestFile');
  if (!manifest.existsSync()) return ['$manifestFile is missing'];
  final raw = await manifest.readAsBytes();
  final digests = <String, FileDigest?>{};
  // A first pass gets the listed names; checkManifest refuses a name
  // that is not valid before any file of it is read.
  checkManifest(raw, (name) {
    digests[name] = null;
    return null;
  });
  for (final name in digests.keys.toList()) {
    if (name.contains('..') || name.startsWith('/')) continue;
    final file = File('${backup.path}/$name');
    if (!file.existsSync()) continue;
    final hash = await sha256.bind(file.openRead()).first;
    digests[name] = (bytes: await file.length(), sha256: hash.toString());
  }
  return checkManifest(raw, (name) => digests[name]);
}

/// A backup folder that passed [checkBackupFolder]: its link records and
/// its articles (GH72-AC1, GH-41 step 3).
final class BackupRead {
  BackupRead._(this.folder, this.records, this.articles);

  final Directory folder;
  final List<Object?> records;
  final List<BackupArticleRef> articles;

  /// The Markdown of [article].
  Future<String> readText(BackupArticleRef article) =>
      File('${folder.path}/${article.path}').readAsString();
}

/// Reads the backup folder [backup] after a check of every file.
///
/// Throws [NoBackupHere] when the folder has no manifest and no links,
/// and [BackupDamaged] when the check fails.
Future<BackupRead> readBackup(Directory backup) async {
  final files = await readBackupFiles(backup);
  final problems = await checkBackupFolder(backup);
  if (problems.isNotEmpty) throw BackupDamaged(problems);
  final links = jsonDecode(utf8.decode(files[linksFile]!));
  if (links is! List) throw BackupDamaged(['$linksFile is not a list.']);
  return BackupRead._(backup, links, readBackupArticles(files[manifestFile]!));
}

/// The files of the backup folder [backup], for [readBackupRecords] (#72).
///
/// Throws [NoBackupHere] when the folder has neither file.
Future<Map<String, List<int>>> readBackupFiles(Directory backup) async {
  final files = <String, List<int>>{};
  for (final name in [manifestFile, linksFile]) {
    final file = File('${backup.path}/$name');
    if (file.existsSync()) files[name] = await file.readAsBytes();
  }
  if (files.isEmpty) throw NoBackupHere(backup.path);
  return files;
}

/// One backup in a folder, as its manifest describes it.
final class BackupSummary {
  const BackupSummary({
    required this.name,
    required this.path,
    required this.createdAt,
    required this.device,
    required this.linkCount,
  });

  final String name;
  final String path;
  final DateTime createdAt;
  final String device;
  final int linkCount;

  static BackupSummary? _read(Directory folder, String name) {
    try {
      final manifest = jsonDecode(
        File('${folder.path}/$manifestFile').readAsStringSync(),
      );
      if (manifest is! Map) return null;
      final createdAt = DateTime.parse(manifest['createdAt'] as String);
      return BackupSummary(
        name: name,
        path: folder.path,
        createdAt: createdAt.toUtc(),
        device: manifest['device'] as String,
        linkCount: manifest['linkCount'] as int,
      );
    } on Object {
      return null;
    }
  }
}
