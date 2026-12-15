import 'dart:convert';

import 'package:atode_core/atode_core.dart' show customAttributesNamespace;
import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import '../links/postgres_link_store.dart';

/// Reads and writes the article text of the links of the token's account
/// (GH-41 step 3, Decision 11). Every call needs an API token. An article
/// write changes no link row, so it is not in the sync feed (Decision 10).
class ArticleEndpoint extends Endpoint {
  @override
  bool get requireLogin => true;

  /// The most writes one [put] call takes, and the most keys of [readMany].
  static const maxBatch = 50;

  /// The most bytes of UTF-8 Markdown of one article, and of one [put].
  static const maxBytes = 1024 * 1024;

  /// The highest `limit` of [digests].
  static const maxDigests = 1000;

  /// The article of the live link [normalizedUrl], or null.
  Future<ArticleData?> read(Session session, String normalizedUrl) async =>
      (await _readAll(session, [normalizedUrl])).singleOrNull;

  /// The articles of the live links [normalizedUrls] that have one, in
  /// request order. Throws [InvalidArticleRequest] for more than
  /// [maxBatch] keys.
  Future<List<ArticleData>> readMany(
    Session session,
    List<String> normalizedUrls,
  ) async {
    if (normalizedUrls.length > maxBatch) {
      throw InvalidArticleRequest(
        message:
            'readMany takes at most $maxBatch keys, '
            'not ${normalizedUrls.length}.',
      );
    }
    return _readAll(session, normalizedUrls);
  }

  /// The digests of the articles of live links after the key [after]
  /// (empty for the start), sorted by the key, at most [limit].
  Future<ArticleDigestPage> digests(
    Session session,
    String after,
    int limit,
  ) async {
    if (limit < 1 || limit > maxDigests) {
      throw InvalidArticleRequest(
        message: 'The limit must be 1 to $maxDigests, not $limit.',
      );
    }
    final result = await session.db.unsafeQuery(
      'SELECT l."normalizedUrl", a."sha256", a."bytes" '
      'FROM article a JOIN link l ON l."id" = a."linkId" '
      'WHERE l."accountId" = @account AND l."deletedAt" IS NULL '
      'AND l."normalizedUrl" > @after '
      'ORDER BY l."normalizedUrl" LIMIT @limit',
      parameters: QueryParameters.named({
        'account': _accountId(session).uuid,
        'after': after,
        'limit': limit + 1,
      }),
    );
    final digests = [
      for (final row in result.take(limit))
        ArticleDigest(
          normalizedUrl: row[0]! as String,
          sha256: row[1]! as String,
          bytes: row[2]! as int,
        ),
    ];
    return ArticleDigestPage(digests: digests, hasMore: result.length > limit);
  }

  /// Stores each article of [updates], and returns one result for each,
  /// in request order (GH41-AC27). With [onlyIfMissing], a link that has
  /// an article keeps it (GH41-AC35).
  ///
  /// Throws [InvalidArticleRequest], and stores nothing, when a limit of
  /// Decision 12 is broken (GH41-AC32).
  Future<List<ArticleResult>> put(
    Session session,
    List<ArticleUpdate> updates,
    bool onlyIfMissing,
  ) async {
    final checked = _check(updates);
    final accountId = _accountId(session);
    return PostgresLinkStore.writeLocked(session, (transaction) async {
      final results = <ArticleResult>[];
      for (final (update, bytes) in checked) {
        final link = await LinkRow.db.findFirstRow(
          session,
          where: (t) =>
              t.accountId.equals(accountId) &
              t.normalizedUrl.equals(update.normalizedUrl) &
              t.deletedAt.equals(null),
          transaction: transaction,
        );
        if (link == null) {
          results.add(ArticleResult.notFound);
          continue;
        }
        final digest = sha256.convert(bytes).toString();
        final stored = await ArticleRow.db.findFirstRow(
          session,
          where: (t) => t.linkId.equals(link.id!),
          transaction: transaction,
        );
        if (stored != null && onlyIfMissing) {
          results.add(ArticleResult.kept);
        } else if (stored != null &&
            stored.sha256 == digest &&
            stored.source == update.source) {
          results.add(ArticleResult.unchanged);
        } else {
          final row = ArticleRow(
            id: stored?.id,
            linkId: link.id!,
            markdown: update.markdown,
            source: update.source,
            sha256: digest,
            bytes: bytes.length,
            updatedAt: DateTime.now().toUtc(),
          );
          if (stored == null) {
            await ArticleRow.db.insertRow(
              session,
              row,
              transaction: transaction,
            );
          } else {
            await ArticleRow.db.updateRow(
              session,
              row,
              transaction: transaction,
            );
          }
          results.add(ArticleResult.stored);
        }
      }
      return results;
    });
  }

  static List<(ArticleUpdate, List<int>)> _check(List<ArticleUpdate> updates) {
    if (updates.length > maxBatch) {
      throw InvalidArticleRequest(
        message:
            'A put takes at most $maxBatch articles, not ${updates.length}.',
      );
    }
    var total = 0;
    final checked = <(ArticleUpdate, List<int>)>[];
    for (final (index, update) in updates.indexed) {
      if (!customAttributesNamespace.hasMatch(update.source)) {
        throw InvalidArticleRequest(
          message: 'Article $index: the source is not a namespace name.',
        );
      }
      if (update.normalizedUrl.isEmpty) {
        throw InvalidArticleRequest(message: 'Article $index: no key.');
      }
      if (update.markdown.contains('\u0000')) {
        throw InvalidArticleRequest(message: 'Article $index: it has a NUL.');
      }
      final List<int> bytes;
      try {
        // A lone surrogate is not valid UTF-8.
        bytes = const Utf8Encoder().convert(update.markdown);
        utf8.decode(bytes);
      } on FormatException {
        throw InvalidArticleRequest(
          message: 'Article $index: it is not valid UTF-8.',
        );
      }
      if (bytes.length > maxBytes) {
        throw InvalidArticleRequest(
          message:
              'Article $index has ${bytes.length} bytes, more than $maxBytes.',
        );
      }
      total += bytes.length;
      if (total > maxBytes) {
        throw InvalidArticleRequest(
          message: 'A put takes at most $maxBytes bytes of Markdown in all.',
        );
      }
      checked.add((update, bytes));
    }
    return checked;
  }

  Future<List<ArticleData>> _readAll(
    Session session,
    List<String> normalizedUrls,
  ) async {
    if (normalizedUrls.isEmpty) return const [];
    final links = await LinkRow.db.find(
      session,
      where: (t) =>
          t.accountId.equals(_accountId(session)) &
          t.normalizedUrl.inSet(normalizedUrls.toSet()) &
          t.deletedAt.equals(null),
    );
    if (links.isEmpty) return const [];
    final keyOf = {for (final link in links) link.id!: link.normalizedUrl};
    final articles = await ArticleRow.db.find(
      session,
      where: (t) => t.linkId.inSet(keyOf.keys.toSet()),
    );
    final byKey = {
      for (final article in articles)
        keyOf[article.linkId]!: ArticleData(
          normalizedUrl: keyOf[article.linkId]!,
          markdown: article.markdown,
          source: article.source,
          sha256: article.sha256,
          bytes: article.bytes,
          updatedAt: article.updatedAt,
        ),
    };
    return [
      for (final key in normalizedUrls)
        if (byKey[key] case final article?) article,
    ];
  }

  static UuidValue _accountId(Session session) =>
      UuidValue.withValidation(session.authenticated!.userIdentifier);
}
