/// The article store of the server, as a backup and a restore use it
/// (GH-41 step 3). A client gives an adapter for its server API, so this
/// package needs no server client.
library;

/// The article text of one link.
final class ArticleText {
  const ArticleText(this.normalizedUrl, this.source, this.markdown);

  final String normalizedUrl;
  final String source;
  final String markdown;
}

/// The size and the SHA-256 of the article of one link, with no text.
final class ArticleHash {
  const ArticleHash(this.normalizedUrl, this.sha256, this.bytes);

  final String normalizedUrl;
  final String sha256;
  final int bytes;
}

/// One page of [ArticleHash] values, in the order of the key.
final class ArticleHashPage {
  const ArticleHashPage(this.hashes, {required this.hasMore});

  final List<ArticleHash> hashes;
  final bool hasMore;
}

/// The result of one article write.
enum ArticlePutResult {
  /// The server stored the text.
  stored,

  /// The server had the same text.
  unchanged,

  /// The account has no live link with the key.
  notFound,

  /// The link had a text, and the write asked to keep it.
  kept,
}

/// The server has no article store: it answered 404, as a server before
/// GH-41 step 3 does.
final class ArticlesUnsupported implements Exception {
  const ArticlesUnsupported();

  @override
  String toString() => 'The server has no article store.';
}

/// The article endpoint of a server. Each method can throw
/// [ArticlesUnsupported], or the error of the call.
abstract interface class ArticleStore {
  /// The most items in one [readArticles] or [putArticles] call.
  static const maxBatch = 50;

  /// The most UTF-8 bytes of text in one [putArticles] call.
  static const maxBatchBytes = 1024 * 1024;

  /// The most hashes in one [articleHashes] page.
  static const maxPage = 1000;

  /// The hashes of the account's articles with a key after [after].
  Future<ArticleHashPage> articleHashes(String after, int limit);

  /// The texts of [normalizedUrls]. A key with no article is left out.
  Future<List<ArticleText>> readArticles(List<String> normalizedUrls);

  /// Writes [articles], one result for each. With [onlyIfMissing], a link
  /// that has a text keeps it.
  Future<List<ArticlePutResult>> putArticles(
    List<ArticleText> articles, {
    required bool onlyIfMissing,
  });
}

/// All hashes of the account, by key.
Future<Map<String, ArticleHash>> readAllArticleHashes(
  ArticleStore store,
) async {
  final all = <String, ArticleHash>{};
  var after = '';
  while (true) {
    final page = await store.articleHashes(after, ArticleStore.maxPage);
    for (final hash in page.hashes) {
      all[hash.normalizedUrl] = hash;
    }
    if (!page.hasMore || page.hashes.isEmpty) return all;
    after = page.hashes.last.normalizedUrl;
  }
}
