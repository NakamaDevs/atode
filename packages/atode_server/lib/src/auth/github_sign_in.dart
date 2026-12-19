import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

import '../accounts/accounts.dart';
import '../accounts/web_sessions.dart';
import '../generated/protocol.dart';
import 'public_origin.dart';

/// The sign-in settings of the GitHub OAuth App (M8).
final class GitHubSignInConfig {
  const GitHubSignInConfig({
    required this.clientId,
    required this.clientSecret,
    required this.webBase,
    required this.apiBase,
    required this.allowedIds,
    required this.publicOrigin,
  });

  /// The OAuth App's client id and secret. Null before the owner creates
  /// the app.
  final String? clientId;
  final String? clientSecret;

  /// `https://github.com` and `https://api.github.com`, or a stub in tests.
  final Uri webBase;
  final Uri apiBase;

  /// The GitHub user ids that may create an account. For the admin
  /// sign-in (#13), the admin list: ids that may get an admin session.
  final Set<int> allowedIds;

  /// The origin of the sign-in: the server's public origin, such as
  /// `https://atode.nakamadevs.com`, or the admin origin (#13).
  final Uri publicOrigin;

  bool get configured =>
      (clientId?.isNotEmpty ?? false) && (clientSecret?.isNotEmpty ?? false);

  /// The callback URL registered in the OAuth App.
  Uri get redirectUri => publicOrigin.replace(path: '/auth/github/callback');
}

final _github = Uri.parse('https://github.com');
final _githubApi = Uri.parse('https://api.github.com');

/// Reads the sign-in settings from the `githubClientId` and
/// `githubClientSecret` passwords and from [environment].
///
/// `ATODE_ALLOWED_GITHUB_IDS` is the allowlist. `ATODE_GITHUB_WEB_URL` and
/// `ATODE_GITHUB_API_URL` point at a stub GitHub, and only the test and
/// development run modes take them. Throws [StateError] on a bad setting.
///
/// The admin sign-in (#13) passes its own password names and its own id
/// list.
GitHubSignInConfig readSignInConfig(
  String? Function(String name) getPassword,
  Map<String, String> environment, {
  required String runMode,
  required Uri publicOrigin,
  String clientIdPassword = 'githubClientId',
  String clientSecretPassword = 'githubClientSecret',
  String allowedIdsVariable = 'ATODE_ALLOWED_GITHUB_IDS',
}) {
  Uri base(String name, Uri real) {
    final value = environment[name];
    if (value == null || value.isEmpty) return real;
    if (runMode != 'test' && runMode != 'development') {
      throw StateError(
        '$name points sign-in at another GitHub. Only the test and '
        'development run modes take it, not $runMode.',
      );
    }
    return Uri.parse(value);
  }

  return GitHubSignInConfig(
    clientId: getPassword(clientIdPassword),
    clientSecret: getPassword(clientSecretPassword),
    webBase: base('ATODE_GITHUB_WEB_URL', _github),
    apiBase: base('ATODE_GITHUB_API_URL', _githubApi),
    allowedIds: parseGitHubIds(
      environment[allowedIdsVariable],
      name: allowedIdsVariable,
    ),
    publicOrigin: publicOrigin,
  );
}

/// Parses a comma-separated list of numeric GitHub user ids.
///
/// Throws [StateError], naming [name], when an entry is not a positive
/// integer. A login in the list would let in whoever claims it later.
Set<int> parseGitHubIds(String? value, {required String name}) {
  if (value == null || value.trim().isEmpty) return const {};
  final ids = <int>{};
  for (final entry in value.split(',')) {
    final text = entry.trim();
    final id = RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(text)
        ? int.tryParse(text)
        : null;
    if (id == null) {
      throw StateError(
        '$name must be a comma-separated list of numeric GitHub user ids, '
        'not "$text". Find the id of a login with '
        '`gh api users/<login> --jq .id`.',
      );
    }
    ids.add(id);
  }
  return ids;
}

