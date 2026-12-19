import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

import '../accounts/accounts.dart';
import '../accounts/device_sessions.dart';
import '../accounts/web_sessions.dart';
import '../auth/github_sign_in.dart';
import '../auth/http_tools.dart';
import '../auth/public_origin.dart';
import '../auth/token.dart';
import '../generated/protocol.dart';
import '../guard/guard_middleware.dart';
import '../passkeys/passkey_config.dart';
import '../passkeys/passkeys.dart';
import '../passkeys/webauthn.dart';
import '../web/web_files.dart' show webContentSecurityPolicy;
import '../mcp/mcp_config.dart';
import 'client_registry.dart';
import 'handoff.dart';
import 'mcp_client_store.dart';
import 'mcp_clients.dart';
import 'sign_in_pages.dart';

/// The cookie that ties a browser to one pending hand-off (GH-53). It is
/// not a session and gives no access.
const handoffCookie = 'atode_authz';

/// The marker of a GitHub sign-in that is for a pending hand-off.
const handoffBranch = 'handoff';

/// The marker of a GitHub sign-in that adds GitHub to a passkey account.
const linkBranch = 'link';

/// The passkey routes, the browser hand-off, and the well-known files, as
/// a middleware in front of the Serverpod endpoints (GH-53).
///
/// [config] is called once, at the first request, when the server knows
/// its port. [warn] gets one line for each passkey answer that the server
/// refused. The line never holds a value of the request.
Middleware signInRoutes(
  Serverpod pod, {
  required PasskeyConfig Function() config,
  required ClientRegistry registry,
  McpSettings? mcp,
  Random? random,
  void Function(String message)? warn,
}) {
  final source = random ?? Random.secure();
  final log = warn ?? (message) => stderr.writeln('WARNING $message');
  PasskeyConfig? resolved;
  return (next) => (request) async {
    final path = request.url.path;
    final known =
        path.startsWith('/auth/passkey/') ||
        path.startsWith('/oauth/') ||
        path.startsWith('/.well-known/') ||
        appRedirectPaths.containsValue(path);
    if (!known) return next(request);
    final settings = resolved ??= config();
    final routes = _Routes(pod, settings, registry, mcp, source, log);
    final handler = routes.find(request.method, path);
    if (handler == null) {
      // A path of these routes with another method.
      return routes.knows(path)
          ? Response(HttpStatus.methodNotAllowed, headers: noStore())
          : next(request);
    }
    final session = await pod.createSession(enableLogging: false);
    try {
      return await handler(session, request);
    } finally {
      await session.close();
    }
  };
}

typedef _Handler = Future<Response> Function(Session session, Request request);

final class _Routes {
  _Routes(
    this.pod,
    this.config,
    this.registry,
    this.mcp,
    this.random,
    this.warn,
  );

  final Serverpod pod;
  final PasskeyConfig config;
  final ClientRegistry registry;

  /// Null when the remote MCP endpoint is off: then the server knows no
  /// MCP client (GH-51).
  final McpSettings? mcp;
  final Random random;
  final void Function(String message) warn;

  Uri get origin => publicOrigin(pod);

  late final _table = <String, Map<Method, _Handler>>{
    '/auth/passkey/options': {Method.post: _options},
    '/auth/passkey/register': {Method.post: _register},
    '/auth/passkey/sign-in': {Method.post: _signIn},
    '/oauth/authorize': {Method.get: _authorize},
    '/oauth/consent': {Method.get: _consentPage, Method.post: _consent},
    '/oauth/token': {Method.post: _anyOrigin(_token)},
    '/oauth/revoke': {Method.post: _anyOrigin(_revoke)},
    '/oauth/page.js': {Method.get: _script},
    '/oauth/page.css': {Method.get: _style},
    '/.well-known/oauth-authorization-server': {Method.get: _metadata},
    if (mcp != null) ...{
      '/oauth/register': {Method.post: _anyOrigin(_registerClient)},
      '/.well-known/oauth-protected-resource': {Method.get: _resource},
      '/.well-known/oauth-protected-resource/mcp': {Method.get: _resource},
    },
    '/.well-known/apple-app-site-association': {Method.get: _apple},
    for (final path in appRedirectPaths.values) path: {Method.get: _backToApp},
    '/.well-known/assetlinks.json': {Method.get: _android},
  };

