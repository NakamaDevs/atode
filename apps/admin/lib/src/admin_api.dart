import 'dart:convert';

/// The admin session is missing or ended: the server answered 401
/// (GH13-AC6).
class SignedOut implements Exception {
  const SignedOut();
}

/// The GitHub id of the session is not on the admin list: the server
/// answered 403 (GH13-AC7).
class NotAdmin implements Exception {
  const NotAdmin();
}

/// Any other answer that is not 200.
class AdminApiError implements Exception {
  const AdminApiError(this.status);

  final int status;

  @override
  String toString() => 'AdminApiError: HTTP $status';
}

/// One row of the account list (GH13-AC10).
class AccountSummary {
  const AccountSummary({
    required this.id,
    required this.login,
    required this.createdAt,
    required this.links,
    required this.clients,
  });

  final String id;
  final String login;
  final DateTime createdAt;

  /// Links that are not deleted.
  final int links;

  /// Clients that are not revoked.
  final int clients;
}

/// One page of the account list, and the cursor of the next page or null
/// (GH13-AC13).
class AccountPage {
  const AccountPage(this.accounts, this.cursor);

  final List<AccountSummary> accounts;
  final String? cursor;
}

/// A client of an account (GH13-AC11). It never holds a token.
class AdminClient {
  const AdminClient({
    required this.id,
    required this.label,
    required this.createdAt,
    required this.lastUsedAt,
    required this.revokedAt,
  });

  final String id;
  final String label;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;
}

/// The admin routes that the app calls. The browser sends the admin session
/// cookie, so no call holds a token.
abstract interface class AdminApi {
  Future<String> me();
  Future<AccountPage> accounts({String? cursor});
  Future<List<AdminClient>> clients(String accountId);
  Future<AdminClient> revoke(String clientId);
}

/// Sends one request to the admin origin and returns the status and body.
/// main.dart gives one that uses the browser's `fetch`.
typedef Transport = Future<({int status, String body})> Function(
  String method,
  String path,
);

/// [AdminApi] over JSON. A 401 becomes [SignedOut], a 403 [NotAdmin], and
/// any other answer that is not 200 [AdminApiError].
class HttpAdminApi implements AdminApi {
  HttpAdminApi(this._send);

  final Transport _send;

  @override
  Future<String> me() async =>
      (await _get('/admin/api/me'))['githubLogin'] as String;

  @override
  Future<AccountPage> accounts({String? cursor}) async {
    final query = cursor == null
        ? ''
        : '?cursor=${Uri.encodeQueryComponent(cursor)}';
    final body = await _get('/admin/api/accounts$query');
    return AccountPage([
      for (final row in body['accounts'] as List)
        _accountOf(row as Map<String, Object?>),
    ], body['cursor'] as String?);
  }

  @override
  Future<List<AdminClient>> clients(String accountId) async {
    final body = await _get('/admin/api/accounts/$accountId/clients');
    return [
      for (final row in body['clients'] as List)
        _clientOf(row as Map<String, Object?>),
    ];
  }

  @override
  Future<AdminClient> revoke(String clientId) async {
    final body = await _call('POST', '/admin/api/clients/$clientId/revoke');
    return _clientOf(body['client'] as Map<String, Object?>);
  }

  Future<Map<String, Object?>> _get(String path) => _call('GET', path);

  Future<Map<String, Object?>> _call(String method, String path) async {
    final answer = await _send(method, path);
    switch (answer.status) {
      case 200:
        return jsonDecode(answer.body) as Map<String, Object?>;
      case 401:
        throw const SignedOut();
      case 403:
        throw const NotAdmin();
      default:
        throw AdminApiError(answer.status);
    }
  }
}

AccountSummary _accountOf(Map<String, Object?> row) => AccountSummary(
  id: row['id']! as String,
  login: (row['githubLogin'] as String?) ?? '',
  createdAt: DateTime.parse(row['createdAt']! as String),
  links: row['links']! as int,
  clients: row['clients']! as int,
);

AdminClient _clientOf(Map<String, Object?> row) => AdminClient(
  id: row['id']! as String,
  label: row['label']! as String,
  createdAt: DateTime.parse(row['createdAt']! as String),
  lastUsedAt: _time(row['lastUsedAt']),
  revokedAt: _time(row['revokedAt']),
);

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
