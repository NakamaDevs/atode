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
    this.displayName = '',
  });

  final String id;
  final String login;

  /// The name of a passkey account (GH-53). Empty for a GitHub account.
  final String displayName;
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

/// An invite as the admin site shows it (GH53-AC12). It never holds the
/// code.
class Invite {
  const Invite({
    required this.id,
    required this.note,
    required this.accountId,
    required this.createdAt,
    required this.expiresAt,
    required this.state,
  });

  final String id;
  final String note;

  /// The account of a recovery invite, or null for a new person.
  final String? accountId;
  final DateTime createdAt;
  final DateTime expiresAt;

  /// `open`, `used`, `canceled`, or `expired`.
  final String state;
}

/// A new invite and its link. The server shows the link one time.
class NewInviteLink {
  const NewInviteLink(this.invite, this.link);

  final Invite invite;
  final String link;
}

/// The invite routes of the admin site (GH53-AC12, AC13).
abstract interface class InviteApi {
  Future<List<Invite>> listInvites();

  /// Makes an invite with [note]. With [accountId] it is a recovery
  /// invite: it adds one passkey to that account.
  Future<NewInviteLink> createInvite(String note, {String? accountId});
  Future<Invite> cancelInvite(String id);
}

/// Sends one POST with the JSON text [body] to the admin origin.
/// main.dart gives one that uses the browser's `fetch`.
typedef SendJson = Future<({int status, String body})> Function(
  String path,
  String body,
);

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
class HttpAdminApi implements AdminApi, InviteApi {
  HttpAdminApi(this._send, {SendJson? sendJson})
    : _sendJson = sendJson; // ignore: prefer_initializing_formals

  final Transport _send;
  final SendJson? _sendJson;

  @override
  Future<List<Invite>> listInvites() async => [
    for (final row in (await _get('/admin/api/invites'))['invites']! as List)
      _inviteOf(row as Map<String, Object?>),
  ];

  @override
  Future<NewInviteLink> createInvite(String note, {String? accountId}) async {
    final send = _sendJson;
    if (send == null) throw const AdminApiError(0);
    final body = _read(
      await send(
        '/admin/api/invites',
        jsonEncode({'note': note, 'accountId': ?accountId}),
      ),
    );
    return NewInviteLink(
      _inviteOf(body['invite']! as Map<String, Object?>),
      body['link']! as String,
    );
  }

  @override
  Future<Invite> cancelInvite(String id) async {
    final answer = await _send('POST', '/admin/api/invites/$id/cancel');
    // 409: the invite was used or canceled before. The answer holds it as
    // it is now.
    final body = answer.status == 409
        ? jsonDecode(answer.body) as Map<String, Object?>
        : _read(answer);
    return _inviteOf(body['invite']! as Map<String, Object?>);
  }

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

  Future<Map<String, Object?>> _call(String method, String path) async =>
      _read(await _send(method, path));

  Map<String, Object?> _read(({int status, String body}) answer) {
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
  displayName: (row['displayName'] as String?) ?? '',
  createdAt: DateTime.parse(row['createdAt']! as String),
  links: row['links']! as int,
  clients: row['clients']! as int,
);

Invite _inviteOf(Map<String, Object?> row) => Invite(
  id: row['id']! as String,
  note: (row['note'] as String?) ?? '',
  accountId: row['accountId'] as String?,
  createdAt: DateTime.parse(row['createdAt']! as String),
  expiresAt: DateTime.parse(row['expiresAt']! as String),
  state: row['state']! as String,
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
