import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The value of `format` in `manifest.json`.
const backupFormat = 'atode-backup';

/// The version of the format. A reader refuses another version.
const backupFormatVersion = 1;

/// The names of the two files of each backup.
const linksFile = 'links.json';
const manifestFile = 'manifest.json';

/// The folder of the article files in a backup (GH-41 step 3).
const articlesFolder = 'articles';

/// One file of a backup.
///
/// A file has its [bytes] in memory, or a [copyFrom] path: then the
/// writer copies that file, and [bytes] is empty. An article file of a
/// mirror is copied, so a backup of 1 GB of articles never is in memory.
final class BackupFile {
  const BackupFile(this.name, this.bytes) : copyFrom = null;

  const BackupFile.copy(this.name, String this.copyFrom) : bytes = const [];

  final String name;
  final List<int> bytes;

  /// The path of the file to copy, or null when [bytes] has the content.
  final String? copyFrom;
}

/// The name of the article file of [normalizedUrl], with no folder and no
/// extension: the SHA-256 of the key in UTF-8, as 64 hexadecimal digits.
/// A URL can be longer than a file name, and can have any character.
String articleName(String normalizedUrl) =>
    sha256.convert(utf8.encode(normalizedUrl)).toString();

/// The path of the article file [name] in a backup.
String articlePath(String name) => '$articlesFolder/$name.md';

/// The size and the SHA-256 of one file.
typedef FileDigest = ({int bytes, String sha256});

/// The digest of [bytes].
FileDigest digestOf(List<int> bytes) =>
    (bytes: bytes.length, sha256: sha256.convert(bytes).toString());

/// One article to put into a backup: the Markdown of the link
/// [normalizedUrl], from [source]. The text is in [markdown] (UTF-8), or
/// in the file at [path]; [digest] is the size and SHA-256 of that text.
final class BackupArticle {
  BackupArticle.text({
    required this.normalizedUrl,
    required this.source,
    required String text,
  }) : markdown = utf8.encode(text),
       path = null,
       digest = digestOf(utf8.encode(text));

  const BackupArticle.file({
    required this.normalizedUrl,
    required this.source,
    required String this.path,
    required this.digest,
  }) : markdown = null;

  final String normalizedUrl;
  final String source;
  final List<int>? markdown;
  final String? path;
  final FileDigest digest;
}

/// One article of a backup, as the manifest lists it.
final class BackupArticleRef {
  const BackupArticleRef(this.normalizedUrl, this.source, this.name);

  final String normalizedUrl;
  final String source;

  /// The file name, as [articleName] gives it.
  final String name;

