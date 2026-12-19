import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

import '../accounts/accounts.dart';
import '../accounts/device_sessions.dart';
import '../auth/token.dart';
import '../generated/protocol.dart';
import 'client_registry.dart';
import 'mcp_clients.dart';

/// How long a person has to sign in after the authorize request
/// (GH53-AC24).
const requestLifetime = Duration(minutes: 10);

/// How long the one-time code works (GH53-AC25).
const codeLifetime = Duration(seconds: 60);

/// The most pending requests of one client address (GH53-AC29).
const maxPendingRequests = 5;

/// The parameters of an authorize request that passed every check.
typedef AuthorizeRequest = ({
  ClientKind kind,
  String redirectUri,
  String state,
  String codeChallenge,
  String label,
  String? installationId,
});

/// A new pending request. The cookie value goes to the browser one time:
/// only its hash is stored.
typedef PendingRequest = ({AuthorizationRequestRow row, String cookie});

/// The answer of the token route for a code that was good. [mcp] is true
/// when the tokens are MCP tokens (GH-51).
typedef Exchanged = ({IssuedTokens tokens, String accountName, bool mcp});

/// Why the authorize request cannot go on. With [redirect] true the client
/// gets the error on its redirect URI. If not, the redirect URI is not
/// trusted, and the browser gets an error page.
final class AuthorizeRefused implements Exception {
  const AuthorizeRefused(this.error, {required this.redirect});

  /// An RFC 6749 error code, such as `invalid_request`.
  final String error;
  final bool redirect;
}

final _state = RegExp(r'^[\x20-\x7e]{1,512}$');
final _challenge = RegExp(r'^[A-Za-z0-9_-]{43}$');
final _installation = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

/// Checks the query of `GET /oauth/authorize` (GH53-AC19, AC20).
///
/// Throws [AuthorizeRefused].
AuthorizeRequest readAuthorize(
  ClientRegistry registry,
  Map<String, String> query, {
  String Function(ClientKind kind)? defaultLabel,
  String? appHost,
}) {
  final kind = registry.kind(query['client_id']);
  final redirectUri = query['redirect_uri'];
  if (kind == null || redirectUri == null) {
    throw const AuthorizeRefused('invalid_request', redirect: false);
  }
  if (!registry.allows(kind, redirectUri, appHost: appHost)) {
    throw const AuthorizeRefused('invalid_request', redirect: false);
  }
  final state = query['state'];
  final challenge = query['code_challenge'];
  final label = (query['label'] ?? '').trim();
  final installation = query['installation_id'];
  if (query['response_type'] != 'code') {
    throw const AuthorizeRefused('unsupported_response_type', redirect: true);
  }
  // A token of these clients is for no resource but the Atode endpoints
  // (GH51-AC15).
  if (query.containsKey('resource')) {
    throw const AuthorizeRefused('invalid_target', redirect: true);
  }
  if (state == null ||
      !_state.hasMatch(state) ||
      challenge == null ||
      !_challenge.hasMatch(challenge) ||
      query['code_challenge_method'] != 'S256' ||
      label.runes.length > Accounts.maxLabelLength ||
      label.runes.any((r) => r < 0x20 || r == 0x7f) ||
      (installation != null && !_installation.hasMatch(installation))) {
    throw const AuthorizeRefused('invalid_request', redirect: true);
  }
  return (
    kind: kind,
    redirectUri: redirectUri,
    state: state,
    codeChallenge: challenge,
    label: label.isEmpty ? (defaultLabel?.call(kind) ?? kind.name) : label,
    installationId: installation,
  );
}

/// Checks the query of `GET /oauth/authorize` for the MCP client [client]
/// (GH51-AC11, AC15). [resource] is the MCP resource of the server.
///
/// Throws [AuthorizeRefused].
AuthorizeRequest readMcpAuthorize(
  OauthClientRow client,
  Map<String, String> query, {
  required String resource,
}) {
  final redirectUri = query['redirect_uri'];
  if (redirectUri == null ||
      !redirectAllowed(client.redirectUris, redirectUri)) {
    throw const AuthorizeRefused('invalid_request', redirect: false);
  }
  if (query['response_type'] != 'code') {
    throw const AuthorizeRefused('unsupported_response_type', redirect: true);
  }
  final state = query['state'];
  final challenge = query['code_challenge'];
  if (state == null ||
      !_state.hasMatch(state) ||
      challenge == null ||
      !_challenge.hasMatch(challenge) ||
      query['code_challenge_method'] != 'S256') {
    throw const AuthorizeRefused('invalid_request', redirect: true);
  }
  final asked = query['resource'];
  if (asked != null && asked != resource) {
    throw const AuthorizeRefused('invalid_target', redirect: true);
  }
  if (!scopeAllowed(query['scope'])) {
    throw const AuthorizeRefused('invalid_scope', redirect: true);
  }
  return (
    kind: (id: client.clientId, redirect: RedirectKind.mcp, name: client.name),
    redirectUri: redirectUri,
    state: state,
    codeChallenge: challenge,
    label: client.name,
    installationId: null,
  );
}

