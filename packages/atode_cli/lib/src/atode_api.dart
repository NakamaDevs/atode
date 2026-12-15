import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'version.dart';

/// One connection to an Atode server, with the credentials of one profile.
abstract interface class AtodeApi {
  /// The sync calls of the server.
  SyncBackend get backend;

  /// Checks the credentials with one small call, as the Chrome extension
  /// does. The `account` endpoint of the server takes the cookie of the web
  /// app only, so a token cannot ask for the name of its account.
  ///
  /// Throws `ServerpodClientException` with status 401 when the server
  /// refuses them.
  Future<void> check();

  /// Saves at most 100 [links] with the `save` call, and returns for each
  /// one, in order, whether the server stored it as a new link. The server
  /// does not change a link that the account already holds.
  ///
  /// This call has no pacing and no retry: the import has its own. Throws
  /// what the Serverpod client throws: `InvalidSaveRequest`,
  /// `LinkQuotaExceeded`, or `ServerpodClientException`.
  Future<List<bool>> saveLinks(List<Link> links);

  /// Replaces [namespace] in the `customAttributes` of at most 100 links
  /// with the `putAttributes` call (GH-41), and returns one result for
  /// each write, in order. No pacing and no retry, like [saveLinks].
  /// Throws `InvalidAttributesRequest` or `ServerpodClientException`.
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  );

  /// Stores the article text of at most 50 links, at most 1 MiB in all,
  /// with the source [source] (GH-41 step 3), and returns one result for
  /// each write, in order. No pacing and no retry, like [saveLinks].
  /// Throws `InvalidArticleRequest` or `ServerpodClientException`.
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  );

  /// The Markdown article text of the live link [normalizedUrl], or null
  /// when the link has no article (GH-41 Decision 11, GH-73 step 3).
  /// Throws `ServerpodClientException`. A server with no `article`
  /// endpoint, such as 0.14.0, answers with HTTP 404.
  Future<String?> readArticle(String normalizedUrl);

  /// Sends the report of one backup of this device (GH71-AC15). Throws
  /// `InvalidBackupReport` or `ServerpodClientException`.
  Future<void> reportBackup(BackupReportData report);

  /// Releases the connection.
  void close();
}

/// One write of [AtodeApi.putAttributes]: the key of a link and the new
/// value of the namespace.
typedef AttributesWrite = ({String normalizedUrl, Map<String, Object?> value});

/// One write of [AtodeApi.putArticles]: the key of a link and its article
/// text as Markdown (GH-41 step 3).
typedef ArticleWrite = ({String normalizedUrl, String markdown});

/// Opens an [AtodeApi] for a server URL and the credentials of a profile.
/// Tests pass a fake.
typedef OpenApi = AtodeApi Function(
  String serverUrl,
  CredentialStore credentials,
);

/// The [AtodeApi] on the Serverpod client. [DeviceAuth] sends the access
/// token of the device session, and trades and refreshes it (GH-54). A
/// long sync is paced by [CallPacer] (GH38-AC9).
///
/// Each pull sends [build], which is the build of the CLI when a program
/// gives none (GH77-AC27). A server with a minimum client version refuses
/// a pull with no build.
AtodeApi openServerpodApi(
  String serverUrl,
  CredentialStore credentials, {
  String build = 'cli/$atodeVersion',
}) => _ServerpodApi(serverUrl, credentials, build);

final class _ServerpodApi implements AtodeApi {
  _ServerpodApi(String serverUrl, CredentialStore credentials, this._build)
    : _client =
          Client(serverUrl, connectionTimeout: const Duration(seconds: 30))
            ..authKeyProvider = DeviceAuth(
              store: credentials,
              open: () => openDeviceCalls(serverUrl),
            );

  final Client _client;
  final String _build;

  @override
  late final SyncBackend backend = ServerpodSyncBackend(
    _client.link,
    pacer: CallPacer(),
    build: _build,
  );

  @override
  Future<void> check() => _client.link.list(null, 1, build: _build);

  @override
  Future<List<bool>> saveLinks(List<Link> links) async => [
    for (final outcome in await _client.link.save([
      for (final link in links) link.toData(),
    ]))
      outcome.created,
  ];

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) => _client.link.putAttributes([
    for (final write in writes)
      AttributesUpdate(
        normalizedUrl: write.normalizedUrl,
        namespace: namespace,
        value: jsonEncode(write.value),
      ),
  ]);

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) => _client.article.put([
    for (final write in writes)
      ArticleUpdate(
        normalizedUrl: write.normalizedUrl,
        markdown: write.markdown,
        source: source,
      ),
  ], false);

  @override
  Future<String?> readArticle(String normalizedUrl) async =>
      (await _client.article.read(normalizedUrl))?.markdown;

  @override
  Future<void> reportBackup(BackupReportData report) =>
      _client.backup.report(report);

  @override
  void close() => _client.close();
}
