import 'dart:convert';
import 'dart:io';

import 'article_store.dart';
import 'backup_format.dart';

/// The result of [ArticleMirror.update].
final class MirrorUpdate {
  const MirrorUpdate({
    required this.read,
    required this.removed,
    required this.count,
  });

  /// The articles that the update got from the server.
  final int read;

  /// The files of keys that the server no longer has.
  final int removed;

  /// The articles in the mirror after the update.
  final int count;
}

/// A copy of the account's articles in a folder of the device, one file
/// for each article, named by [articleName] (GH-41 Decision 15). A backup
/// copies the files, so it reads from the server only the articles that
/// changed since the last backup (GH41-AC44).
///
/// `index.json` holds the key, the source, the size, and the SHA-256 of
/// each file.
final class ArticleMirror {
  ArticleMirror(this.folder);

  final Directory folder;

  File get _index => File('${folder.path}/index.json');

  File _file(String name) => File('${folder.path}/$name.md');

  /// The entries of the mirror, by key.
  Map<String, ({String source, FileDigest digest})> _read() {
    if (!_index.existsSync()) return {};
    try {
      final json = jsonDecode(_index.readAsStringSync());
      if (json is! Map<String, Object?>) return {};
      return {
        for (final MapEntry(:key, :value) in json.entries)
          if (value case {
            'source': final String source,
            'bytes': final int bytes,
            'sha256': final String sha256,
          })
            key: (source: source, digest: (bytes: bytes, sha256: sha256)),
      };
    } on FormatException {
      return {};
    }
  }

  /// Makes the mirror equal to the articles of [store]: it reads the
  /// hashes, gets the new and changed articles in batches, and deletes
  /// the files of keys that are gone. A file that is missing or has
  /// another size is read again.
  ///
  /// Throws [ArticlesUnsupported] or the error of a call. The files of
  /// earlier batches stay, so a second update goes on.
  Future<MirrorUpdate> update(ArticleStore store) async {
    await folder.create(recursive: true);
    final hashes = await readAllArticleHashes(store);
    final entries = _read();
    var removed = 0;
    for (final key in entries.keys.toList()) {
      if (!hashes.containsKey(key)) {
        entries.remove(key);
        final file = _file(articleName(key));
        if (file.existsSync()) file.deleteSync();
        removed++;
      }
    }
    final changed = [
      for (final hash in hashes.values)
        if (!_current(entries[hash.normalizedUrl], hash)) hash.normalizedUrl,
    ];
    var read = 0;
    try {
      for (var i = 0; i < changed.length; i += ArticleStore.maxBatch) {
        final keys = changed.sublist(
          i,
          i + ArticleStore.maxBatch > changed.length
              ? changed.length
              : i + ArticleStore.maxBatch,
        );
        for (final article in await store.readArticles(keys)) {
          final bytes = utf8.encode(article.markdown);
          final file = _file(articleName(article.normalizedUrl));
          final partial = File('${file.path}.partial');
          await partial.writeAsBytes(bytes, flush: true);
          await partial.rename(file.path);
          entries[article.normalizedUrl] = (
            source: article.source,
            digest: digestOf(bytes),
          );
          read++;
        }
      }
    } finally {
      await _write(entries);
    }
    return MirrorUpdate(read: read, removed: removed, count: entries.length);
  }

  /// Whether the mirror has the text of [hash], with its size.
  bool _current(({String source, FileDigest digest})? entry, ArticleHash hash) {
    if (entry == null || entry.digest.sha256 != hash.sha256) return false;
    final file = _file(articleName(hash.normalizedUrl));
    return file.existsSync() && file.lengthSync() == entry.digest.bytes;
  }

  Future<void> _write(
    Map<String, ({String source, FileDigest digest})> entries,
  ) async {
    final partial = File('${_index.path}.partial');
    await partial.writeAsString(
      jsonEncode({
        for (final MapEntry(:key, :value) in entries.entries)
          key: {
            'source': value.source,
            'bytes': value.digest.bytes,
            'sha256': value.digest.sha256,
          },
      }),
      flush: true,
    );
    await partial.rename(_index.path);
  }

  /// The articles of the mirror, for [buildBackup].
  List<BackupArticle> articles() => [
    for (final MapEntry(:key, :value) in _read().entries)
      if (_file(articleName(key)).existsSync())
        BackupArticle.file(
          normalizedUrl: key,
          source: value.source,
          path: _file(articleName(key)).path,
          digest: value.digest,
        ),
  ];
}
