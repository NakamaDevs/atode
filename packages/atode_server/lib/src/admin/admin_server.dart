import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import '../accounts/accounts.dart';
import '../accounts/web_sessions.dart';
import '../auth/github_sign_in.dart';
import '../auth/http_tools.dart' show readJson;
import '../auth/public_origin.dart';
import '../generated/protocol.dart';
import '../passkeys/passkeys.dart';
import '../web/web_files.dart';

/// The cookie of an admin session on the admin port (#13, GH13-AC21).
const adminSessionCookie = 'atode_admin_session';

/// The cookie of the admin sign-in state (GH13-AC20).
const adminOauthCookie = 'atode_admin_oauth';

/// The environment variable that names the directory of the built admin
/// app. A relative path is read from the working directory.
const adminDirVariable = 'ATODE_ADMIN_DIR';

const _adminCookies = (oauth: adminOauthCookie, session: adminSessionCookie);

/// The [WebSessions] scope of admin sessions (GH13-AC6).
const adminSessionScope = 'admin';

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
///
/// [pageSize] is the most accounts in one page (GH13-AC13). [log] gets one
/// line for each revoke (GH13-AC12). [guard] runs before everything else,
/// such as [loopbackOnly] for a server with a stub GitHub (GH48-AC14).
void addAdminServer(
  Serverpod pod, {
  required GitHubSignInConfig Function() signIn,
  WebFiles? files,
  void Function(String message)? warn,
  int pageSize = adminPageSize,
  void Function(String line)? log,
  Middleware? guard,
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
    sessionScope: adminSessionScope,
  );
  final handler = signInMiddleware(
    _adminApi(pod, settings, pageSize, log ?? stderr.writeln)(
      webApp(files)(_notFound),
    ),
  );
  final headed = _withHeaders(handler);
  pod.webServer.addRoute(
    _AdminRoute(guard == null ? headed : _withHeaders(guard(headed))),
    '/**',
  );
}

/// Adds the GH13-AC17 headers to every admin answer that lacks them, such
/// as the sign-in redirects and the 503 before the Atode Admin app exists.
/// Answers without `Cache-Control` get `no-store`.
Handler _withHeaders(Handler inner) => (request) async {
  final result = await inner(request);
  if (result is! Response) return result;
  final missing = _headers(json: true);
  return result.copyWith(
    headers: result.headers.transform((h) {
      for (final name in [
        'content-security-policy',
        'x-content-type-options',
        'referrer-policy',
        'cache-control',
      ]) {
        if (h[name] == null) h[name] = missing[name]!;
      }
    }),
  );
};

Future<Response> _notFound(Request request) async =>
    Response.notFound(headers: _headers(json: false));

/// The admin JSON routes. Each one needs an admin session (GH13-AC6,
/// GH13-AC7).
Middleware _adminApi(
  Serverpod pod,
  GitHubSignInConfig Function() settings,
  int pageSize,
  void Function(String line) log,
) =>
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
        return await _route(
          pod,
          session,
          request,
          admin.account,
          pageSize,
          log,
        );
      } finally {
        await session.close();
      }
    };

/// The most accounts in one page of the account list (GH13-AC13).
const adminPageSize = 500;

const _uuid = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
final _clientsPath = RegExp('^/admin/api/accounts/($_uuid)/clients\$');
final _revokePath = RegExp('^/admin/api/clients/($_uuid)/revoke\$');
final _cancelInvitePath = RegExp('^/admin/api/invites/($_uuid)/cancel\$');