/// The cookie that holds `state` and the PKCE verifier during sign-in.
const oauthCookie = 'atode_oauth';

/// The cookie of a signed-in web app session.
const sessionCookie = 'atode_session';

/// The two cookie names of one sign-in: the public web app's, or the admin
/// site's (#13). Cookies are not isolated by port, so they must differ.
typedef SignInCookies = ({String oauth, String session});

/// The cookies of the public web app.
const publicCookies = (oauth: oauthCookie, session: sessionCookie);

/// Picks the account that a GitHub [user] signs in to, or returns null to
/// refuse the sign-in. It may create the account.
typedef AccountChooser = Future<UuidValue?> Function(
  Session session,
  GitHubSignInConfig config,
  ({int id, String login}) user,
);

/// The public web app's rule (M8-AC9): a known account, or an allowlisted
/// id that gets a new account.
Future<UuidValue?> publicAccount(
  Session session,
  GitHubSignInConfig config,
  ({int id, String login}) user,
) async {
  final known = await AccountRow.db.findFirstRow(
    session,
    where: (t) => t.githubUserId.equals(user.id),
  );
  if (known == null && !config.allowedIds.contains(user.id)) return null;
  final account = await Accounts(session)
      .findOrCreate(githubUserId: user.id, githubLogin: user.login);
  return account.id;
}

/// A GitHub sign-in that does not end in a web session (GH-53): the
/// sign-in of a pending hand-off, or "Add GitHub sign-in" of a passkey
/// account. `/auth/github/start?for=<name>` starts it.
///
/// `start` returns a short text that the state cookie carries to the
/// callback, or null to refuse the start. It has only base64url
/// characters. `finish` gets the GitHub user and that text, and returns
/// the location that the browser goes to.
typedef SignInBranch = ({
  Future<String?> Function(Session session, Request request) start,
  Future<String> Function(
    Session session,
    Request request,
    GitHubSignInConfig config,
    ({int id, String login}) user,
    String argument,
  )
  finish,
});

/// The pages that a sign-in can go back to, each with the name that the
/// state cookie carries (GH105-AC4). `/auth/github/start?return=<path>`
/// takes only these paths, so a link can never send a person to another
/// place after the sign-in.
const publicReturnPages = {'delete-account': '/delete-account'};

final _branchText = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

const _oauthLifetime = Duration(minutes: 10);
const _githubTimeout = Duration(seconds: 10);

/// The `/auth/github/start` and `/auth/github/callback` routes, as a
/// middleware in front of the Serverpod endpoints (M8-AC7 to AC12).
///
/// [config] is called once, at the first request, when the server knows
/// its port. [warn] gets one line for each sign-in that GitHub refused or
/// that failed on the way, so the owner can see why in the server log. It
/// defaults to standard error. The line never holds a code, a token, or the
/// client secret.
///
/// The admin site (#13) passes its own [cookies], [chooseAccount],
/// [refused] location, and [origin] for the sign-out check. The defaults
/// are the public web app's.
Middleware gitHubSignIn(
  Serverpod pod,
  GitHubSignInConfig Function() config, {
  Random? random,
  void Function(String message)? warn,
  SignInCookies cookies = publicCookies,
  AccountChooser chooseAccount = publicAccount,
  String refused = '/?signin=not-invited',
  Uri Function()? origin,
  String sessionScope = '',
  Map<String, SignInBranch> branches = const {},
  Map<String, String> returnPages = const {},
}) {
  final source = random ?? Random.secure();
  final log = warn ?? (message) => stderr.writeln('WARNING $message');
  GitHubSignInConfig? resolved;
  return (next) => (request) async {
    final path = request.url.path;
    if (path == signOutPath) {
      return _signOut(
        pod,
        request,
        cookies.session,
        (origin ?? () => publicOrigin(pod))(),
        sessionScope,
      );
    }
    if (path != '/auth/github/start' && path != '/auth/github/callback') {
      return next(request);
    }
    if (request.method != Method.get) {
      return Response(HttpStatus.methodNotAllowed);
    }
    final settings = resolved ??= config();
    if (!settings.configured) {
      return Response(
        HttpStatus.serviceUnavailable,
        body: Body.fromString('Sign-in is not configured.'),
        headers: _noStore(const []),
      );
    }
    if (path == '/auth/github/start') {
      final name = request.url.queryParameters['for'];
      if (name == null) {
        final wanted = request.url.queryParameters['return'];
        return _start(
          settings,
          source,
          cookies,
          branch: returnPages.entries
              .where((page) => page.value == wanted)
              .firstOrNull
              ?.key,
        );
      }
      final branch = branches[name];
      if (branch == null) return Response.notFound(headers: _noStore(const []));
      final session = await pod.createSession(enableLogging: false);
      try {
        final argument = await branch.start(session, request);
        if (argument == null || !_branchText.hasMatch(argument)) {
          return Response.found(
            Uri.parse('/?signin=failed'),
            headers: _noStore(const []),
          );
        }
        return _start(settings, source, cookies, branch: '$name.$argument');
      } finally {
        await session.close();
      }
    }
    return _callback(
      branches,
      returnPages,
      pod,
      settings,
      request,
      source,
      log,
      cookies,
      chooseAccount,
      refused,
      sessionScope,
    );
  };
}

