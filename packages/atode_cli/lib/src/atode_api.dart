import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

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

  /// Releases the connection.
  void close();
}

/// Opens an [AtodeApi] for a server URL and a token. Tests pass a fake.
///
/// This is the seam for #27: an AuthKit sign-in gives another function,
/// which refreshes its access token.
typedef OpenApi = AtodeApi Function(String serverUrl, String token);

/// The [AtodeApi] on the Serverpod client, with the token as a bearer
/// token. A long sync is paced by [CallPacer] (GH38-AC9).
AtodeApi openServerpodApi(String serverUrl, String token) =>
    _ServerpodApi(serverUrl, token);

final class _ServerpodApi implements AtodeApi {
  _ServerpodApi(String serverUrl, String token)
    : _client = Client(
        serverUrl,
        connectionTimeout: const Duration(seconds: 30),
      )..authKeyProvider = ApiTokenAuth(token);

  final Client _client;

  @override
  late final SyncBackend backend = ServerpodSyncBackend(
    _client.link,
    pacer: CallPacer(),
  );

  @override
  Future<void> check() => _client.link.list(null, 1);

  @override
  Future<List<bool>> saveLinks(List<Link> links) async => [
    for (final outcome in await _client.link.save([
      for (final link in links) link.toData(),
    ]))
      outcome.created,
  ];

  @override
  void close() => _client.close();
}
