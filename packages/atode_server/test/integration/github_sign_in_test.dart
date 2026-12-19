@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/auth/github_sign_in.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/stub_github.dart';
import 'test_tools/server_address.dart';

/// One response of the Atode server, read without following redirects.
typedef Reply = ({
  int status,
  Uri? location,
  List<Cookie> cookies,
  String body,
});

void main() {
  late StubGitHub github;
  late Serverpod pod;
  late HttpClient http;
  late Uri server;
  final warnings = <String>[];

  const allowed = {1001, 1002};

  setUpAll(() async {
    github = await StubGitHub.start();
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      signInConfig: (publicOrigin) => GitHubSignInConfig(
        clientId: StubGitHub.clientId,
        clientSecret: StubGitHub.clientSecret,
        webBase: github.url,
        apiBase: github.url,
        allowedIds: allowed,
        publicOrigin: publicOrigin,
      ),
      signInWarning: warnings.add,
    );
    server = serverUri(pod, '');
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
    github
      ..userId = 1001
      ..login = 'ada'
      ..failExchange = false
      ..exchanges.clear();
    warnings.clear();
  });

  Future<Reply> get(
    String pathAndQuery, {
    List<Cookie> cookies = const [],
  }) async {
    final request = await http.getUrl(server.resolve(pathAndQuery));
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
    );
  }

  Cookie? cookie(Reply reply, String name) =>
      reply.cookies.where((c) => c.name == name).firstOrNull;

  /// Opens /auth/github/start like a browser and returns the authorize
  /// URL and the atode_oauth cookie.
  Future<(Uri, Cookie)> start([String query = '']) async {
    final reply = await get('/auth/github/start$query');
    expect(reply.status, HttpStatus.found);
    final oauth = cookie(reply, 'atode_oauth')!;
    final authorize = reply.location!;
    github
      ..expectedChallenge = authorize.queryParameters['code_challenge']
      ..expectedRedirectUri = authorize.queryParameters['redirect_uri'];
    return (authorize, oauth);
  }

  /// Runs the whole flow for the stub's current user.
  Future<Reply> signIn([String query = '']) async {
    final (authorize, oauth) = await start(query);
    final state = authorize.queryParameters['state']!;
    return get(
      '/auth/github/callback?code=${github.code}&state=$state',
      cookies: [Cookie(oauth.name, oauth.value)],
    );
  }

  Future<int> count(String table) async {
    final session = await pod.createSession();
    try {
      final result = await session.db.unsafeQuery(
        'SELECT count(*) FROM $table',
      );
      return result.single.single! as int;
    } finally {
      await session.close();
    }
  }

  void expectCleared(Reply reply) {
    final oauth = cookie(reply, 'atode_oauth');
    expect(oauth, isNotNull, reason: 'the callback clears atode_oauth');
    expect(oauth!.value, isEmpty);
    expect(oauth.maxAge, 0);
  }

  test('M8-AC7: start redirects to GitHub with state and PKCE', () async {
    final reply = await get('/auth/github/start');
    expect(reply.status, HttpStatus.found);
    final authorize = reply.location!;
    expect(
      authorize.replace(query: '').toString(),
      '${github.url}/login/oauth/authorize?',
    );
    final query = authorize.queryParameters;
    expect(query['client_id'], StubGitHub.clientId);
    expect(
      query['redirect_uri'],
      'http://localhost:${pod.server.port}/auth/github/callback',
    );
    expect(query['code_challenge_method'], 'S256');
    expect(query['code_challenge'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    expect(query['scope'], '');
    final state = query['state']!;
    expect(base64Url.decode(base64Url.normalize(state)).length, 32);

    final oauth = cookie(reply, 'atode_oauth')!;
    expect(oauth.httpOnly, isTrue);
    expect(oauth.secure, isTrue);
    expect(oauth.sameSite, SameSite.lax);
    expect(oauth.path, '/auth/github');
    expect(oauth.maxAge, 600);
    expect(oauth.value, startsWith('$state.'));

    final again = await get('/auth/github/start');
    expect(again.location!.queryParameters['state'], isNot(state));
  });

  group('M8-AC8: a callback that fails creates nothing', () {
    test('no atode_oauth cookie', () async {
      final (authorize, _) = await start();
      final state = authorize.queryParameters['state']!;
      final reply = await get(
        '/auth/github/callback?code=good-code&state=$state',
      );
      expect(reply.location.toString(), '/?signin=failed');
      expectCleared(reply);
    });

    test('a state that does not match', () async {
      final (_, oauth) = await start();
      final reply = await get(
        '/auth/github/callback?code=good-code&state=forged',
        cookies: [Cookie(oauth.name, oauth.value)],
      );
      expect(reply.location.toString(), '/?signin=failed');
      expectCleared(reply);
      expect(github.exchanges, isEmpty, reason: 'no exchange on a bad state');
    });

    test('an error from GitHub', () async {
      final (authorize, oauth) = await start();
      final state = authorize.queryParameters['state']!;
      final reply = await get(
        '/auth/github/callback?error=access_denied&code=${github.code}'
        '&state=$state',
        cookies: [Cookie(oauth.name, oauth.value)],
      );
      expect(reply.location.toString(), '/?signin=failed');
      expectCleared(reply);
      expect(github.exchanges, isEmpty, reason: 'no exchange after an error');
    });

    test('a failed code exchange', () async {
      github.failExchange = true;
      final reply = await signIn();
      expect(reply.location.toString(), '/?signin=failed');
      expectCleared(reply);
      // The owner can see why in the log, and the log holds no secret.
      expect(warnings, [contains('bad_verification_code')]);
      for (final secret in [StubGitHub.clientSecret, github.code]) {
        expect(warnings.single, isNot(contains(secret)));
      }
    });

    tearDown(() async {
      expect(await count('account'), 0);
      expect(await count('web_session'), 0);
    });
  });

  group('GH43: a callback that fails logs why, with no code or state', () {
    /// The one warning of the callback, checked for leaked values.
    String onlyWarning(List<String> values) {
      expect(warnings, hasLength(1));
      for (final value in values) {
        expect(warnings.single, isNot(contains(value)));
      }
      return warnings.single;
    }

    test('GH43-AC1: no atode_oauth cookie', () async {
      final (authorize, _) = await start();
      final state = authorize.queryParameters['state']!;
      await get('/auth/github/callback?code=stale-code&state=$state');
      expect(
        onlyWarning(['stale-code', state]),
        'GitHub sign-in failed: no state cookie',
      );
    });

    test('GH43-AC2: a state that does not match', () async {
      final (authorize, oauth) = await start();
      await get(
        '/auth/github/callback?code=stale-code&state=forged-state',
        cookies: [Cookie(oauth.name, oauth.value)],
      );
      expect(
        onlyWarning([
          'stale-code',
          'forged-state',
          authorize.queryParameters['state']!,
          oauth.value,
        ]),
        'GitHub sign-in failed: state mismatch',
      );
    });

    test('GH43-AC2: an error from GitHub names only its code', () async {
      final (authorize, oauth) = await start();
      final state = authorize.queryParameters['state']!;
      await get(
        '/auth/github/callback?error=access_denied&state=$state',
        cookies: [Cookie(oauth.name, oauth.value)],
      );
      expect(
        onlyWarning([state, oauth.value]),
        'GitHub sign-in failed: GitHub sent error access_denied',
      );
    });

    test(
      'GH43-AC2: an error code that is not a plain word is not logged',
      () async {
        final (authorize, oauth) = await start();
        final state = authorize.queryParameters['state']!;
        await get(
          '/auth/github/callback?error=%0Afake%20line&state=$state',
          cookies: [Cookie(oauth.name, oauth.value)],
        );
        expect(
          onlyWarning(['fake line', state]),
          'GitHub sign-in failed: GitHub sent error (unknown)',
        );
      },
    );

    test('GH43-AC2: no code', () async {
      final (authorize, oauth) = await start();
      final state = authorize.queryParameters['state']!;
      await get(
        '/auth/github/callback?state=$state',
        cookies: [Cookie(oauth.name, oauth.value)],
      );
      expect(
        onlyWarning([state, oauth.value]),
        'GitHub sign-in failed: no code or state in the callback',
      );
    });
  });

  test('M8-AC9: a user id that is not allowed is not invited', () async {
    github
      ..userId = 9999
      ..login = 'stranger';
    final reply = await signIn();
    expect(reply.location.toString(), '/?signin=not-invited');
    expect(cookie(reply, 'atode_session'), isNull);
    expect(await count('account'), 0);
    expect(await count('web_session'), 0);
  });

  group('GH105-AC4: the page after the sign-in', () {
    const page = '?return=%2Fdelete-account';

    test('a listed path comes back, with a session', () async {
      final reply = await signIn(page);
      expect(reply.location.toString(), '/delete-account');
      expect(cookie(reply, 'atode_session')!.value, isNotEmpty);
      expectCleared(reply);
    });

    for (final wanted in [
      'https://evil.example/',
      '//evil.example',
      r'/\evil.example',
      'https://evil.example/delete-account',
      '/delete-account/../x',
      '/delete-account?next=//evil.example',
      '/delete-account#x',
      '/Delete-account',
      'delete-account',
      '/invite',
      '/',
      '',
    ]) {
      test('"$wanted" goes to /', () async {
        final reply = await signIn(
          '?return=${Uri.encodeQueryComponent(wanted)}',
        );
        expect(reply.location.toString(), '/');
      });
    }

    test('a changed state cookie cannot name a page', () async {
      for (final name in ['/evil', 'evil', '__proto__', '']) {
        final (authorize, oauth) = await start(page);
        final parts = oauth.value.split('.');
        final reply = await get(
          '/auth/github/callback?code=${github.code}'
          '&state=${authorize.queryParameters['state']}',
          cookies: [Cookie(oauth.name, '${parts[0]}.${parts[1]}.$name')],
        );
        expect(reply.location.toString(), '/?signin=failed', reason: name);
        expect(cookie(reply, 'atode_session'), isNull);
      }
    });

    test('GH105-AC5: a failure stays on the page', () async {
      github.failExchange = true;
      final failed = await signIn(page);
      expect(failed.location.toString(), '/delete-account?signin=failed');
      expect(cookie(failed, 'atode_session'), isNull);

      github
        ..failExchange = false
        ..userId = 9999;
      final refused = await signIn(page);
      expect(refused.location.toString(), '/delete-account?signin=not-invited');
      expect(cookie(refused, 'atode_session'), isNull);
    });
  });

  test('M8-AC10: an allowed user gets an account and a session', () async {
    final reply = await signIn();
    expect(reply.status, HttpStatus.found);
    expect(reply.location.toString(), '/');
    expectCleared(reply);

    final session = cookie(reply, 'atode_session')!;
    expect(session.httpOnly, isTrue);
    expect(session.secure, isTrue);
    expect(session.sameSite, SameSite.strict);
    expect(session.path, '/');
    // GH54-AC22: the cookie lasts as long as the idle limit.
    expect(session.maxAge, 30 * 24 * 60 * 60);
    expect(base64Url.decode(base64Url.normalize(session.value)).length, 32);

    final db = await pod.createSession();
    try {
      final account = await AccountRow.db.findFirstRow(
        db,
        where: (t) => t.githubUserId.equals(1001),
      );
      expect(account?.githubLogin, 'ada');
      final rows = await WebSessionRow.db.find(db);
      expect(rows.single.sessionHash, hashToken(session.value));
      expect(rows.single.accountId, account!.id);
      expect(rows.single.lastUsedAt, isNull);
    } finally {
      await db.close();
    }
  });

  group('M8-AC11: a renamed login', () {
    test('the same user id keeps the account and gets the new login', () async {
      await signIn();
      github.login = 'ada-renamed';
      await signIn();
      final db = await pod.createSession();
      try {
        final accounts = await AccountRow.db.find(db);
        expect(accounts, hasLength(1));
        expect(accounts.single.githubLogin, 'ada-renamed');
      } finally {
        await db.close();
      }
    });

    test('another user who claims the old login is not invited', () async {
      await signIn();
      github
        ..userId = 5555
        ..login = 'ada';
      final reply = await signIn();
      expect(reply.location.toString(), '/?signin=not-invited');
      expect(await count('account'), 1);
    });

    test('an allowlist entry that is not a positive integer is refused', () {
      for (final value in ['ada', '1001,ada', '0', '-3', '1.5', '1001,,1002']) {
        expect(
          () => parseGitHubIds(value, name: 'ATODE_ALLOWED_GITHUB_IDS'),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('ATODE_ALLOWED_GITHUB_IDS'),
            ),
          ),
          reason: value,
        );
      }
      expect(parseGitHubIds(' 1001, 1002 ', name: 'x'), {1001, 1002});
      expect(parseGitHubIds(null, name: 'x'), isEmpty);
      expect(parseGitHubIds('', name: 'x'), isEmpty);
    });
  });
}