Response _start(
  GitHubSignInConfig config,
  Random random,
  SignInCookies cookies, {
  String? branch,
}) {
  final state = _randomText(random);
  final verifier = _randomText(random);
  final challenge = base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');
  final authorize = config.webBase.replace(
    path: '/login/oauth/authorize',
    queryParameters: {
      'client_id': config.clientId,
      'redirect_uri': config.redirectUri.toString(),
      'state': state,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'scope': '',
    },
  );
  return Response.found(
    authorize,
    headers: _noStore([
      _cookie(
        cookies.oauth,
        branch == null ? '$state.$verifier' : '$state.$verifier.$branch',
        path: '/auth/github',
        sameSite: 'Lax',
        maxAge: _oauthLifetime,
      ),
    ]),
  );
}

Future<Response> _callback(
  Map<String, SignInBranch> branches,
  Map<String, String> returnPages,
  Serverpod pod,
  GitHubSignInConfig config,
  Request request,
  Random random,
  void Function(String message) warn,
  SignInCookies cookies,
  AccountChooser chooseAccount,
  String refusedLocation,
  String sessionScope,
) async {
  final clearOauth = _cookie(
    cookies.oauth,
    '',
    path: '/auth/github',
    sameSite: 'Lax',
    maxAge: Duration.zero,
  );
  Response redirect(String location, [List<String> cookies = const []]) =>
      Response.found(
        Uri.parse(location),
        headers: _noStore([clearOauth, ...cookies]),
      );
  final query = request.url.queryParameters;
  final stored = request.headers.cookie?.cookies
      .where((c) => c.name == cookies.oauth)
      .firstOrNull
      ?.value;
  final parts = stored?.split('.');
  // Two parts, or three with the name of a page to go back to, or four
  // with a branch. The list decides again here: the cookie is not trusted.
  final page = parts?.length == 3 ? returnPages[parts![2]] : null;
  Response failed() => redirect('${page ?? '/'}?signin=failed');

  final state = query['state'];
  final code = query['code'];
  // Each refusal logs its reason, never a value from the request (#43). A
  // stale callback URL, for example a tab that the browser restored, has
  // no state cookie.
  final String? refused;
  if (query.containsKey('error')) {
    final error = _errorCode(query['error']);
    refused = 'GitHub sent error ${error == 'none' ? '(unknown)' : error}';
  } else if (state == null || code == null) {
    refused = 'no code or state in the callback';
  } else if (parts == null ||
      (parts.length != 2 && parts.length != 4 && page == null)) {
    refused = 'no state cookie';
  } else if (parts.length == 4 && !branches.containsKey(parts[2])) {
    refused = 'unknown sign-in branch';
  } else if (!_sameText(parts[0], state)) {
    refused = 'state mismatch';
  } else {
    refused = null;
  }
  if (refused != null) {
    warn('GitHub sign-in failed: $refused');
    return failed();
  }

  final ({int id, String login}) user;
  try {
    // The checks above make both non-null.
    user = await _fetchUser(config, code: code!, verifier: parts![1]);
  } on _GitHubRefused catch (error) {
    warn('GitHub sign-in failed: ${error.reason}');
    return failed();
  } on Object catch (error) {
    warn('GitHub sign-in failed: ${error.runtimeType}');
    return failed();
  }

  final session = await pod.createSession(enableLogging: false);
  try {
    if (parts.length == 4) {
      // No web session: the branch decides where the browser goes.
      final location = await branches[parts[2]]!.finish(
        session,
        request,
        config,
        user,
        parts[3],
      );
      return redirect(location);
    }
    final accountId = await chooseAccount(session, config, user);
    if (accountId == null) {
      return redirect(
        page == null
            ? refusedLocation
            : '$page?${Uri.parse(refusedLocation).query}',
      );
    }
    final value = await WebSessions(
      session,
      random: random,
      scope: sessionScope,
    ).create(accountId);
    return redirect(page ?? '/', [
      _cookie(
        cookies.session,
        value,
        path: '/',
        sameSite: 'Strict',
        maxAge: sessionScope.isEmpty ? sessionIdleLimit : sessionLifetime,
      ),
    ]);
  } finally {
    await session.close();
  }
}

