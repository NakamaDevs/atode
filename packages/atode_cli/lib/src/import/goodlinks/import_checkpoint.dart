import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../store/file_storage_area.dart';
import 'goodlinks_cli.dart' show goodLinksTime;
import 'goodlinks_mapper.dart';
import 'goodlinks_pager.dart';

/// The counts of an import. They hold numbers only.
final class ImportCounts {
  const ImportCounts({
    this.pages = 0,
    this.read = 0,
    this.created = 0,
    this.alreadyStored = 0,
    this.toSend = 0,
    this.notHttp = 0,
    this.invalid = 0,
    this.refused = 0,
    this.suspectDates = 0,
    this.duplicateUrls = 0,
    this.attributesUpdated = 0,
    this.attributesUnchanged = 0,
    this.attributesNotFound = 0,
    this.attributesSkipped = 0,
    this.highlights = 0,
    this.attributesBytes = 0,
    this.articlesFound = 0,
    this.articlesStored = 0,
    this.articlesUnchanged = 0,
    this.articlesNone = 0,
    this.articlesTooLarge = 0,
    this.articlesUnavailable = 0,
    this.articlesNotFound = 0,
    this.articleBytes = 0,
    this.articlesSkippedKnown = 0,
  });

  factory ImportCounts.fromJson(Map<String, Object?> json) {
    int field(String name) {
      final value = json[name];
      if (value is! int || value < 0) {
        throw FormatException('The checkpoint has no count "$name".');
      }
      return value;
    }

    // Counts that a checkpoint of schema 1 does not have (GH-41).
    int optional(String name) => json.containsKey(name) ? field(name) : 0;

    return ImportCounts(
      pages: field('pages'),
      read: field('read'),
      created: field('created'),
      alreadyStored: field('alreadyStored'),
      toSend: field('toSend'),
      notHttp: field('notHttp'),
      invalid: field('invalid'),
      refused: field('refused'),
      suspectDates: field('suspectDates'),
      duplicateUrls: field('duplicateUrls'),
      attributesUpdated: optional('attributesUpdated'),
      attributesUnchanged: optional('attributesUnchanged'),
      attributesNotFound: optional('attributesNotFound'),
      attributesSkipped: optional('attributesSkipped'),
      highlights: optional('highlights'),
      attributesBytes: optional('attributesBytes'),
      articlesFound: optional('articlesFound'),
      articlesStored: optional('articlesStored'),
      articlesUnchanged: optional('articlesUnchanged'),
      articlesNone: optional('articlesNone'),
      articlesTooLarge: optional('articlesTooLarge'),
      articlesUnavailable: optional('articlesUnavailable'),
      articlesNotFound: optional('articlesNotFound'),
      articleBytes: optional('articleBytes'),
      articlesSkippedKnown: optional('articlesSkippedKnown'),
    );
  }

  /// Steps of the pager that are done.
  final int pages;

  /// Links read from GoodLinks, each one time.
  final int read;

  /// Links that the server stored as new.
  final int created;

  /// Links whose normalized URL the account already held.
  final int alreadyStored;

  /// Links that passed the mapper. In a dry run, the links to send.
  final int toSend;
  final int notHttp;
  final int invalid;
  final int refused;

  /// Links with a saved time before the year 2000. They are imported.
  final int suspectDates;

  /// In a dry run: links whose normalized URL another link of the library
  /// already has.
  final int duplicateUrls;

  /// Links whose `goodlinks` namespace changed (GH41-AC22).
  final int attributesUpdated;

  /// Links whose namespace already had the same value.
  final int attributesUnchanged;

  /// Links that the account does not hold live; the import leaves them.
  final int attributesNotFound;

  /// Links whose namespace value was too large, or that the server refused.
  final int attributesSkipped;

  /// Highlights put into a namespace value that the import sent.
  final int highlights;

  /// The UTF-8 bytes of the namespace values that fit, in canonical form:
  /// about what the local copy of each client grows by.
  final int attributesBytes;

