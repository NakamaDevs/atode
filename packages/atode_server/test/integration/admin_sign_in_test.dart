@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/admin/admin_server.dart';
import 'package:atode_server/src/auth/github_sign_in.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';
import 'test_tools/stub_github.dart';

/// One response, read without following redirects.
typedef Reply = ({
  int status,
  Uri? location,
  List<Cookie> cookies,
  String body,
  HttpHeaders headers,
});

void main() {
  late StubGitHub github;
  late Serverpod pod;
  late HttpClient http;
  final warnings = <String>[];

  const adminId = 2001;
  const userId = 3001;

  setUpAll(() async {
    github = await StubGitHub.start();
    GitHubSignInConfig stub(Uri origin, Set<int> allowed) => GitHubSignInConfig(
      clientId: StubGitHub.clientId,
      clientSecret: StubGitHub.clientSecret,
      webBase: github.url,
      apiBase: github.url,
      allowedIds: allowed,
      publicOrigin: origin,
    );
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      signInConfig: (origin) => stub(origin, {adminId, userId}),
      adminSignInConfig: (origin) => stub(origin, {adminId}),
      signInWarning: warnings.add,
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await github.close();
  });

  setUp(() async {
    await resetAccounts(pod);
    warnings.clear();
  });

  /// The admin port, at [::1] as serverUri (#45).
  Uri admin(String pathAndQuery) =>
      Uri.parse('http://[::1]:${pod.webServer.port}$pathAndQuery');

  Future<Reply> send(
    String method,
    Uri url, {
    List<Cookie> cookies = const [],
  }) async {
    final request = await http.openUrl(method, url);
    request.followRedirects = false;
    request.cookies.addAll(cookies);
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    final location = response.headers.value(HttpHeaders.locationHeader);
    return (
      status: response.statusCode,
      location: location == null ? null : Uri.parse(location),
      cookies: response.cookies,
      body: body,
      headers: response.headers,
    );
  }

  Cookie? cookie(Reply reply, String name) =>
      reply.cookies.where((c) => c.name == name).firstOrNull;

  Future<void> makeAccount(int id, String login) async {
    final session = await pod.createSession();
    try {
      await Accounts(session)
          .findOrCreate(githubUserId: id, githubLogin: login);
    } finally {
      await session.close();
    }
  }

  /// Runs the admin sign-in for the GitHub user [id].
  Future<Reply> signIn(int id, String login) async {
    github
      ..userId = id
      ..login = login;
    final start = await send('GET', admin('/auth/github/start'));
    expect(start.status, HttpStatus.found);
    final oauth = cookie(start, adminOauthCookie)!;
    final authorize = start.location!;
    github
      ..expectedChallenge = authorize.queryParameters['code_challenge']
      ..expectedRedirectUri = authorize.queryParameters['redirect_uri'];
    final state = authorize.queryParameters['state']!;
    return send(
      'GET',
      admin('/auth/github/callback?code=${github.code}&state=$state'),
      cookies: [Cookie(oauth.name, oauth.value)],
    );
  }

  test('GH13-AC20: start redirects to GitHub with the admin callback, '
      'state, and PKCE', () async {
    final reply = await send('GET', admin('/auth/github/start'));
    expect(reply.status, HttpStatus.found);
    final query = reply.location!.queryParameters;
    expect(
      query['redirect_uri'],
      'http://localhost:${pod.webServer.port}/auth/github/callback',
    );
    expect(query['state'], hasLength(43));
    expect(query['code_challenge_method'], 'S256');
    final oauth = cookie(reply, adminOauthCookie)!;
    expect(oauth.httpOnly, isTrue);
    expect(cookie(reply, oauthCookie), isNull);
  });

  test('GH13-AC21: an admin with an account gets an admin session', () async {
    await makeAccount(adminId, 'grace');
    final reply = await signIn(adminId, 'grace');
    expect(reply.status, HttpStatus.found);
    expect(reply.location.toString(), '/');
    final session = cookie(reply, adminSessionCookie)!;
    expect(session.value, hasLength(43));
    expect(session.httpOnly, isTrue);
    expect(session.secure, isTrue);
    expect(session.path, '/');
    expect(session.sameSite, SameSite.strict);
    expect(cookie(reply, sessionCookie), isNull);
  });

  test('GH13-AC21: an id that is not on the admin list gets no session and '
      'no account', () async {
    final reply = await signIn(userId, 'ada');
    expect(reply.status, HttpStatus.found);
    expect(reply.location.toString(), '/?signin=not-admin');
    expect(cookie(reply, adminSessionCookie), isNull);
    final session = await pod.createSession();
    try {
      final count = await session.db.unsafeQuery(
        'SELECT count(*) FROM account',
      );
      expect(count.single.single, 0);
    } finally {
      await session.close();
    }
  });

  test('GH13-AC21: an admin without an account gets no session', () async {
    final reply = await signIn(adminId, 'grace');
    expect(reply.location.toString(), '/?signin=not-admin');
    expect(cookie(reply, adminSessionCookie), isNull);
  });

  test('GH13-AC21: a stale callback fails and logs why', () async {
    final reply = await send(
      'GET',
      admin('/auth/github/callback?code=stale&state=stale'),
    );
    expect(reply.location.toString(), '/?signin=failed');
    expect(warnings, ['GitHub sign-in failed: no state cookie']);
  });

  test(
    'GH13-AC6: no admin session, or a public session, is signed out',
    () async {
      await makeAccount(adminId, 'grace');
      final none = await send('GET', admin('/admin/api/accounts'));
      expect(none.status, HttpStatus.unauthorized);
      expect(jsonDecode(none.body), {
        'error': 'signed_out',
        'signIn': '/auth/github/start',
      });
      final public = await send(
        'GET',
        admin('/admin/api/accounts'),
        cookies: [Cookie(sessionCookie, 'x' * 43)],
      );
      expect(public.status, HttpStatus.unauthorized);
      final unknown = await send(
        'GET',
        admin('/admin/api/accounts'),
        cookies: [Cookie(adminSessionCookie, 'x' * 43)],
      );
      expect(unknown.status, HttpStatus.unauthorized);
    },
  );

  /// Runs the public sign-in for [id] and returns its atode_session value.
  Future<String> publicSignIn(int id, String login) async {
    github
      ..userId = id
      ..login = login;
    final start = await send('GET', serverUri(pod, '/auth/github/start'));
    final oauth = cookie(start, oauthCookie)!;
    final authorize = start.location!;
    github
      ..expectedChallenge = authorize.queryParameters['code_challenge']
      ..expectedRedirectUri = authorize.queryParameters['redirect_uri'];
    final state = authorize.queryParameters['state']!;
    final reply = await send(
      'GET',
      serverUri(pod, '/auth/github/callback?code=${github.code}&state=$state'),
      cookies: [Cookie(oauth.name, oauth.value)],
    );
    return cookie(reply, sessionCookie)!.value;
  }

  test('GH13-AC6: a real public session does not open the admin port, and '
      'an admin session does not open the public app', () async {
    await makeAccount(adminId, 'grace');
    final public = await publicSignIn(adminId, 'grace');
    final reply = await send(
      'GET',
      admin('/admin/api/accounts'),
      cookies: [Cookie(adminSessionCookie, public)],
    );
    expect(reply.status, HttpStatus.unauthorized);

    final signedIn = await signIn(adminId, 'grace');
    final adminValue = cookie(signedIn, adminSessionCookie)!.value;
    final session = await pod.createSession();
    try {
      expect(await WebSessions(session).find(adminValue), isNull);
      expect(await WebSessions(session).find(public), isNotNull);
      expect(
        await WebSessions(session, scope: adminSessionScope).find(adminValue),
        isNotNull,
      );
    } finally {
      await session.close();
    }
  });

  test(
    'GH13-AC22: the public port has no admin sign-in or admin route',
    () async {
      await makeAccount(adminId, 'grace');
      final signedIn = await signIn(adminId, 'grace');
      final value = cookie(signedIn, adminSessionCookie)!.value;
      final reply = await send(
        'GET',
        serverUri(pod, '/admin/api/accounts'),
        cookies: [Cookie(adminSessionCookie, value)],
      );
      expect(reply.status, isNot(HttpStatus.ok));
      expect(reply.body, isNot(contains('grace')));
      final start = await send('GET', serverUri(pod, '/auth/github/start'));
      expect(cookie(start, adminOauthCookie), isNull);
      expect(cookie(start, oauthCookie), isNotNull);
    },
  );
}