/// Exchanges [code] for an access token, and reads the GitHub user with
/// it. Throws [_GitHubRefused] when GitHub refuses either call.
Future<({int id, String login})> _fetchUser(
  GitHubSignInConfig config, {
  required String code,
  required String verifier,
}) async {
  final http = HttpClient()..connectionTimeout = _githubTimeout;
  try {
    final exchange = await http
        .postUrl(config.webBase.replace(path: '/login/oauth/access_token'))
        .timeout(_githubTimeout);
    exchange.headers
      ..contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      )
      ..set(HttpHeaders.acceptHeader, 'application/json');
    exchange.write(
      Uri(
        queryParameters: {
          'client_id': config.clientId,
          'client_secret': config.clientSecret,
          'code': code,
          'redirect_uri': config.redirectUri.toString(),
          'code_verifier': verifier,
        },
      ).query,
    );
    final tokenJson = await _readJson(exchange, 'the token exchange');
    final accessToken = tokenJson['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw _GitHubRefused(
        'the token exchange returned no access token '
        '(error: ${_errorCode(tokenJson['error'])})',
      );
    }

    final userRequest = await http
        .getUrl(config.apiBase.replace(path: '/user'))
        .timeout(_githubTimeout);
    userRequest.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $accessToken')
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set('X-GitHub-Api-Version', '2022-11-28')
      ..set(HttpHeaders.userAgentHeader, 'atode-server');
    final userJson = await _readJson(userRequest, 'GET /user');
    final id = userJson['id'];
    final login = userJson['login'];
    if (id is! int || id <= 0 || login is! String || login.isEmpty) {
      throw const _GitHubRefused('GET /user returned no id or login');
    }
    return (id: id, login: login);
  } finally {
    http.close(force: true);
  }
}

Future<Map<String, Object?>> _readJson(
  HttpClientRequest request,
  String what,
) async {
  final response = await request.close().timeout(_githubTimeout);
  final text = await utf8.decoder.bind(response).join().timeout(_githubTimeout);
  if (response.statusCode != HttpStatus.ok) {
    throw _GitHubRefused('$what answered ${response.statusCode}');
  }
  final json = jsonDecode(text);
  if (json is! Map<String, Object?>) {
    throw _GitHubRefused('$what did not return a JSON object');
  }
  return json;
}