  /// Links with cached article text that fits, to send (GH-41 step 3).
  final int articlesFound;

  /// Articles that the server stored.
  final int articlesStored;

  /// Articles that the server already had with the same text.
  final int articlesUnchanged;

  /// Links that GoodLinks has no cached text for.
  final int articlesNone;

  /// Articles over 1 MiB of UTF-8. The import skips them.
  final int articlesTooLarge;

  /// Links that GoodLinks gave no article answer for, on every try
  /// (GH41-AC49). The import stores the link with no article.
  final int articlesUnavailable;

  /// Articles of links that the account does not hold live.
  final int articlesNotFound;

  /// Links that the run did not read the article of, because the server
  /// had the link at the start of the import (`--articles-for-new-links`,
  /// GH41-AC52).
  final int articlesSkippedKnown;

  /// The UTF-8 bytes of the articles that fit.
  final int articleBytes;

  int get skipped => notHttp + invalid + refused;

  ImportCounts add({
    int pages = 0,
    int read = 0,
    int created = 0,
    int alreadyStored = 0,
    int toSend = 0,
    int suspectDates = 0,
    int duplicateUrls = 0,
    Map<SkipReason, int> skipped = const {},
    int attributesUpdated = 0,
    int attributesUnchanged = 0,
    int attributesNotFound = 0,
    int attributesSkipped = 0,
    int highlights = 0,
    int attributesBytes = 0,
    int articlesFound = 0,
    int articlesStored = 0,
    int articlesUnchanged = 0,
    int articlesNone = 0,
    int articlesTooLarge = 0,
    int articlesUnavailable = 0,
    int articlesNotFound = 0,
    int articleBytes = 0,
    int articlesSkippedKnown = 0,
  }) => ImportCounts(
    pages: this.pages + pages,
    read: this.read + read,
    created: this.created + created,
    alreadyStored: this.alreadyStored + alreadyStored,
    toSend: this.toSend + toSend,
    notHttp: notHttp + (skipped[SkipReason.notHttp] ?? 0),
    invalid: invalid + (skipped[SkipReason.invalid] ?? 0),
    refused: refused + (skipped[SkipReason.refused] ?? 0),
    suspectDates: this.suspectDates + suspectDates,
    duplicateUrls: this.duplicateUrls + duplicateUrls,
    attributesUpdated: this.attributesUpdated + attributesUpdated,
    attributesUnchanged: this.attributesUnchanged + attributesUnchanged,
    attributesNotFound: this.attributesNotFound + attributesNotFound,
    attributesSkipped: this.attributesSkipped + attributesSkipped,
    highlights: this.highlights + highlights,
    attributesBytes: this.attributesBytes + attributesBytes,
    articlesFound: this.articlesFound + articlesFound,
    articlesStored: this.articlesStored + articlesStored,
    articlesUnchanged: this.articlesUnchanged + articlesUnchanged,
    articlesNone: this.articlesNone + articlesNone,
    articlesTooLarge: this.articlesTooLarge + articlesTooLarge,
    articlesUnavailable: this.articlesUnavailable + articlesUnavailable,
    articlesNotFound: this.articlesNotFound + articlesNotFound,
    articleBytes: this.articleBytes + articleBytes,
    articlesSkippedKnown: this.articlesSkippedKnown + articlesSkippedKnown,
  );

  Map<String, Object?> toJson() => {
    'pages': pages,
    'read': read,
    'created': created,
    'alreadyStored': alreadyStored,
    'toSend': toSend,
    'notHttp': notHttp,
    'invalid': invalid,
    'refused': refused,
    'suspectDates': suspectDates,
    'duplicateUrls': duplicateUrls,
    'attributesUpdated': attributesUpdated,
    'attributesUnchanged': attributesUnchanged,
    'attributesNotFound': attributesNotFound,
    'attributesSkipped': attributesSkipped,
    'highlights': highlights,
    'attributesBytes': attributesBytes,
    'articlesFound': articlesFound,
    'articlesStored': articlesStored,
    'articlesUnchanged': articlesUnchanged,
    'articlesNone': articlesNone,
    'articlesTooLarge': articlesTooLarge,
    'articlesUnavailable': articlesUnavailable,
    'articlesNotFound': articlesNotFound,
    'articleBytes': articleBytes,
    'articlesSkippedKnown': articlesSkippedKnown,
  };
}