Future<Response> _route(
  Serverpod pod,
  Session session,
  Request request,
  AccountRow admin,
  int pageSize,
  void Function(String line) log,
) async {
  final path = request.url.path;
  final get = request.method == Method.get;
  if (path == '/admin/api/me') {
    if (!get) return _notAllowed();
    return _json(HttpStatus.ok, {'githubLogin': admin.githubLogin});
  }
  if (path == '/admin/api/accounts') {
    if (!get) return _notAllowed();
    final cursor = request.url.queryParameters['cursor'];
    final page = await _accounts(session, cursor, pageSize);
    if (page == null) {
      return _json(HttpStatus.badRequest, {'error': 'bad_cursor'});
    }
    return _json(HttpStatus.ok, page);
  }
  final clients = _clientsPath.firstMatch(path);
  if (clients != null) {
    if (!get) return _notAllowed();
    final id = UuidValue.withValidation(clients[1]!);
    final account = await AccountRow.db.findById(session, id);
    if (account == null) {
      return _json(HttpStatus.notFound, {'error': 'not_found'});
    }
    return _json(HttpStatus.ok, {
      'account': {
        'id': id.uuid,
        'githubLogin': account.githubLogin,
        'displayName': account.displayName,
      },
      'clients': await _clients(session, id),
    });
  }
  final revoke = _revokePath.firstMatch(path);
  if (revoke != null) {
    if (request.method != Method.post) return _notAllowed();
    final origin = request.headers['origin']?.firstOrNull;
    if (origin != adminOrigin(pod).toString()) {
      return _json(HttpStatus.forbidden, {'error': 'bad_origin'});
    }
    final id = UuidValue.withValidation(revoke[1]!);
    final client = await ClientRow.db.findById(session, id);
    if (client == null) {
      return _json(HttpStatus.notFound, {'error': 'not_found'});
    }
    await Accounts(session).revokeClient(client.accountId, id);
    log(
      'Admin ${admin.githubLogin} revoked client ${id.uuid} of account '
      '${client.accountId.uuid}',
    );
    final rows = await _clients(session, client.accountId, only: id);
    return _json(HttpStatus.ok, {'client': rows.single});
  }
  if (path == '/admin/api/invites') {
    final passkeys = Passkeys(session);
    if (get) {
      final now = DateTime.now().toUtc();
      return _json(HttpStatus.ok, {
        'invites': [
          for (final invite in await passkeys.listInvites())
            _invite(invite, now),
        ],
      });
    }
    if (request.method != Method.post) return _notAllowed();
    if (!_ownOrigin(pod, request)) {
      return _json(HttpStatus.forbidden, {'error': 'bad_origin'});
    }
    final body = await readJson(request);
    final note = body?['note'];
    final account = body?['accountId'];
    UuidValue? accountId;
    if (account is String) {
      try {
        accountId = UuidValue.withValidation(account);
      } on FormatException {
        return _json(HttpStatus.badRequest, {'error': 'bad_request'});
      }
    }
    if (note is! String || (account != null && accountId == null)) {
      return _json(HttpStatus.badRequest, {'error': 'bad_request'});
    }
    try {
      final created = await passkeys.createInvite(
        note: note,
        accountId: accountId,
        createdBy: admin.id,
      );
      log(
        'Admin ${admin.githubLogin} made invite ${created.invite.id!.uuid}'
        '${accountId == null ? '' : ' for account ${accountId.uuid}'}',
      );
      // The code is in the fragment, so no server log holds it. The answer
      // shows the link one time (GH53-AC12).
      return _json(HttpStatus.ok, {
        'invite': _invite(created.invite, DateTime.now().toUtc()),
        'link': publicOrigin(pod)
            .replace(path: '/invite', fragment: created.code)
            .toString(),
      });
    } on ArgumentError {
      return _json(HttpStatus.badRequest, {'error': 'bad_note'});
    } on PasskeyRefused {
      return _json(HttpStatus.notFound, {'error': 'not_found'});
    }
  }
  final cancel = _cancelInvitePath.firstMatch(path);
  if (cancel != null) {
    if (request.method != Method.post) return _notAllowed();
    if (!_ownOrigin(pod, request)) {
      return _json(HttpStatus.forbidden, {'error': 'bad_origin'});
    }
    final result = await Passkeys(session)
        .cancelInvite(UuidValue.withValidation(cancel[1]!));
    if (result == null) {
      return _json(HttpStatus.notFound, {'error': 'not_found'});
    }
    final invite = result.invite;
    if (!result.canceled) {
      // Used or canceled before: nothing changed, so the log says nothing.
      return _json(HttpStatus.conflict, {
        'error': 'not_open',
        'invite': _invite(invite, DateTime.now().toUtc()),
      });
    }
    log('Admin ${admin.githubLogin} canceled invite ${invite.id!.uuid}');
    return _json(HttpStatus.ok, {
      'invite': _invite(invite, DateTime.now().toUtc()),
    });
  }
  return _json(HttpStatus.notFound, {'error': 'not_found'});
}