/// A sign-in that GitHub refused, with a reason that is safe to log.
final class _GitHubRefused implements Exception {
  const _GitHubRefused(this.reason);
  final String reason;
}

/// GitHub's OAuth error code, such as `bad_verification_code`, or `none`.
/// Anything that is not a short code is not logged.
String _errorCode(Object? error) =>
    error is String && RegExp(r'^[a-z_]{1,64}$').hasMatch(error)
    ? error
    : 'none';

/// Sets the public web app's session cookie again, with the same value and
/// a new `Max-Age`, when the request moved the last use of its session
/// (GH54-AC21). So the cookie of a person who uses the web app does not
/// end. Any other answer goes out as it is.
Middleware renewSessionCookie() =>
    (next) => (request) async {
      final value = request.headers.cookie?.cookies
          .where((c) => c.name == sessionCookie)
          .firstOrNull
          ?.value;
      if (value == null || value.isEmpty) return next(request);
      final renewal = SessionRenewal();
      final result = await trackSessionRenewal(
        renewal,
        () async => next(request),
      );
      if (!renewal.renewed || result is! Response) return result;
      return result.copyWith(
        headers: result.headers.transform((headers) {
          headers['set-cookie'] = [
            ...?result.headers['set-cookie'],
            _cookie(
              sessionCookie,
              value,
              path: '/',
              sameSite: 'Strict',
              maxAge: sessionIdleLimit,
            ),
          ];
        }),
      );
    };

/// The path of the web app's sign-out form (M10-AC7).
const signOutPath = '/auth/sign-out';

/// Ends the session of the cookie and clears the cookie (M10-AC7). The
/// request must come from the web app's own origin. Sign-out works with or
/// without an OAuth App.
Future<Response> _signOut(
  Serverpod pod,
  Request request,
  String cookieName,
  Uri expectedOrigin,
  String sessionScope,
) async {
  if (request.method != Method.post) {
    return Response(HttpStatus.methodNotAllowed, headers: _noStore(const []));
  }
  final origin = request.headers['origin']?.firstOrNull;
  if (origin != expectedOrigin.toString()) {
    return Response(
      HttpStatus.forbidden,
      body: Body.fromString('Sign out from the Atode web app.'),
      headers: _noStore(const []),
    );
  }
  final value = request.headers.cookie?.cookies
      .where((c) => c.name == cookieName)
      .firstOrNull
      ?.value;
  if (value != null && value.isNotEmpty) {
    final session = await pod.createSession(enableLogging: false);
    try {
      await WebSessions(session, scope: sessionScope).delete(value);
    } finally {
      await session.close();
    }
  }
  return Response.seeOther(
    Uri.parse('/'),
    headers: _noStore([
      _cookie(
        cookieName,
        '',
        path: '/',
        sameSite: 'Strict',
        maxAge: Duration.zero,
      ),
    ]),
  );
}

/// 32 random bytes as base64url without padding: 43 characters.
String _randomText(Random random) => base64Url
    .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
    .replaceAll('=', '');

String _cookie(
  String name,
  String value, {
  required String path,
  required String sameSite,
  required Duration maxAge,
}) =>
    '$name=$value; Path=$path; Max-Age=${maxAge.inSeconds}; HttpOnly; '
    'Secure; SameSite=$sameSite';

Headers _noStore(List<String> cookies) => Headers.build((headers) {
  headers['cache-control'] = ['no-store'];
  if (cookies.isNotEmpty) headers['set-cookie'] = cookies;
});

/// Compares two strings in time that does not depend on where they differ.
bool _sameText(String a, String b) {
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  var difference = x.length ^ y.length;
  for (var i = 0; i < y.length; i++) {
    difference |= (i < x.length ? x[i] : 0) ^ y[i];
  }
  return difference == 0;
}