/// Where an import is, so the same command goes on after a stop
/// (GH39-AC26). It holds GoodLinks IDs, one time, and counts. It holds no
/// URL, title, tag, or token.
final class ImportCheckpoint {
  const ImportCheckpoint({
    required this.server,
    required this.credential,
    required this.startedAt,
    required this.updatedAt,
    this.cursor = ImportCursor.start,
    this.counts = const ImportCounts(),
    this.finishedAt,
    this.fromSchema = schema,
  });

  /// The number of this file format. Schema 2 (GH-41) sends the GoodLinks
  /// namespace of each link; schema 1 did not.
  static const schema = 2;

  /// The schema of the file this checkpoint was read from.
  final int fromSchema;

  /// Whether the import that wrote it sent no attributes, so its place in
  /// the library is not a place to go on from (GH-41).
  bool get beforeAttributes => fromSchema < 2;

  /// Reads [json]. Throws [FormatException] for a schema number that this
  /// version does not know, or for a file that is not a checkpoint.
  factory ImportCheckpoint.fromJson(Map<String, Object?> json) {
    final fromSchema = json['schema'];
    if (fromSchema != 1 && fromSchema != schema) {
      throw const CheckpointSchemaException();
    }
    DateTime? time(String name, {bool required = true}) {
      final value = json[name];
      if (value == null && !required) return null;
      final parsed = value is String ? DateTime.tryParse(value) : null;
      if (parsed == null) {
        throw FormatException('The checkpoint has no time "$name".');
      }
      return parsed.toUtc();
    }

    final server = json['server'];
    final credential = json['credential'];
    final cursor = json['cursor'];
    final counts = json['counts'];
    if (server is! String ||
        credential is! String ||
        cursor is! Map<String, Object?> ||
        counts is! Map<String, Object?>) {
      throw const FormatException('The checkpoint file is not valid.');
    }
    final at = cursor['at'];
    final ids = cursor['ids'];
    if ((at != null && (at is! String || DateTime.tryParse(at) == null)) ||
        ids is! List<Object?> ||
        ids.any((id) => id is! String)) {
      throw const FormatException('The checkpoint has no valid cursor.');
    }
    return ImportCheckpoint(
      server: server,
      credential: credential,
      cursor: ImportCursor(
        at: at == null ? null : DateTime.parse(at as String).toUtc(),
        ids: ids.cast<String>().toSet(),
        exclusive: cursor['exclusive'] == true,
      ),
      counts: ImportCounts.fromJson(counts),
      startedAt: time('startedAt')!,
      updatedAt: time('updatedAt')!,
      finishedAt: time('finishedAt', required: false),
      fromSchema: fromSchema! as int,
    );
  }

  /// The origin of the server that gets the links.
  final String server;

  /// A short mark of the credentials: the first 8 hexadecimal characters
  /// of the SHA-256 of the token. A token cannot ask the server for the
  /// name of its account, so this mark is how the import sees that the
  /// profile now has other credentials. The token cannot be made from it.
  final String credential;
  final ImportCursor cursor;
  final ImportCounts counts;
  final DateTime startedAt;
  final DateTime updatedAt;

  /// When the import read the last link, or null while it is not done.
  final DateTime? finishedAt;

  ImportCheckpoint copyWith({
    ImportCursor? cursor,
    ImportCounts? counts,
    DateTime? updatedAt,
    DateTime? finishedAt,
  }) => ImportCheckpoint(
    server: server,
    credential: credential,
    startedAt: startedAt,
    cursor: cursor ?? this.cursor,
    counts: counts ?? this.counts,
    updatedAt: updatedAt ?? this.updatedAt,
    finishedAt: finishedAt ?? this.finishedAt,
  );