  /// The token and revoke routes are for clients that are not pages of
  /// the server: the extension calls them with `fetch` from its own
  /// origin, and must read the answer. The routes use no cookie, and each
  /// call needs a secret in its body, so any origin may read the answer.
  static _Handler _anyOrigin(_Handler handler) => (session, request) async {
    final answer = await handler(session, request);
    return answer.copyWith(
      headers: answer.headers.transform(
        (headers) => headers['access-control-allow-origin'] = ['*'],
      ),
    );
  };

  bool knows(String path) => _table.containsKey(path);

  _Handler? find(Method method, String path) => _table[path]?[method];

  Passkeys _passkeys(Session session) => Passkeys(
    session,
    relyingParty: config.relyingParty,
    appOrigins: config.appOrigins,
    random: random,
    warn: warn,
  );

  Handoff _handoff(Session session) => Handoff(session, random: random);

  McpClients _mcpClients(Session session) =>
      McpClients(session, fetcher: mcp!.fetcher, random: random);

  /// Whether [clientId] can be an MCP client of this server.
  bool _isMcp(String? clientId) =>
      mcp != null &&
      clientId != null &&
      registry.kind(clientId) == null &&
      isMcpClientId(clientId);

  /// Where an MCP client comes from, for the pages: the host of its
  /// metadata document, or that it registered itself.
  String _sourceOf(OauthClientRow client) => client.source == 'cimd'
      ? Uri.parse(client.clientId).host
      : 'registered by itself';

  bool _isLoopback(String redirectUri) =>
      Uri.parse(redirectUri).scheme == 'http';

  /// A browser sends `Origin` on every POST. It must be the server's own.
  /// A client that is not a browser sends none.
  bool _ownOrigin(Request request, {bool required = false}) {
    final sent = originOf(request);
    if (sent == null) return !required;
    return sent == origin.toString();
  }

  Response _refused(String code, [int status = HttpStatus.forbidden]) =>
      jsonAnswer(status, {'error': code});

  Response _badRequest() => _refused('bad_request', HttpStatus.badRequest);

  // -------------------------------------------------------------------
  // Passkeys

  Future<Response> _options(Session session, Request request) async {
    if (!_ownOrigin(request)) return _refused('bad_origin');
    final body = await readJson(request);
    if (body == null) return _badRequest();
    final passkeys = _passkeys(session);
    final purpose = body['purpose'];
    if (purpose == 'sign-in') {
      // An app binds the challenge to its client (GH22-AC3).
      final clientId = body['client_id'];
      if (body.containsKey('client_id')) {
        // A browser sends Origin on each POST, and the app sends none. So
        // a page, even one of this server, never gets an app challenge.
        if (clientId is! String ||
            !appClients.containsKey(clientId) ||
            body['handoff'] == true ||
            originOf(request) != null) {
          return _refused('unknown_client', HttpStatus.badRequest);
        }
        return jsonAnswer(
          HttpStatus.ok,
          await passkeys.signInOptions(clientId: clientId),
        );
      }
      UuidValue? requestId;
      if (body['handoff'] == true) {
        final pending = await _handoff(session)
            .pending(readCookie(request, handoffCookie));
        if (pending == null) {
          return _refused('no_request', HttpStatus.badRequest);
        }
        requestId = pending.id;
      }
      return jsonAnswer(
        HttpStatus.ok,
        await passkeys.signInOptions(requestId: requestId),
      );
    }
    if (purpose != 'register') return _badRequest();

    final invite = body['invite'];
    final recovery = body['recoveryCode'];
    final name = body['displayName'];
    if (invite is String) {
      // The sign-in window of a client binds the registration to its
      // pending request (GH110-AC5).
      UuidValue? requestId;
      if (body['handoff'] == true) {
        final pending = await _handoff(session)
            .pending(readCookie(request, handoffCookie));
        if (pending == null) {
          return _refused('no_request', HttpStatus.badRequest);
        }
        requestId = pending.id;
      }
      return _counted(
        () async => jsonAnswer(
          HttpStatus.ok,
          await passkeys.registrationOptions(
            InviteGrant(invite, displayName: name is String ? name : null),
            requestId: requestId,
          ),
        ),
      );
    }
    if (recovery is String) {
      return _counted(
        () async => jsonAnswer(
          HttpStatus.ok,
          await passkeys.registrationOptions(RecoveryGrant(recovery)),
        ),
      );
    }
    // A signed-in person adds a passkey. The cookie decides, so the call
    // must come from the web app's own origin.
    final accountId = await _sessionAccount(session, request);
    if (accountId == null) return _refused('signed_out', 401);
    try {
      return jsonAnswer(
        HttpStatus.ok,
        await passkeys.registrationOptions(SessionGrant(accountId)),
      );
    } on PasskeyRefused catch (error) {
      return _refused(error.code);
    }
  }

