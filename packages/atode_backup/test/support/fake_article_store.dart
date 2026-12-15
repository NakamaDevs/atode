import 'dart:convert';

import 'package:atode_backup/atode_backup.dart';
import 'package:crypto/crypto.dart';

/// An article store in memory, as the server keeps it (GH-41 step 3).
final class FakeArticleStore implements ArticleStore {
  FakeArticleStore({this.live, this.unsupported = false});

  /// The texts, by key.
  final texts = <String, ArticleText>{};

  /// The keys of live links. Null means that every key is live.
  final Set<String>? live;

  /// Whether the store answers as a server with no article endpoint.
  final bool unsupported;

  /// The keys of each [readArticles] call.
  final reads = <List<String>>[];

  /// The size of each [putArticles] call.
  final puts = <int>[];

  void add(String key, String text, {String source = 'goodlinks'}) =>
      texts[key] = ArticleText(key, source, text);

  @override
  Future<ArticleHashPage> articleHashes(String after, int limit) async {
    if (unsupported) throw const ArticlesUnsupported();
    final keys = texts.keys.where((k) => k.compareTo(after) > 0).toList()
      ..sort();
    return ArticleHashPage([
      for (final key in keys.take(limit))
        ArticleHash(
          key,
          sha256.convert(utf8.encode(texts[key]!.markdown)).toString(),
          utf8.encode(texts[key]!.markdown).length,
        ),
    ], hasMore: keys.length > limit);
  }

  @override
  Future<List<ArticleText>> readArticles(List<String> normalizedUrls) async {
    if (unsupported) throw const ArticlesUnsupported();
    if (normalizedUrls.length > ArticleStore.maxBatch) {
      throw ArgumentError('more than ${ArticleStore.maxBatch} keys');
    }
    reads.add(normalizedUrls);
    return [for (final key in normalizedUrls) ?texts[key]];
  }

  @override
  Future<List<ArticlePutResult>> putArticles(
    List<ArticleText> articles, {
    required bool onlyIfMissing,
  }) async {
    if (unsupported) throw const ArticlesUnsupported();
    final bytes = articles.fold(
      0,
      (sum, a) => sum + utf8.encode(a.markdown).length,
    );
    if (articles.length > ArticleStore.maxBatch ||
        bytes > ArticleStore.maxBatchBytes) {
      throw ArgumentError('the batch is too large');
    }
    puts.add(articles.length);
    return [
      for (final article in articles)
        if (live != null && !live!.contains(article.normalizedUrl))
          ArticlePutResult.notFound
        else if (texts[article.normalizedUrl] case final kept?
            when onlyIfMissing)
          kept.markdown == article.markdown
              ? ArticlePutResult.unchanged
              : ArticlePutResult.kept
        else
          _store(article),
    ];
  }

  ArticlePutResult _store(ArticleText article) {
    final before = texts[article.normalizedUrl];
    texts[article.normalizedUrl] = article;
    return before?.markdown == article.markdown
        ? ArticlePutResult.unchanged
        : ArticlePutResult.stored;
  }
}