/// The redirect of [redirectUri] with [parameters], the `state`, and the
/// issuer (RFC 9207).
Uri clientRedirect(
  String redirectUri, {
  required String? state,
  required Uri issuer,
  required Map<String, String> parameters,
}) => Uri.parse(redirectUri).replace(
  queryParameters: {...parameters, 'state': ?state, 'iss': issuer.origin},
);

/// The browser hand-off of native clients (GH-53): pending requests,
/// one-time codes, and the exchange for a device session.
class Handoff {
  Handoff(this._session, {Random? random})
    : _random = random ?? Random.secure();

  final Session _session;
  final Random _random;

  String _randomText() => base64Url
      .encode([for (var i = 0; i < 32; i++) _random.nextInt(256)])
      .replaceAll('=', '');

  /// Stores a pending request for [request] from the client address
  /// [address] (GH53-AC21).
  ///
  /// Returns null when the address has [maxPendingRequests] requests that
  /// still wait (GH53-AC29).
  ///
  /// [replaces] is the cookie of an earlier request of the same browser.
  /// That request ends, so a person who starts again does not reach the
  /// limit.
  Future<PendingRequest?> begin(
    AuthorizeRequest request, {
    required String address,
    String? replaces,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final addressHash = hashToken('address:$address');
    final cookie = _randomText();
    return _session.db.transaction((transaction) async {
      if (replaces != null && replaces.isNotEmpty) {
        await _session.db.unsafeExecute(
          'UPDATE authorization_request SET "closedAt" = @now '
          'WHERE "cookieHash" = @cookie AND "closedAt" IS NULL '
          'AND "codeHash" IS NULL',
          parameters: QueryParameters.named({
            'now': time,
            'cookie': hashToken(replaces),
          }),
          transaction: transaction,
        );
      }
      final pending = await AuthorizationRequestRow.db.count(
        _session,
        where: (t) =>
            t.addressHash.equals(addressHash) &
            t.closedAt.equals(null) &
            (t.createdAt > time.subtract(requestLifetime)),
        transaction: transaction,
      );
      if (pending >= maxPendingRequests) return null;
      final row = await AuthorizationRequestRow.db.insertRow(
        _session,
        AuthorizationRequestRow(
          cookieHash: hashToken(cookie),
          clientKind: request.kind.id,
          redirectUri: request.redirectUri,
          state: request.state,
          codeChallenge: request.codeChallenge,
          label: request.label,
          installationId: request.installationId,
          addressHash: addressHash,
          createdAt: time,
        ),
        transaction: transaction,
      );
      return (row: row, cookie: cookie);
    });
  }

  /// The pending request of the flow cookie [cookie], or null when there
  /// is none, it ended, or it is older than [requestLifetime]
  /// (GH53-AC24).
  Future<AuthorizationRequestRow?> pending(
    String? cookie, {
    DateTime? now,
  }) async {
    if (cookie == null || cookie.isEmpty) return null;
    final row = await AuthorizationRequestRow.db.findFirstRow(
      _session,
      where: (t) => t.cookieHash.equals(hashToken(cookie)),
    );
    return _live(row, now ?? DateTime.now().toUtc()) ? row : null;
  }

  bool _live(AuthorizationRequestRow? row, DateTime time) =>
      row != null &&
      row.closedAt == null &&
      row.codeHash == null &&
      time.difference(row.createdAt) < requestLifetime;

  /// Notes that [accountId] signed in with [method] for the request
  /// [requestId], and returns the value for the consent form (GH53-AC23).
  /// Only its hash is stored. Returns null when the request no longer
  /// waits.
  Future<String?> signedIn(
    UuidValue requestId,
    UuidValue accountId, {
    DateTime? now,
    String method = 'github',
  }) async {
    final form = _randomText();
    final changed = await _session.db.unsafeExecute(
      'UPDATE authorization_request SET "accountId" = @account::uuid, '
      '"method" = @method, "formHash" = @form WHERE id = @id::uuid '
      'AND "closedAt" IS NULL AND "codeHash" IS NULL AND "createdAt" > @limit',
      parameters: QueryParameters.named({
        'method': method,
        'account': accountId.uuid,
        'form': hashToken(form),
        'id': requestId.uuid,
        'limit': (now ?? DateTime.now().toUtc()).subtract(requestLifetime),
      }),
    );
    return changed == 1 ? form : null;
  }

  /// Makes the one-time code of the request [requestId] for [accountId],
  /// and returns the redirect to the client (GH53-AC22, AC23).
  ///
  /// A passkey sign-in is the consent, so [method] `passkey` needs no
  /// form value. After a GitHub sign-in, [form] must be the value of the
  /// consent form, and the account is the one that signed in.
  ///
  /// Returns null when the request no longer waits or the form value is
  /// wrong.
  Future<Uri?> allow(
    UuidValue requestId, {
    required Uri issuer,
    UuidValue? accountId,
    String? form,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final code = _randomText();
    final parameters = <String, Object?>{
      'code': hashToken(code),
      'now': time,
      'id': requestId.uuid,
      'limit': time.subtract(requestLifetime),
    };
    final int changed;
    if (form == null) {
      if (accountId == null) return null;
      changed = await _session.db.unsafeExecute(
        'UPDATE authorization_request SET "accountId" = @account::uuid, '
        '"method" = \'passkey\', "codeHash" = @code, "codeIssuedAt" = @now '
        'WHERE id = @id::uuid AND "closedAt" IS NULL AND "codeHash" IS NULL '
        'AND "createdAt" > @limit',
        parameters: QueryParameters.named({
          ...parameters,
          'account': accountId.uuid,
        }),
      );
    } else {
      changed = await _session.db.unsafeExecute(
        'UPDATE authorization_request SET "codeHash" = @code, '
        '"codeIssuedAt" = @now, "formHash" = NULL '
        'WHERE id = @id::uuid AND "closedAt" IS NULL AND "codeHash" IS NULL '
        'AND "createdAt" > @limit AND "accountId" IS NOT NULL '
        'AND "formHash" = @form',
        parameters: QueryParameters.named({
          ...parameters,
          'form': hashToken(form),
        }),
      );
    }
    if (changed != 1) return null;
    final row = await AuthorizationRequestRow.db.findById(_session, requestId);
    return clientRedirect(
      row!.redirectUri,
      state: row.state,
      issuer: issuer,
      parameters: {'code': code},
    );
  }

  /// Ends the request [requestId] with `access_denied`, and returns the
  /// redirect to the client (GH53-AC24). Returns null when the request no
  /// longer waits.
  Future<Uri?> deny(
    UuidValue requestId, {
    required Uri issuer,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final changed = await _session.db.unsafeExecute(
      'UPDATE authorization_request SET "closedAt" = @now '
      'WHERE id = @id::uuid AND "closedAt" IS NULL AND "codeHash" IS NULL '
      'AND "createdAt" > @limit',
      parameters: QueryParameters.named({
        'now': time,
        'id': requestId.uuid,
        'limit': time.subtract(requestLifetime),
      }),
    );
    if (changed != 1) return null;
    final row = await AuthorizationRequestRow.db.findById(_session, requestId);
    return clientRedirect(
      row!.redirectUri,
      state: row.state,
      issuer: issuer,
      parameters: {'error': 'access_denied'},
    );
  }

  /// Trades the one-time [code] for the first token pair of a device
  /// (GH53-AC25). The code works one time, with the PKCE [verifier], the
  /// [redirectUri], and the [clientId] of its request.
  ///
  /// Any failure ends the code. A second use of a code that was traded
  /// revokes the device that the first use made (GH53-AC26).
  ///
  /// Returns null when the server refuses the trade.
  Future<Exchanged?> exchange({
    required String code,
    required String verifier,
    required String redirectUri,
    required String clientId,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now().toUtc();
    final codeHash = hashToken(code);
    return _session.db.transaction((transaction) async {
      // The lock makes two trades of one code go one after the other.
      final locked = await _session.db.unsafeQuery(
        'SELECT id::text FROM authorization_request '
        'WHERE "codeHash" = @code FOR UPDATE',
        parameters: QueryParameters.named({'code': codeHash}),
        transaction: transaction,
      );
      if (locked.isEmpty) return null;
      final row = (await AuthorizationRequestRow.db.findById(
        _session,
        UuidValue.fromString(locked.first[0]! as String),
        transaction: transaction,
      ))!;
      if (row.closedAt != null) {
        final issued = row.issuedClientId;
        if (issued != null) {
          await Accounts(_session)
              .revokeClientRow(issued, now: time, transaction: transaction);
        }
        return null;
      }
      final good =
          row.accountId != null &&
          row.codeIssuedAt != null &&
          time.difference(row.codeIssuedAt!) < codeLifetime &&
          row.clientKind == clientId &&
          row.redirectUri == redirectUri &&
          _matches(verifier, row.codeChallenge);
      if (!good) {
        await AuthorizationRequestRow.db.updateRow(
          _session,
          row.copyWith(closedAt: time),
          columns: (t) => [t.closedAt],
          transaction: transaction,
        );
        return null;
      }
      final account = await AccountRow.db.findById(
        _session,
        row.accountId!,
        transaction: transaction,
      );
      if (account == null) return null;
      // An MCP client gets an MCP session: its tokens work only on /mcp
      // (GH51-AC15).
      final mcp = isMcpClientId(row.clientKind);
      final client = await Accounts(_session).signInClient(
        account.id!,
        kind: mcp ? mcpClientKind : row.clientKind,
        label: row.label,
        installationId: row.installationId,
        method: row.method ?? 'passkey',
        now: time,
        transaction: transaction,
        oauthClientId: mcp ? row.clientKind : null,
      );
      final tokens = await DeviceSessions(
        _session,
        random: _random,
      ).issue(client.id!, now: time, transaction: transaction, mcp: mcp);
      // An installation that signs in again keeps its client. An older
      // code of it must not end this new sign-in when someone replays it.
      await _session.db.unsafeExecute(
        'UPDATE authorization_request SET "issuedClientId" = NULL '
        'WHERE "issuedClientId" = @client::uuid',
        parameters: QueryParameters.named({'client': client.id!.uuid}),
        transaction: transaction,
      );
      await AuthorizationRequestRow.db.updateRow(
        _session,
        row.copyWith(closedAt: time, issuedClientId: client.id),
        columns: (t) => [t.closedAt, t.issuedClientId],
        transaction: transaction,
      );
      return (
        tokens: tokens,
        accountName: account.displayName ?? account.githubLogin ?? '',
        mcp: mcp,
      );
    });
  }

  /// Signs out the device of [token]: an access token or a refresh token
  /// of a device session, or an `atode_` token (GH53-AC28). The client and
  /// all its tokens end. An unknown token changes nothing.
  Future<void> revoke(String token, {DateTime? now}) async {
    final time = now ?? DateTime.now().toUtc();
    final hash = hashToken(token);
    UuidValue? clientId;
    final sessionId =
        refreshTokenSessionId(token) ?? mcpRefreshTokenSessionId(token);
    if (sessionId != null) {
      final row = await DeviceSessionRow.db.findById(
        _session,
        UuidValue.fromString(sessionId),
      );
      if (row != null && row.refreshHash == hash) clientId = row.clientId;
    } else if (looksLikeAccessToken(token) || looksLikeMcpAccessToken(token)) {
      final row = await DeviceSessionRow.db.findFirstRow(
        _session,
        where: (t) => t.accessHash.equals(hash),
      );
      clientId = row?.clientId;
    } else if (looksLikeToken(token)) {
      final row = await ApiTokenRow.db.findFirstRow(
        _session,
        where: (t) => t.tokenHash.equals(hash),
        include: ApiTokenRow.include(client: ClientRow.include()),
      );
      // The server's own token is the operator's, not a device's.
      if (row?.client?.seedHash != hash) clientId = row?.clientId;
    }
    if (clientId == null) return;
    final id = clientId;
    await _session.db.transaction(
      (transaction) =>
          Accounts(_session)
              .revokeClientRow(id, now: time, transaction: transaction),
    );
  }

  /// Whether [verifier] is the PKCE verifier of [challenge] (RFC 7636,
  /// S256).
  bool _matches(String verifier, String challenge) {
    if (!RegExp(r'^[A-Za-z0-9._~-]{43,128}$').hasMatch(verifier)) return false;
    final computed = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    var difference = computed.length ^ challenge.length;
    for (var i = 0; i < challenge.length && i < computed.length; i++) {
      difference |= computed.codeUnitAt(i) ^ challenge.codeUnitAt(i);
    }
    return difference == 0;
  }
}