  Future<Response> _register(Session session, Request request) async {
    if (!_ownOrigin(request)) return _refused('bad_origin');
    final body = await readJson(request);
    final clientData = _bytes(body?['clientDataJSON']);
    final attestation = _bytes(body?['attestationObject']);
    final label = body?['label'];
    if (clientData == null || attestation == null) return _badRequest();
    // A hand-off that ended must not use up the invite (GH110-AC5).
    UuidValue? requestId;
    if (body?['handoff'] == true) {
      final pending = await _handoff(session)
          .pending(readCookie(request, handoffCookie));
      if (pending == null) return _refused('no_request', HttpStatus.badRequest);
      requestId = pending.id;
    }
    // A challenge that a web session got needs that session now too.
    final sessionAccount = readCookie(request, sessionCookie) == null
        ? null
        : await _sessionAccount(session, request);
    return _counted(() async {
      final result = await _passkeys(session).register(
        clientDataJson: clientData,
        attestationObject: attestation,
        label: label is String ? label : null,
        sessionAccountId: sessionAccount,
        requestId: requestId,
      );
      if (requestId != null) {
        // No web session, and no code yet: the page shows the recovery
        // code first, then the consent page (GH110-AC2). If the request
        // ended just now, the account stays and `next` is not there.
        final form = await _handoff(session)
            .signedIn(requestId, result.accountId, method: 'passkey');
        return jsonAnswer(HttpStatus.ok, {
          'ok': true,
          'newAccount': result.newAccount,
          'recoveryCode': ?result.recoveryCode,
          if (form != null) 'next': '/oauth/consent',
        });
      }
      final cookies = <String>[];
      if (result.signIn) {
        cookies.add(await _newSession(session, result.accountId));
      }
      return jsonAnswer(HttpStatus.ok, {
        'ok': true,
        'newAccount': result.newAccount,
        'recoveryCode': ?result.recoveryCode,
      }, cookies: cookies);
    });
  }

  Future<Response> _signIn(Session session, Request request) async {
    if (!_ownOrigin(request)) return _refused('bad_origin');
    final body = await readJson(request);
    final id = body?['id'];
    final clientData = _bytes(body?['clientDataJSON']);
    final authData = _bytes(body?['authenticatorData']);
    final signature = _bytes(body?['signature']);
    final userHandle = body?['userHandle'];
    if (id is! String ||
        clientData == null ||
        authData == null ||
        signature == null) {
      return _badRequest();
    }
    final app = _appSignIn(request, body!);
    if (app == _AppSignIn.bad) return _badRequest();
    return _counted(() async {
      final result = await _passkeys(session).signIn(
        credentialId: id,
        clientDataJson: clientData,
        authenticatorData: authData,
        signature: signature,
        userHandle: userHandle is String ? userHandle : null,
      );
      // The client of the challenge and the client of the request must be
      // the same: an app never gets a cookie, and the web app never gets a
      // token (GH22-AC6).
      if (result.clientId != app?.clientId) return _badRequest();
      if (app != null) {
        return _deviceSession(session, result.accountId, app);
      }
      final requestId = result.requestId;
      if (requestId == null) {
        // The web app: a session cookie, never a token (GH53-AC14).
        return jsonAnswer(
          HttpStatus.ok,
          {'ok': true},
          cookies: [await _newSession(session, result.accountId)],
        );
      }
      // An MCP client always gets the consent page: nobody checked its
      // name, so the passkey prompt is not the consent (GH51-AC12).
      final pending = await AuthorizationRequestRow.db.findById(
        session,
        requestId,
      );
      if (pending != null && isMcpClientId(pending.clientKind)) {
        final form = await _handoff(session)
            .signedIn(requestId, result.accountId, method: 'passkey');
        if (form == null) return _refused('no_request', HttpStatus.badRequest);
        return jsonAnswer(HttpStatus.ok, {
          'ok': true,
          'redirect': '/oauth/consent',
        });
      }
      // A hand-off: the passkey prompt is the consent (GH53-AC22). It
      // makes no web session.
      final redirect = await _handoff(session)
          .allow(requestId, issuer: origin, accountId: result.accountId);
      if (redirect == null) {
        return _refused('no_request', HttpStatus.badRequest);
      }
      return jsonAnswer(
        HttpStatus.ok,
        {'ok': true, 'redirect': redirect.toString()},
        cookies: [_clearHandoffCookie()],
      );
    });
  }