bool _ownOrigin(Serverpod pod, Request request) =>
    request.headers['origin']?.firstOrNull == adminOrigin(pod).toString();

/// An invite as the admin site shows it (GH53-AC12). Never the code or its
/// hash.
Map<String, Object?> _invite(InviteRow invite, DateTime now) => {
  'id': invite.id!.uuid,
  'note': invite.note,
  'accountId': invite.accountId?.uuid,
  'createdAt': _time(invite.createdAt),
  'expiresAt': _time(invite.expiresAt),
  'state': invite.usedAt != null
      ? 'used'
      : invite.canceledAt != null
      ? 'canceled'
      : invite.expiresAt.isAfter(now)
      ? 'open'
      : 'expired',
};

Response _notAllowed() =>
    _json(HttpStatus.methodNotAllowed, {'error': 'method_not_allowed'});

/// One page of accounts by created time, then id (GH13-AC10, GH13-AC13).
/// The cursor is the last row's created time and id. Returns null for a
/// bad cursor.
Future<Map<String, Object?>?> _accounts(
  Session session,
  String? cursor,
  int pageSize,
) async {
  DateTime? afterTime;
  String? afterId;
  if (cursor != null) {
    try {
      final parts = utf8
          .decode(base64Url.decode(base64Url.normalize(cursor)))
          .split('|');
      if (parts.length != 2) return null;
      afterTime = DateTime.parse(parts[0]).toUtc();
      afterId = UuidValue.withValidation(parts[1]).uuid;
    } on FormatException {
      return null;
    }
  }
  final rows = await session.db.unsafeQuery(
    'SELECT a.id::text, a."githubLogin", a."createdAt", '
    '(SELECT count(*) FROM link l WHERE l."accountId" = a.id '
    'AND l."deletedAt" IS NULL), '
    '(SELECT count(*) FROM client c WHERE c."accountId" = a.id '
    'AND c."revokedAt" IS NULL), a."displayName" '
    'FROM account a '
    'WHERE @time::timestamp IS NULL '
    'OR (a."createdAt", a.id) > (@time::timestamp, @id::uuid) '
    'ORDER BY a."createdAt", a.id LIMIT @limit',
    parameters: QueryParameters.named({
      'time': afterTime,
      'id': afterId,
      'limit': pageSize + 1,
    }),
  );
  final page = rows.take(pageSize).toList();
  final accounts = [
    for (final row in page)
      {
        'id': row[0],
        'githubLogin': row[1],
        'displayName': row[5],
        'createdAt': _time(row[2] as DateTime?),
        'links': row[3],
        'clients': row[4],
      },
  ];
  String? next;
  if (rows.length > pageSize) {
    final last = page.last;
    next = base64Url
        .encode(utf8.encode('${_time(last[2] as DateTime?)}|${last[0]}'))
        .replaceAll('=', '');
  }
  return {'accounts': accounts, 'cursor': next};
}

/// The clients of [accountId] (GH13-AC11). The rows hold no token, hash, or
/// link.
Future<List<Map<String, Object?>>> _clients(
  Session session,
  UuidValue accountId, {
  UuidValue? only,
}) async {
  final clients = await ClientRow.db.find(
    session,
    where: (t) => only == null
        ? t.accountId.equals(accountId)
        : t.accountId.equals(accountId) & t.id.equals(only),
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
    for (final c in clients)
      {
        'id': c.id!.uuid,
        'label': c.label,
        'createdAt': _time(c.createdAt),
        'lastUsedAt': _time(byClient[c.id!.uuid]),
        'revokedAt': _time(c.revokedAt),
      },
  ];
}

String? _time(DateTime? time) => time?.toUtc().toIso8601String();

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
  final row = await WebSessions(session, scope: adminSessionScope).find(value);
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
