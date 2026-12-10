import 'package:serverpod/serverpod.dart';

import '../auth/github_sign_in.dart' show sessionCookie;
import '../auth/public_origin.dart';
import '../generated/protocol.dart';
import '../links/link_endpoint.dart' show LinkEndpoint;
import '../links/link_mapping.dart';
import '../links/postgres_link_store.dart';
import 'accounts.dart';
import 'web_sessions.dart';

/// The web app's view of the signed-in account (M8-AC13 to AC16).
///
/// It reads the `atode_session` cookie, not a bearer token, so the web app
/// never holds a token in JavaScript. Every call also needs an `Origin`
/// header equal to the server's public origin.
class AccountEndpoint extends Endpoint {
  /// The cookie decides, not the authentication handler.
  @override
  bool get requireLogin => false;

  /// The GitHub login of the signed-in account.
  Future<AccountInfo> me(Session session) async {
    final account = await AccountRow.db.findById(
      session,
      await _accountId(session),
    );
    return AccountInfo(githubLogin: account?.githubLogin ?? '');
  }

  /// The newest links of the account, archived ones included, newest
  /// `savedAt` first, at most [limit] (M10-AC6).
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  Future<List<LinkData>> recentLinks(Session session, int limit) async {
    final accountId = await _accountId(session);
    if (limit < 1 || limit > LinkEndpoint.maxListLimit) {
      throw InvalidListRequest(
        message:
            'The limit must be between 1 and ${LinkEndpoint.maxListLimit}, '
            'not $limit.',
      );
    }
    final links = await PostgresLinkStore.listOf(
      session,
      accountId: accountId,
      includeArchived: true,
      limit: limit,
    );
    return [for (final link in links) link.toData()];
  }

  /// The account's clients, oldest first. Never a token or a hash.
  Future<List<ClientInfo>> listClients(Session session) async {
    final accountId = await _accountId(session);
    final clients = await ClientRow.db.find(
      session,
      where: (t) => t.accountId.equals(accountId),
      orderBy: (t) => t.createdAt,
    );
    if (clients.isEmpty) return const [];
    final lastUsed = await session.db.unsafeQuery(
      'SELECT "clientId"::text, max("lastUsedAt") FROM ('
      'SELECT "clientId", "lastUsedAt" FROM api_token UNION ALL '
      'SELECT "clientId", "lastUsedAt" FROM device_session) used '
      'WHERE "clientId" = ANY(@ids) GROUP BY "clientId"',
      parameters: QueryParameters.named({
        'ids': [for (final c in clients) c.id!.uuid],
      }),
    );
    final byClient = {
      for (final row in lastUsed) row[0]! as String: row[1] as DateTime?,
    };
    return [
      for (final c in clients) _info(c, lastUsedAt: byClient[c.id!.uuid]),
    ];
  }

  /// Creates a client with [label] and returns its token, once.
  Future<NewClientToken> createClient(Session session, String label) async {
    final accountId = await _accountId(session);
    try {
      final created = await Accounts(session).createClient(accountId, label);
      return NewClientToken(
        client: _info(created.client),
        token: created.token,
      );
    } on ArgumentError {
      throw InvalidClientRequest(
        message: 'A label needs 1 to ${Accounts.maxLabelLength} characters.',
      );
    }
  }

  /// Revokes every token of the client [clientId] and returns a new one,
  /// once.
  Future<NewClientToken> rotateToken(
    Session session,
    UuidValue clientId,
  ) async {
    final accountId = await _accountId(session);
    try {
      final rotated = await Accounts(session).rotateToken(accountId, clientId);
      return NewClientToken(
        client: _info(rotated.client),
        token: rotated.token,
      );
    } on ClientNotFoundException {
      throw InvalidClientRequest(message: 'Client not found.');
    } on ClientRevokedException {
      throw InvalidClientRequest(message: 'The client is revoked.');
    }
  }

  /// Revokes the client [clientId] and all its tokens.
  Future<void> revokeClient(Session session, UuidValue clientId) async {
    final accountId = await _accountId(session);
    try {
      await Accounts(session).revokeClient(accountId, clientId);
    } on ClientNotFoundException {
      throw InvalidClientRequest(message: 'Client not found.');
    }
  }

  /// Ends this session.
  Future<void> signOut(Session session) async {
    await _accountId(session);
    await WebSessions(session).delete(_cookie(session)!);
  }
}

ClientInfo _info(ClientRow client, {DateTime? lastUsedAt}) => ClientInfo(
  id: client.id!,
  label: client.label,
  createdAt: client.createdAt,
  lastUsedAt: lastUsedAt,
  revokedAt: client.revokedAt,
);

String? _cookie(Session session) => session.request?.headers.cookie?.cookies
    .where((c) => c.name == sessionCookie)
    .firstOrNull
    ?.value;

/// The account of the session cookie. Throws [NotAuthorizedException]
/// (401) when the cookie or the `Origin` header is missing or wrong.
Future<UuidValue> _accountId(Session session) async {
  final request = session.request;
  final origin = request?.headers['origin']?.firstOrNull;
  final expected = publicOrigin(Serverpod.instance).toString();
  final value = _cookie(session);
  final row = origin == expected && value != null && value.isNotEmpty
      ? await WebSessions(session).find(value)
      : null;
  if (row == null) {
    throw NotAuthorizedException(
      reason: AuthenticationFailureReason.unauthenticated,
    );
  }
  return row.accountId;
}