  /// Reads the app members of a passkey sign-in (GH-22): null for the
  /// web app and the hand-off, [_AppSignIn.bad] for a request that an app
  /// may not send.
  _AppSignIn? _appSignIn(Request request, Map<String, Object?> body) {
    if (!body.containsKey('client_id')) return null;
    final clientId = body['client_id'];
    final label = body['label'];
    final installation = body['installation_id'];
    if (clientId is! String || !appClients.containsKey(clientId)) {
      return _AppSignIn.bad;
    }
    // An app sends no web session and no Origin. A request with either
    // comes from a browser, and gets no token (GH22-AC6).
    if (readCookie(request, sessionCookie) != null ||
        originOf(request) != null) {
      return _AppSignIn.bad;
    }
    final text = label is String ? label.trim() : '';
    if (label != null && label is! String ||
        text.runes.length > Accounts.maxLabelLength ||
        text.runes.any((r) => r < 0x20 || r == 0x7f)) {
      return _AppSignIn.bad;
    }
    if (installation != null &&
        (installation is! String || !_installationId.hasMatch(installation))) {
      return _AppSignIn.bad;
    }
    return _AppSignIn(
      clientId,
      label: text.isEmpty ? appClients[clientId]! : text,
      installationId: installation as String?,
    );
  }

  /// A device session (#54) for an app that signed in with a passkey
  /// (GH22-AC5, AC7). An installation that signs in again keeps its row.
  Future<Response> _deviceSession(
    Session session,
    UuidValue accountId,
    _AppSignIn app,
  ) async {
    final now = DateTime.now().toUtc();
    final answer = await session.db.transaction((transaction) async {
      final account = await AccountRow.db.findById(
        session,
        accountId,
        transaction: transaction,
      );
      if (account == null) return null;
      final client = await Accounts(session).signInClient(
        accountId,
        kind: app.clientId,
        label: app.label,
        installationId: app.installationId,
        method: 'passkey',
        now: now,
        transaction: transaction,
      );
      final tokens = await DeviceSessions(
        session,
        random: random,
      ).issue(client.id!, now: now, transaction: transaction);
      return (
        tokens: tokens,
        name: account.displayName ?? account.githubLogin ?? '',
      );
    });
    if (answer == null) return _refused('refused');
    return jsonAnswer(
      HttpStatus.ok,
      {
        'access_token': answer.tokens.accessToken,
        'refresh_token': answer.tokens.refreshToken,
        'token_type': 'Bearer',
        'expires_in': accessLifetime.inSeconds,
        'account_name': answer.name,
      },
      more: const {'pragma': 'no-cache'},
    );
  }

  /// Runs a passkey call inside the M9 failure limit (GH53-AC29).
  Future<Response> _counted(Future<Response> Function() body) =>
      countedAttempt(() async {
        try {
          return await body();
        } on PasskeyRefused catch (error) {
          final answer = _refused(error.code);
          if (error.failure) throw FailedAttempt(answer);
          return answer;
        }
      });

  Uint8List? _bytes(Object? value) =>
      value is String && value.isNotEmpty ? base64UrlBytes(value) : null;

  Future<UuidValue?> _sessionAccount(Session session, Request request) async {
    if (!_ownOrigin(request, required: true)) return null;
    final value = readCookie(request, sessionCookie);
    if (value == null) return null;
    return (await WebSessions(session).find(value))?.accountId;
  }

  Future<String> _newSession(Session session, UuidValue accountId) async =>
      cookieHeader(
        sessionCookie,
        await WebSessions(session, random: random).create(accountId),
        path: '/',
        sameSite: 'Strict',
        maxAge: sessionIdleLimit,
      );

  // -------------------------------------------------------------------
  // The hand-off

  String _handoffCookie(String value) => cookieHeader(
    handoffCookie,
    value,
    path: '/',
    sameSite: 'Lax',
    maxAge: requestLifetime,
  );

  String _clearHandoffCookie() => cookieHeader(
    handoffCookie,
    '',
    path: '/',
    sameSite: 'Lax',
    maxAge: Duration.zero,
  );