  /// The path of the file in the backup.
  String get path => articlePath(name);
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

/// The text of [records] in `links.json`, for a writer that has them in
/// pages (GH94-AC2). [first] is true for the first record of the file. The
/// writer adds [linksEnd] after the last one.
List<int> linksPart(List<Object?> records, {required bool first}) {
  final out = StringBuffer();
  for (final record in records) {
    // A line end is only between the parts of a value: JSON escapes the
    // line ends in a text.
    final text = _encoder.convert(record).replaceAll('\n', '\n  ');
    out.write('${first ? '[' : ','}\n  $text');
    first = false;
  }
  return utf8.encode(out.toString());
}

/// The end of `links.json` after [linksPart].
List<int> linksEnd({required bool empty}) =>
    utf8.encode(empty ? '[]\n' : '\n]\n');

/// Builds a backup of [records] (GH71-AC1, GH71-AC2).
///
/// [records] maps the normalized URL of each link to its record, exactly
/// as the store of the device keeps it. `links.json` has the records as
/// they are, sorted by the key, so it carries each field, also one that
/// this code does not know.
///
/// [articles] are the article texts (GH-41 step 3). Each goes into
/// `articles/<name>.md`, and the manifest lists it in `files` and in
/// `articles`. `formatVersion` stays 1: a reader that does not know
/// `articles` still checks each file and reads `links.json`.
BackupContent buildBackup({
  required Map<String, Object?> records,
  required DateTime createdAt,
  required String device,
  required String appVersion,
  List<BackupArticle> articles = const [],
}) {
  final keys = records.keys.toList()..sort();
  final links = _json([for (final key in keys) records[key]]);
  final rest = articlesAndManifest(
    createdAt: createdAt,
    device: device,
    appVersion: appVersion,
    linkCount: keys.length,
    links: digestOf(links),
    articles: articles,
  );
  return BackupContent(backupName(createdAt, device), keys.length, [
    BackupFile(linksFile, links),
    ...rest,
  ]);
}

/// The files of a backup after `links.json`: the [articles], and the
/// manifest as the last one.
List<BackupFile> articlesAndManifest({
  required DateTime createdAt,
  required String device,
  required String appVersion,
  required int linkCount,
  required FileDigest links,
  required List<BackupArticle> articles,
}) {
  final sorted = [...articles]
    ..sort((a, b) => a.normalizedUrl.compareTo(b.normalizedUrl));
  return [
    for (final article in sorted)
      if (article.markdown case final bytes?)
        BackupFile(articlePath(articleName(article.normalizedUrl)), bytes)
      else
        BackupFile.copy(
          articlePath(articleName(article.normalizedUrl)),
          article.path!,
        ),
    BackupFile(
      manifestFile,
      buildManifest(
        createdAt: createdAt,
        device: device,
        appVersion: appVersion,
        linkCount: linkCount,
        links: links,
        articles: [
          for (final article in sorted)
            (
              normalizedUrl: article.normalizedUrl,
              source: article.source,
              digest: article.digest,
            ),
        ],
      ),
    ),
  ];
}

/// One article as [buildManifest] lists it.
typedef ManifestArticle = ({
  String normalizedUrl,
  String source,
  FileDigest digest,
});

/// The `manifest.json` of a backup whose files the caller writes: [links]
/// is the digest of `links.json`. A writer that streams its files, such as
/// the export of the server (GH-106), uses it alone.
List<int> buildManifest({
  required DateTime createdAt,
  required String device,
  required String appVersion,
  required int linkCount,
  required FileDigest links,
  required List<ManifestArticle> articles,
}) {
  final names = [
    for (final article in articles) articleName(article.normalizedUrl),
  ];
  return _json({
    'format': backupFormat,
    'formatVersion': backupFormatVersion,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'device': deviceSlug(device),
    'appVersion': appVersion,
    'linkCount': linkCount,
    'files': [
      {'name': linksFile, 'bytes': links.bytes, 'sha256': links.sha256},
      for (final (i, article) in articles.indexed)
        {
          'name': articlePath(names[i]),
          'bytes': article.digest.bytes,
          'sha256': article.digest.sha256,
        },
    ],
    'articleCount': articles.length,
    'articles': [
      for (final (i, article) in articles.indexed)
        {
          'normalizedUrl': article.normalizedUrl,
          'source': article.source,
          'name': names[i],
        },
    ],
  });
}

/// Checks the [files] of a backup against its manifest (GH71-AC3). Returns
/// one problem for each file that is missing, has another size, or has
/// another checksum. An empty list means the backup is complete.
List<String> checkBackup(Map<String, List<int>> files) {
  final raw = files[manifestFile];
  if (raw == null) return ['$manifestFile is missing'];
  return checkManifest(raw, (name) {
    final bytes = files[name];
    return bytes == null ? null : digestOf(bytes);
  });
}

/// The names that a manifest can list: `links.json` and the article
/// files. Any other name, for example one with `..`, is a problem, so a
/// reader never opens a file outside the backup.
final _fileName = RegExp(r'^(links\.json|articles/[0-9a-f]{64}\.md)$');

/// Checks the manifest [raw] against the files of a backup. [digest]
/// gives the size and SHA-256 of a listed file, or null when it is
/// missing. A file system reader computes the digests as a stream, so no
/// article is in memory as a whole.
List<String> checkManifest(
  List<int> raw,
  FileDigest? Function(String name) digest,
) {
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
    if (!_fileName.hasMatch(name)) {
      problems.add('$manifestFile lists a file with a name that is not valid');
      continue;
    }
    final found = digest(name);
    if (found == null) {
      problems.add('$name is missing');
    } else if (found.bytes != entry['bytes']) {
      problems.add('$name has ${found.bytes} bytes, not ${entry['bytes']}');
    } else if (found.sha256 != entry['sha256']) {
      problems.add('$name has another SHA-256 than the manifest');
    }
  }
  final listed = {
    for (final entry in manifest['files']! as List<Object?>)
      if (entry is Map<String, Object?> && entry['name'] is String)
        entry['name']! as String,
  };
  final articles = manifest['articles'];
  if (articles != null) {
    final refs = _articleRefs(articles);
    if (refs == null) {
      problems.add('$manifestFile has an articles list that is not valid');
    } else {
      for (final ref in refs) {
        if (!listed.contains(ref.path)) {
          problems.add('$manifestFile lists an article with no file');
        }
      }
      if (manifest['articleCount'] != refs.length) {
        problems.add('$manifestFile has an articleCount that is not valid');
      }
    }
  }
  return problems;
}

/// The articles that the manifest [raw] lists, in its order. A backup
/// before GH-41 step 3 has none. Call it after [checkManifest] found no
/// problem.
List<BackupArticleRef> readBackupArticles(List<int> raw) {
  final manifest = jsonDecode(utf8.decode(raw));
  if (manifest is! Map<String, Object?>) return const [];
  final articles = manifest['articles'];
  if (articles == null) return const [];
  return _articleRefs(articles) ?? const [];
}

final _name = RegExp(r'^[0-9a-f]{64}$');

List<BackupArticleRef>? _articleRefs(Object? articles) {
  if (articles is! List<Object?>) return null;
  final refs = <BackupArticleRef>[];
  final keys = <String>{};
  for (final entry in articles) {
    if (entry is! Map<String, Object?>) return null;
    final (normalizedUrl, source, name) = (
      entry['normalizedUrl'],
      entry['source'],
      entry['name'],
    );
    if (normalizedUrl is! String ||
        source is! String ||
        name is! String ||
        !_name.hasMatch(name) ||
        name != articleName(normalizedUrl) ||
        !keys.add(normalizedUrl)) {
      return null;
    }
    refs.add(BackupArticleRef(normalizedUrl, source, name));
  }
  return refs;
}
