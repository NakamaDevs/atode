import 'package:atode_client/atode_client.dart'
    show
        ArticleResult,
        AttributesResult,
        InvalidArticleRequest,
        InvalidAttributesRequest,
        InvalidSaveRequest,
        LinkQuotaExceeded,
        ServerpodClientException,
        ServerpodClientHttpException;
import 'package:atode_core/atode_core.dart';

import '../../atode_api.dart';

export '../../atode_api.dart' show ArticleWrite, AttributesWrite;

/// Where the import sends links. Today it is the `save` call of the
/// server; if the server gets a call made for imports (#38), only the
/// class behind this interface changes.
abstract interface class ImportSink {
  /// Sends at most 100 [links] and returns, for each one in order, whether
  /// the server stored it as a new link. False means that the account
  /// already holds a link with that normalized URL; the server leaves that
  /// link as it is.
  ///
  /// Throws a [SinkException].
  Future<List<bool>> saveBatch(List<Link> links);

  /// Replaces [namespace] in the `customAttributes` of at most 100 links
  /// (GH-41). It never changes the link fields or another namespace.
  ///
  /// Throws a [SinkException]; [SinkRefusedBatch] when the server refuses
  /// a value.
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  );

  /// Stores the article text of at most 50 links, at most 1 MiB of
  /// Markdown in all, with the source [source] (GH-41 step 3).
  ///
  /// Throws a [SinkException]; [SinkRefusedBatch] when the server refuses
  /// an article.
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  );
}

/// A batch did not reach the account.
sealed class SinkException implements Exception {
  const SinkException();
}

/// The server answered `429`: too many requests (GH39-AC19).
final class SinkRateLimited extends SinkException {
  const SinkRateLimited();
}

/// The network failed, or the server answered with a `5xx` status
/// (GH39-AC20). [reason] holds no value from a link.
final class SinkUnavailable extends SinkException {
  const SinkUnavailable(this.reason);

  final String reason;
}

/// The server refused the token (GH39-AC20).
final class SinkUnauthorized extends SinkException {
  const SinkUnauthorized();
}

/// The server refused the batch because of one of its links (GH39-AC22).
final class SinkRefusedBatch extends SinkException {
  const SinkRefusedBatch();
}

/// The batch would take the account above its link limit (GH39-AC24).
final class SinkQuotaExceeded extends SinkException {
  const SinkQuotaExceeded({required this.limit, required this.liveLinks});

  final int limit;

  /// The links of the account before the call.
  final int liveLinks;
}

/// The server gave an answer that the import cannot use. [reason] holds no
/// value from a link.
/// The server has no `article` endpoint: it is older than GH-41 step 3
/// and answered 404. The import goes on only with `--no-articles`.
final class SinkArticlesUnsupported extends SinkException {
  const SinkArticlesUnsupported();
}

final class SinkFailed extends SinkException {
  const SinkFailed(this.reason);

  final String reason;
}

/// The [ImportSink] on the `save` call of an [AtodeApi].
final class ServerImportSink implements ImportSink {
  const ServerImportSink(this._api);

  final AtodeApi _api;

  @override
  Future<List<bool>> saveBatch(List<Link> links) =>
      _call(() => _api.saveLinks(links));

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) => _call(() => _api.putAttributes(namespace, writes));

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) => _call(() async {
    try {
      return await _api.putArticles(source, writes);
    } on ServerpodClientHttpException catch (error) {
      // Server 0.14.0 and older answer an unknown endpoint with 404.
      if (error.statusCode == 404) throw const SinkArticlesUnsupported();
      rethrow;
    }
  });

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on LinkQuotaExceeded catch (error) {
      // By its type and its fields, never by its text.
      throw SinkQuotaExceeded(limit: error.limit, liveLinks: error.liveLinks);
    } on InvalidSaveRequest {
      throw const SinkRefusedBatch();
    } on InvalidAttributesRequest {
      throw const SinkRefusedBatch();
    } on InvalidArticleRequest {
      throw const SinkRefusedBatch();
    } on ServerpodClientException catch (error) {
      // An error with no HTTP answer has no status: the network failed.
      final status = error is ServerpodClientHttpException
          ? error.statusCode
          : -1;
      if (status == 401 || status == 403) throw const SinkUnauthorized();
      if (status == 429) throw const SinkRateLimited();
      if (status >= 500 || status < 0) {
        throw SinkUnavailable('the server answered with status $status');
      }
      throw SinkFailed('the server answered with status $status');
    } on SinkException {
      rethrow;
    } on Object catch (error) {
      // A socket error, a timeout, or a closed connection. Only the type
      // goes on: the text could hold part of the request.
      throw SinkUnavailable('the server did not answer (${error.runtimeType})');
    }
  }
}