  Response _page(String html, {int status = HttpStatus.ok, String? cookie}) =>
      Response(
        status,
        body: Body.fromString(html, mimeType: MimeType.html),
        headers: noStore(
          cookies: [?cookie],
          more: {'content-security-policy': webContentSecurityPolicy},
        ),
      );

  Future<Response> _authorize(Session session, Request request) async {
    final AuthorizeRequest authorize;
    final query = request.url.queryParameters;
    final destination = request.headers['sec-fetch-dest']?.firstOrNull;
    OauthClientRow? mcpClient;
    try {
      if (_isMcp(query['client_id'])) {
        // Only a page load makes the server fetch a metadata document.
        if (destination != null && destination != 'document') {
          throw const AuthorizeRefused('invalid_request', redirect: false);
        }
        final lookup = await _mcpClients(session).find(
          query['client_id']!,
          address: currentGuardRequest()?.client.key ?? 'none',
        );
        if (lookup.limited) return tooManyFailures();
        mcpClient = lookup.client;
        if (mcpClient == null) {
          throw const AuthorizeRefused('invalid_request', redirect: false);
        }
        authorize = readMcpAuthorize(
          mcpClient,
          query,
          resource: mcpResource(origin),
        );
      } else {
        authorize = readAuthorize(registry, query, appHost: origin.host);
      }
    } on AuthorizeRefused catch (refused) {
      if (!refused.redirect) {
        // The redirect URI is not trusted: never send the browser there.
        return _page(
          errorPage(
            'This sign-in link is not valid.',
            'Start the sign-in again from the Atode client.',
          ),
          status: HttpStatus.badRequest,
        );
      }
      final state = query['state'];
      return redirectAnswer(
        clientRedirect(
          query['redirect_uri']!,
          // A bad state does not go back to the client.
          state:
              state != null && RegExp(r'^[\x20-\x7e]{1,512}$').hasMatch(state)
              ? state
              : null,
          issuer: origin,
          parameters: {'error': refused.error},
        ),
      );
    }
    // Only a page load starts a request. An image or a script of another
    // site must not use up the requests of this address (GH53-AC29).
    if (destination != null && destination != 'document') {
      return _page(
        errorPage(
          'This sign-in link is not valid.',
          'Start the sign-in again from the Atode client.',
        ),
        status: HttpStatus.badRequest,
      );
    }
    final pending = await _handoff(session).begin(
      authorize,
      address: currentGuardRequest()?.client.key ?? 'none',
      // A new request of this browser replaces its earlier one.
      replaces: readCookie(request, handoffCookie),
    );
    if (pending == null) return tooManyFailures();
    return _page(
      mcpClient == null
          ? signInPage(
              client: authorize.kind.name,
              label: authorize.label,
              target: registry.describe(authorize.kind, authorize.redirectUri),
            )
          : mcpSignInPage(
              name: mcpClient.name,
              source: _sourceOf(mcpClient),
              target: registry.describe(authorize.kind, authorize.redirectUri),
              loopback: _isLoopback(authorize.redirectUri),
            ),
      cookie: _handoffCookie(pending.cookie),
    );
  }

  /// After a GitHub sign-in, or a sign-up with an invite: Allow or Deny
  /// (GH53-AC23, GH110-AC3).
  Future<Response> _consentPage(Session session, Request request) async {
    final handoff = _handoff(session);
    final pending = await handoff.pending(readCookie(request, handoffCookie));
    final accountId = pending?.accountId;
    final mcpClient = pending != null && _isMcp(pending.clientKind)
        ? await _mcpClients(session).known(pending.clientKind)
        : null;
    // A fixed client has this page after GitHub and after a sign-up: a
    // passkey sign-in gives the code at once, so its request does not wait
    // here. An MCP client has it after each sign-in (GH51-AC12).
    if (pending == null || accountId == null) {
      return _page(
        errorPage(
          'This sign-in has ended.',
          'Start the sign-in again from the Atode client.',
        ),
        status: HttpStatus.badRequest,
      );
    }
    final kind = registry.kind(pending.clientKind);
    final account = await AccountRow.db.findById(session, accountId);
    // A new form value for each page: the one before stops working.
    final form = await handoff.signedIn(
      pending.id!,
      accountId,
      method: pending.method ?? 'github',
    );
    if (form == null || account == null) {
      return _page(
        errorPage('This sign-in has ended.', 'Start the sign-in again.'),
        status: HttpStatus.badRequest,
      );
    }
    final name = account.githubLogin ?? account.displayName ?? '';
    if (mcpClient != null) {
      final target = Uri.parse(pending.redirectUri);
      return _page(
        mcpConsentPage(
          name: mcpClient.name,
          source: _sourceOf(mcpClient),
          target: '${target.host} port ${target.port}',
          loopback: _isLoopback(pending.redirectUri),
          account: name,
          form: form,
        ),
      );
    }
    if (kind == null) {
      return _page(
        errorPage('This sign-in has ended.', 'Start the sign-in again.'),
        status: HttpStatus.badRequest,
      );
    }
    return _page(
      consentPage(
        client: kind.name,
        label: pending.label,
        target: registry.describe(kind, pending.redirectUri),
        account: name,
        form: form,
        gitHub: pending.method == 'github',
      ),
    );
  }

