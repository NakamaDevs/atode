import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import '../accounts/web_sessions.dart';
import '../auth/github_sign_in.dart';
import '../generated/protocol.dart';
import '../web/web_files.dart';

/// The cookie of an admin session on the admin port (#13, GH13-AC21).
const adminSessionCookie = 'atode_admin_session';

/// The cookie of the admin sign-in state (GH13-AC20).
const adminOauthCookie = 'atode_admin_oauth';

/// The environment variable that names the directory of the built admin
/// app. A relative path is read from the working directory.
const adminDirVariable = 'ATODE_ADMIN_DIR';

const _adminCookies = (oauth: adminOauthCookie, session: adminSessionCookie);

/// The admin origin, such as `https://atode-hdd.exe.xyz:8090`. A public
/// port of 0 (tests) means the port the web server listens on.
Uri adminOrigin(Serverpod pod) {
  final web = pod.config.webServer!;
  final port = web.publicPort == 0 ? pod.webServer.port! : web.publicPort;
  final standard =
      (web.publicScheme == 'https' && port == 443) ||
      (web.publicScheme == 'http' && port == 80);
  return Uri(
    scheme: web.publicScheme,
    host: web.publicHost,
    port: standard ? null : port,
  );
}

/// The admin rule (GH13-AC21): the id must be on the admin list, and the
/// account must exist. It never creates an account.
Future<UuidValue?> adminAccount(
  Session session,
  GitHubSignInConfig config,
  ({int id, String login}) user,
) async {
  if (!config.allowedIds.contains(user.id)) return null;
  final account = await AccountRow.db.findFirstRow(
    session,
    where: (t) => t.githubUserId.equals(user.id),
  );
  return account?.id;
}

/// Adds the admin site to Serverpod's web server (#13): the admin sign-in,
/// the admin JSON routes under `/admin/api/`, and the files of the admin
/// app. [signIn] is called once, at the first request, when the web server
/// knows its port. Its `allowedIds` is the admin list.
void addAdminServer(
  Serverpod pod, {
  required GitHubSignInConfig Function() signIn,
  WebFiles? files,
  void Function(String message)? warn,
}) {
  GitHubSignInConfig? resolved;
  GitHubSignInConfig settings() => resolved ??= signIn();
  final signInMiddleware = gitHubSignIn(
    pod,
    settings,
    warn: warn,
    cookies: _adminCookies,
    chooseAccount: adminAccount,
    refused: '/?signin=not-admin',
    origin: () => adminOrigin(pod),
  );
  final handler = signInMiddleware(
    _adminApi(pod, settings)(webApp(files)(_notFound)),
  );
  pod.webServer.addRoute(_AdminRoute(handler), '/**');
}

Future<Response> _notFound(Request request) async =>
    Response.notFound(headers: _headers(json: false));

/// The admin JSON routes. Each one needs an admin session (GH13-AC6,
/// GH13-AC7).
Middleware _adminApi(Serverpod pod, GitHubSignInConfig Function() settings) =>
    (next) => (request) async {
      final path = request.url.path;
      if (!path.startsWith('/admin/api/')) return next(request);
      final session = await pod.createSession(enableLogging: false);
      try {
        final admin = await _admin(session, request, settings().allowedIds);
        if (admin == null) {
          return _json(HttpStatus.unauthorized, {
            'error': 'signed_out',
            'signIn': '/auth/github/start',
          });
        }
        if (!admin.allowed) {
          return _json(HttpStatus.forbidden, {'error': 'not_admin'});
        }
        return _json(HttpStatus.notFound, {'error': 'not_found'});
      } finally {
        await session.close();
      }
    };

/// The account of the admin session cookie, or null when there is no
/// valid admin session. A public `atode_session` never counts.
Future<({AccountRow account, bool allowed})?> _admin(
  Session session,
  Request request,
  Set<int> adminIds,
) async {
  final value = request.headers.cookie?.cookies
      .where((c) => c.name == adminSessionCookie)
      .firstOrNull
      ?.value;
  if (value == null || value.isEmpty) return null;
  final row = await WebSessions(session).find(value);
  if (row == null) return null;
  final account = await AccountRow.db.findById(session, row.accountId);
  if (account == null) return null;
  final id = account.githubUserId;
  return (account: account, allowed: id != null && adminIds.contains(id));
}

Response _json(int status, Object body) => Response(
  status,
  body: Body.fromString(jsonEncode(body), mimeType: MimeType.json),
  headers: _headers(json: true),
);

/// The headers of every admin answer (GH13-AC17): the web app's CSP and
/// headers, and `no-store` on JSON.
Headers _headers({required bool json}) => Headers.build((h) {
  h['content-security-policy'] = [webContentSecurityPolicy];
  h['x-content-type-options'] = ['nosniff'];
  h['referrer-policy'] = ['same-origin'];
  if (json) h['cache-control'] = ['no-store'];
});

/// One route for every path of the admin port.
class _AdminRoute extends Route {
  _AdminRoute(this._handler)
    : super(methods: const {Method.get, Method.head, Method.post});

  final Handler _handler;

  @override
  FutureOr<Result> handleCall(Session session, Request request) =>
      _handler(request);
}