  Map<String, Object?> toJson() => {
    'schema': schema,
    'server': server,
    'credential': credential,
    'cursor': {
      'at': cursor.at == null ? null : goodLinksTime(cursor.at!),
      'ids': cursor.ids.toList()..sort(),
      'exclusive': cursor.exclusive,
    },
    'counts': counts.toJson(),
    'startedAt': startedAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'finishedAt': finishedAt?.toUtc().toIso8601String(),
  };
}

/// The checkpoint has a schema number that this version does not know.
final class CheckpointSchemaException extends FormatException {
  const CheckpointSchemaException()
    : super('The checkpoint is from another version of atode.');
}

/// Another import runs for this profile (GH39-AC32).
final class ImportRunningException implements Exception {
  const ImportRunningException();

  @override
  String toString() => 'ImportRunningException';
}

/// The files of the GoodLinks import in the folder `import` of a profile.
final class ImportFiles {
  ImportFiles(Directory profileFolder)
    : folder = Directory(p.join(profileFolder.path, 'import'));

  final Directory folder;

  /// The checkpoint of a real import.
  String get checkpoint => p.join(folder.path, 'goodlinks.json');

  /// The checkpoint of a dry run (GH39-AC36). A dry run never moves the
  /// checkpoint of a real import.
  String get dryRunCheckpoint => p.join(folder.path, 'goodlinks.dry-run.json');

  /// The counts of the last dry run that finished. The real import shows
  /// them before its first write.
  String get dryRunResult =>
      p.join(folder.path, 'goodlinks.dry-run-result.json');

  /// The 64-bit FNV-1a hashes of the links that the server had at the
  /// start of an import with `--articles-for-new-links` (GH41-AC52). A run
  /// that goes on after a stop uses them, so a link that the stopped run
  /// saved with no article is still new. It holds no URL.
  String get knownLinks => p.join(folder.path, 'goodlinks-known.json');

  String get _lock => p.join(folder.path, 'goodlinks.lock');

  /// Reads the JSON object in [path], or null when there is no file.
  ///
  /// Throws [FormatException] when the file is not a JSON object.
  Future<Map<String, Object?>?> readJson(String path) async {
    final file = File(path);
    if (!file.existsSync()) return null;
    final Object? value;
    try {
      value = jsonDecode(await file.readAsString());
    } on FormatException {
      throw const FormatException('The checkpoint file is not JSON.');
    }
    if (value is! Map<String, Object?>) {
      throw const FormatException('The checkpoint file is not valid.');
    }
    return value;
  }

  /// Writes [json] to [path] with mode `0600`, through a temporary file
  /// and a rename, so a stopped write leaves the old file.
  Future<void> writeJson(String path, Map<String, Object?> json) async {
    await _ensureFolder();
    final temporary = File('$path.$pid.tmp');
    try {
      await temporary.writeAsString('${jsonEncode(json)}\n', flush: true);
      setMode(temporary.path, 0x180);
      await temporary.rename(path);
    } finally {
      if (temporary.existsSync()) temporary.deleteSync();
    }
  }

  Future<void> delete(String path) async {
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }

  Future<void> _ensureFolder() async {
    await ensurePrivateFolder(folder.parent);
    await ensurePrivateFolder(folder);
  }

  /// Runs [body] while this process holds the import lock of the profile.
  /// The lock is a lock of the operating system on a file, so the system
  /// releases it when a process ends in any way, and a dead process
  /// blocks no new run.
  ///
  /// Throws [ImportRunningException] when another process holds it.
  Future<T> locked<T>(Future<T> Function() body) async {
    await _ensureFolder();
    final isNew = !File(_lock).existsSync();
    final file = await File(_lock).open(mode: FileMode.append);
    try {
      if (isNew) setMode(_lock, 0x180);
      try {
        await file.lock(FileLock.exclusive);
      } on FileSystemException {
        throw const ImportRunningException();
      }
      try {
        return await body();
      } finally {
        await file.unlock();
      }
    } finally {
      await file.close();
    }
  }
}