  Future<Response> _consent(Session session, Request request) async {
    if (!_ownOrigin(request, required: true)) return _refused('bad_origin');
    final body = await readJson(request);
    if (body == null) return _badRequest();
    final handoff = _handoff(session);
    final pending = await handoff.pending(readCookie(request, handoffCookie));
    if (pending == null) return _refused('no_request', HttpStatus.badRequest);
    final Uri? redirect;
    if (body['allow'] == true) {
      final form = body['consent'];
      if (form is! String || form.isEmpty) return _badRequest();
      redirect = await handoff.allow(pending.id!, issuer: origin, form: form);
    } else {
      redirect = await handoff.deny(pending.id!, issuer: origin);
    }
    if (redirect == null) return _refused('no_request', HttpStatus.badRequest);
    return jsonAnswer(
      HttpStatus.ok,
      {'ok': true, 'redirect': redirect.toString()},
      cookies: [_clearHandoffCookie()],
    );
  }

  Future<Response> _token(Session session, Request request) async {
    final form = await readForm(request);
    if (form == null) return _oauthError('invalid_request');
    if (form['grant_type'] == 'refresh_token' && mcp != null) {
      return _refresh(session, form);
    }
    if (form['grant_type'] != 'authorization_code') {
      return _oauthError('unsupported_grant_type');
    }
    final code = form['code'];
    final verifier = form['code_verifier'];
    final redirectUri = form['redirect_uri'];
    final clientId = form['client_id'];
    if (code == null ||
        verifier == null ||
        redirectUri == null ||
        clientId == null) {
      return _oauthError('invalid_request');
    }
    // Only an MCP client asks for a resource, and only for the MCP
    // resource of this server (GH51-AC15).
    final resource = form['resource'];
    if (resource != null &&
        !(_isMcp(clientId) && resource == mcpResource(origin))) {
      return _oauthError('invalid_target');
    }
    if (isMcpClientId(clientId) && !_isMcp(clientId)) {
      return _oauthError('invalid_client');
    }
    return countedAttempt(() async {
      final result = await _handoff(session).exchange(
        code: code,
        verifier: verifier,
        redirectUri: redirectUri,
        clientId: clientId,
      );
      if (result == null) throw FailedAttempt(_oauthError('invalid_grant'));
      if (result.mcp) return _mcpTokens(result.tokens);
      return jsonAnswer(
        HttpStatus.ok,
        {
          'access_token': result.tokens.accessToken,
          'refresh_token': result.tokens.refreshToken,
          'token_type': 'Bearer',
          'expires_in': accessLifetime.inSeconds,
          'account_name': result.accountName,
        },
        more: const {'pragma': 'no-cache'},
      );
    });
  }

  Response _mcpTokens(IssuedTokens tokens) => jsonAnswer(
    HttpStatus.ok,
    {
      'access_token': tokens.accessToken,
      'refresh_token': tokens.refreshToken,
      'token_type': 'Bearer',
      'expires_in': accessLifetime.inSeconds,
      'scope': mcpScope,
    },
    more: const {'pragma': 'no-cache'},
  );

