import 'package:atode_client/atode_client.dart';

/// The session ended: the server answered 401 (M10-AC13).
class SessionEnded implements Exception {
  const SessionEnded();
}

/// The server refused a call and said why, for example an empty label.
class ApiRefused implements Exception {
  const ApiRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The calls of the account endpoint that the web app makes. The browser
/// sends the session cookie, so no call holds a token.
abstract interface class AccountApi {
  Future<String> me();
  Future<List<LinkData>> recentLinks(int limit);

  /// One page of the archived links, newest archive first (GH69-AC18).
  /// A null [cursor] reads the first page.
  Future<LinkPage> archivedPage(String? cursor, int limit);
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls);

  /// One page of the links that match [query], with the search of
  /// `link.find` (GH99-AC1). A null [cursor] reads the first page.
  Future<LinkStatePage> findLinks(LinkQuery query, int limit, {String? cursor});

  /// The sessions, newest first, at most [limit] (GH-109).
  Future<List<LinkSession>> listSessions(int limit);

  /// Gives the session [tag] the name [name]. Returns its number of links.
  Future<int> renameSession(String tag, String name);

  /// Removes the session [tag]. The links stay. Returns their number.
  Future<int> removeSession(String tag);
  Future<List<ClientInfo>> listClients();
  Future<NewClientToken> createClient(String label);
  Future<NewClientToken> rotateToken(UuidValue clientId);
  Future<void> revokeClient(UuidValue clientId);

  /// The last backup report of each device (GH71-AC14).
  Future<List<BackupReportInfo>> listBackupReports();
}

/// [AccountApi] over the generated client. It turns a 401 into
/// [SessionEnded], and a refusal from the server into [ApiRefused].
class ServerAccountApi implements AccountApi {
  ServerAccountApi(this._client);

  final Client _client;

  @override
  Future<String> me() => _call(() async {
    final me = await _client.account.me();
    // A passkey account has a display name and no GitHub login (GH-53).
    return me.displayName.isNotEmpty ? me.displayName : me.githubLogin;
  });

  @override
  Future<List<LinkData>> recentLinks(int limit) =>
      _call(() => _client.account.recentLinks(limit));

  @override
  Future<LinkPage> archivedPage(String? cursor, int limit) =>
      _call(() => _client.account.archivedPage(cursor, limit));

  @override
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) =>
      _call(() => _client.account.deleteArchivedLinks(normalizedUrls));

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) => _call(() => _client.account.findLinks(query, limit, cursor: cursor));

  @override
  Future<List<LinkSession>> listSessions(int limit) =>
      _call(() => _client.account.listSessions(limit));

  @override
  Future<int> renameSession(String tag, String name) =>
      _call(() => _client.account.renameSession(tag, name));

  @override
  Future<int> removeSession(String tag) =>
      _call(() => _client.account.removeSession(tag));

  @override
  Future<List<ClientInfo>> listClients() =>
      _call(() => _client.account.listClients());

  @override
  Future<NewClientToken> createClient(String label) =>
      _call(() => _client.account.createClient(label));

  @override
  Future<NewClientToken> rotateToken(UuidValue clientId) =>
      _call(() => _client.account.rotateToken(clientId));

  @override
  Future<void> revokeClient(UuidValue clientId) =>
      _call(() => _client.account.revokeClient(clientId));

  @override
  Future<List<BackupReportInfo>> listBackupReports() =>
      _call(() => _client.account.listBackupReports());

  Future<T> _call<T>(Future<T> Function() body) => callServer(body);
}

/// Runs one server call. A 401 becomes [SessionEnded], and a refusal
/// from the server becomes [ApiRefused] with the server's message
/// (M10-AC11, M10-AC13). Any other failure stays as it is.
Future<T> callServer<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on InvalidClientRequest catch (e) {
    throw ApiRefused(e.message);
  } on InvalidListRequest catch (e) {
    throw ApiRefused(e.message);
  } on InvalidUpdateRequest catch (e) {
    throw ApiRefused(e.message);
  } on InvalidPasskeyRequest catch (e) {
    throw ApiRefused(e.message);
  } on ServerpodClientHttpException catch (e) {
    if (e.statusCode == 401) throw const SessionEnded();
    rethrow;
  }
}