  /// The refresh of an MCP session (GH51-AC17). The token rotates: the
  /// one before works only inside the grace time of GH-54, and a reuse
  /// after it ends the session.
  Future<Response> _refresh(Session session, Map<String, String> form) async {
    final token = form['refresh_token'];
    final clientId = form['client_id'];
    if (token == null || clientId == null) {
      return _oauthError('invalid_request');
    }
    if (!scopeAllowed(form['scope'])) return _oauthError('invalid_scope');
    final resource = form['resource'];
    if (resource != null && resource != mcpResource(origin)) {
      return _oauthError('invalid_target');
    }
    return countedAttempt(() async {
      final tokens = await DeviceSessions(
        session,
        random: random,
      ).refresh(token, mcpClientId: clientId);
      if (tokens == null) throw FailedAttempt(_oauthError('invalid_grant'));
      return _mcpTokens(tokens);
    });
  }

  /// Dynamic Client Registration of an MCP client (RFC 7591, GH51-AC9).
  Future<Response> _registerClient(Session session, Request request) async {
    Response refused(String error) =>
        jsonAnswer(HttpStatus.badRequest, {'error': error});
    final body = await readJson(request);
    final McpClientInfo info;
    try {
      info = readRegistration(body);
    } on RegistrationRefused catch (error) {
      return refused(error.error);
    }
    final client = await _mcpClients(session)
        .register(info, address: currentGuardRequest()?.client.key ?? 'none');
    if (client == null) return tooManyFailures();
    return jsonAnswer(HttpStatus.created, {
      'client_id': client.clientId,
      'client_id_issued_at': client.createdAt.millisecondsSinceEpoch ~/ 1000,
      'client_name': client.name,
      'redirect_uris': client.redirectUris,
      'token_endpoint_auth_method': 'none',
      'grant_types': ['authorization_code', 'refresh_token'],
      'response_types': ['code'],
      'scope': mcpScope,
    });
  }

  /// The protected resource metadata of `/mcp` (RFC 9728, GH51-AC1).
  Future<Response> _resource(Session session, Request request) async =>
      Response.ok(
        body: Body.fromString(
          jsonEncode({
            'resource': mcpResource(origin),
            'authorization_servers': [origin.toString()],
            'scopes_supported': [mcpScope],
            'bearer_methods_supported': ['header'],
            'resource_name': 'Atode',
          }),
          mimeType: MimeType.json,
        ),
        headers: Headers.build((h) {
          h['cache-control'] = ['no-cache'];
          h['x-content-type-options'] = ['nosniff'];
          h['access-control-allow-origin'] = ['*'];
        }),
      );

  Response _oauthError(String error) =>
      jsonAnswer(HttpStatus.badRequest, {'error': error});

  /// RFC 7009: the answer is 200 for a token that is unknown too.
  Future<Response> _revoke(Session session, Request request) async {
    final token = (await readForm(request))?['token'];
    if (token == null || token.isEmpty) return _oauthError('invalid_request');
    if (looksLikeToken(token) ||
        looksLikeAccessToken(token) ||
        refreshTokenSessionId(token) != null ||
        looksLikeMcpAccessToken(token) ||
        mcpRefreshTokenSessionId(token) != null) {
      await _handoff(session).revoke(token);
    }
    return jsonAnswer(HttpStatus.ok, const <String, Object>{});
  }

  Future<Response> _metadata(Session session, Request request) async {
    String at(String path) => origin.replace(path: path).toString();
    return Response.ok(
      body: Body.fromString(
        jsonEncode({
          'issuer': origin.toString(),
          'authorization_endpoint': at('/oauth/authorize'),
          'token_endpoint': at('/oauth/token'),
          'revocation_endpoint': at('/oauth/revoke'),
          'response_types_supported': ['code'],
          'grant_types_supported': [
            'authorization_code',
            if (mcp != null) 'refresh_token',
          ],
          'code_challenge_methods_supported': ['S256'],
          'token_endpoint_auth_methods_supported': ['none'],
          'authorization_response_iss_parameter_supported': true,
          if (mcp != null) ...{
            'registration_endpoint': at('/oauth/register'),
            'client_id_metadata_document_supported': true,
            'scopes_supported': [mcpScope],
          },
        }),
        mimeType: MimeType.json,
      ),
      headers: Headers.build((h) {
        h['cache-control'] = ['no-cache'];
        h['x-content-type-options'] = ['nosniff'];
      }),
    );
  }

  // -------------------------------------------------------------------
  // Files

  Response _file(String? body, MimeType type) => body == null
      ? Response.notFound(headers: noStore())
      : Response.ok(
          body: Body.fromString(body, mimeType: type),
          headers: Headers.build((h) {
            h['cache-control'] = ['no-cache'];
            h['x-content-type-options'] = ['nosniff'];
            h['content-security-policy'] = [webContentSecurityPolicy];
          }),
        );

  Future<Response> _script(Session session, Request request) async =>
      _file(signInScript, MimeType.javascript);

  Future<Response> _style(Session session, Request request) async =>
      _file(signInStyle, MimeType.css);

  /// No redirect, status 200, and `application/json` (GH53-AC18).
  /// The app redirect, when the app did not catch it (GH22-AC9). The page
  /// never shows the code or the state.
  Future<Response> _backToApp(Session session, Request request) async => _page(
    errorPage(
      'Go back to the Atode app',
      'The sign-in continues in the app. You can close this page.',
    ),
  );

  Future<Response> _apple(Session session, Request request) async =>
      _file(config.appleAppSiteAssociation, MimeType.json);

  Future<Response> _android(Session session, Request request) async =>
      _file(config.assetLinks, MimeType.json);
}

/// The GitHub sign-in of a pending hand-off (GH53-AC23): after GitHub, the
/// browser goes to the consent page, and gets no web session.
SignInBranch handoffSignIn(Serverpod pod) => (
  start: (session, request) async {
    final pending = await Handoff(session)
        .pending(readCookie(request, handoffCookie));
    return pending == null ? null : 'x';
  },
  finish: (session, request, config, user, argument) async {
    final handoff = Handoff(session);
    final pending = await handoff.pending(readCookie(request, handoffCookie));
    if (pending == null) return '/?signin=failed';
    final accountId = await publicAccount(session, config, user);
    if (accountId == null) {
      // Not invited: the client gets the error, and nothing is stored.
      final denied = await handoff.deny(pending.id!, issuer: publicOrigin(pod));
      return denied?.toString() ?? '/?signin=failed';
    }
    final form = await handoff.signedIn(pending.id!, accountId);
    return form == null ? '/?signin=failed' : '/oauth/consent';
  },
);

/// How long a person has to finish at GitHub when they add GitHub to a
/// passkey account.
const linkLifetime = Duration(minutes: 10);

/// "Add GitHub sign-in" of a signed-in passkey account (GH53-AC16).
///
/// The session cookie is `SameSite=Strict`, so the browser does not send
/// it when GitHub returns. The start therefore stores a one-time key for
/// the account, and the sign-in state cookie carries the key.
SignInBranch linkGitHub({Random? random}) => (
  start: (session, request) async {
    final value = readCookie(request, sessionCookie);
    final row = value == null ? null : await WebSessions(session).find(value);
    if (row == null) return null;
    final key = randomText(random ?? Random.secure());
    await AuthChallengeRow.db.insertRow(
      session,
      AuthChallengeRow(
        challengeHash: hashToken(key),
        purpose: 'link-github',
        accountId: row.accountId,
        createdAt: DateTime.now().toUtc(),
      ),
    );
    return key;
  },
  finish: (session, request, config, user, argument) async {
    final rows = await AuthChallengeRow.db.deleteWhere(
      session,
      where: (t) => t.challengeHash.equals(hashToken(argument)),
    );
    final row = rows.firstOrNull;
    final accountId = row?.accountId;
    if (row == null ||
        accountId == null ||
        row.purpose != 'link-github' ||
        DateTime.now().toUtc().difference(row.createdAt) >= linkLifetime) {
      return '/?github=failed';
    }
    // The unique index refuses an ID that another account has.
    final other = await AccountRow.db.findFirstRow(
      session,
      where: (t) => t.githubUserId.equals(user.id),
    );
    if (other != null) {
      return other.id == accountId ? '/?github=linked' : '/?github=in-use';
    }
    final changed = await session.db.unsafeExecute(
      'UPDATE account SET "githubUserId" = @github, "githubLogin" = @login '
      'WHERE id = @id::uuid AND "githubUserId" IS NULL',
      parameters: QueryParameters.named({
        'github': user.id,
        'login': user.login,
        'id': accountId.uuid,
      }),
    );
    return changed == 1 ? '/?github=linked' : '/?github=in-use';
  },
);

final _installationId = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

/// The app members of a passkey sign-in (GH-22).
final class _AppSignIn {
  const _AppSignIn(
    this.clientId, {
    required this.label,
    required this.installationId,
  });

  static const bad = _AppSignIn('', label: '', installationId: null);

  final String clientId;
  final String label;
  final String? installationId;
}
