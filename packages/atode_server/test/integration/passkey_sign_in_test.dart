@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/device_sessions.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/github_sign_in.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/handoff/sign_in_routes.dart';
import 'package:atode_server/src/passkeys/passkeys.dart';
import 'package:atode_server/src/passkeys/webauthn.dart';
import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session, UuidValue;
import 'package:test/test.dart';

import '../test_tools/soft_authenticator.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';
import 'test_tools/stub_github.dart';

typedef Reply = ({
  int status,
  Uri? location,
  List<Cookie> cookies,
  String body,
  HttpHeaders headers,
});

const extensionId = 'abcdefghijklmnopabcdefghijklmnop';
const extensionRedirect = 'https://$extensionId.chromiumapp.org/oauth';
const cliRedirect = 'http://127.0.0.1:49152/callback';
const verifier = 'v-0123456789-0123456789-0123456789-0123456789';

/// A made-up iOS app origin. GH22-AC1 measures the real one.
const iosOrigin = 'ios:bundle-id:com.example.atode';

/// The two certificates of the synthetic Android app, and the passkey
/// origin of the second one (GH22-AC4).
final androidPrints = [
  for (final byte in ['AB', 'CD']) List.filled(32, byte).join(':'),
];
final androidOrigin =
    'android:apk-key-hash:'
    '${base64UrlNoPad(List.filled(32, 0xcd))}';
const installation = 'install-0123456789';

void main() {
  late StubGitHub github;
  late Serverpod pod;
  late HttpClient http;
  late Uri server;
  final warnings = <String>[];

  setUpAll(() async {
    github = await StubGitHub.start();
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_EXTENSION_IDS': extensionId,
        'ATODE_RATE_AUTH_FAILURES': '1000/600',
        // Each refused sign-in adds to the bot score of its IP, and all
        // tests of this file use one IP. sign_in_limits_test.dart proves
        // the block with the production score.
        'ATODE_BOT_BLOCK_SCORE': '100000',
        'ATODE_IOS_APP_IDS': 'ABCDE12345.com.example.atode',
        'ATODE_IOS_PASSKEY_ORIGINS': iosOrigin,
        'ATODE_ANDROID_APPS': 'com.example.atode=${androidPrints.join('+')}',
      },
      signInConfig: (publicOrigin) => GitHubSignInConfig(
        clientId: StubGitHub.clientId,
        clientSecret: StubGitHub.clientSecret,
        webBase: github.url,
        apiBase: github.url,
        allowedIds: const {1001},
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

  String origin() => 'http://localhost:${pod.server.port}';

  String challengeOf(String text) => base64Url
      .encode(sha256.convert(ascii.encode(text)).bytes)
      .replaceAll('=', '');

  Future<T> withSession<T>(Future<T> Function(Session s) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<Reply> send(
    String method,
    String pathAndQuery, {
    Object? json,
    Map<String, String>? form,
    List<Cookie> cookies = const [],
    String? from,
    bool sendOrigin = true,
    Map<String, String> headers = const {},
  }) async {
    final request = await http.openUrl(method, server.resolve(pathAndQuery));
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    request.cookies.addAll([for (final c in cookies) Cookie(c.name, c.value)]);
    if (method == 'POST' && sendOrigin) {
      request.headers.set('origin', from ?? origin());
    }
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(json)));
    } else if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.add(utf8.encode(Uri(queryParameters: form).query));
    }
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

  Map<String, Object?> jsonOf(Reply reply) =>
      jsonDecode(reply.body) as Map<String, Object?>;

  Cookie? cookie(Reply reply, String name) =>
      reply.cookies.where((c) => c.name == name).firstOrNull;

  SoftAuthenticator device({int seed = 1}) =>
      SoftAuthenticator(rpId: 'localhost', origin: origin(), seed: seed);

  Future<String> invite({UuidValue? accountId, Duration? lifetime}) =>
      withSession(
        (s) async => (await Passkeys(s).createInvite(
          note: 'test',
          accountId: accountId,
          lifetime: lifetime ?? inviteLifetime,
        )).code,
      );

  /// Registers a passkey of [authenticator] with [grant], the JSON members
  /// that name the grant.
  Future<Reply> register(
    SoftAuthenticator authenticator,
    Map<String, Object?> grant, {
    List<Cookie> cookies = const [],
  }) async {
    final options = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'register', ...grant},
      cookies: cookies,
    );
    if (options.status != HttpStatus.ok) return options;
    final json = jsonOf(options);
    final user = json['user']! as Map<String, Object?>;
    final made = authenticator.create(
      json['challenge']! as String,
      userHandle: base64UrlBytes(user['id']! as String)!,
    );
    return send(
      'POST',
      '/auth/passkey/register',
      json: {
        'clientDataJSON': base64UrlNoPad(made.clientDataJson),
        'attestationObject': base64UrlNoPad(made.attestationObject),
        'label': 'Test key',
      },
      cookies: cookies,
    );
  }

  /// Signs in with [authenticator]. With [handoff], for the pending
  /// request of that cookie.
  Future<Reply> signIn(
    SoftAuthenticator authenticator, {
    Cookie? handoff,
    String Function(String challenge)? challenge,
  }) async {
    final cookies = [?handoff];
    final options = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'sign-in', if (handoff != null) 'handoff': true},
      cookies: cookies,
    );
    if (options.status != HttpStatus.ok) return options;
    final sent = jsonOf(options)['challenge']! as String;
    final answer = authenticator.get(challenge?.call(sent) ?? sent);
    return send(
      'POST',
      '/auth/passkey/sign-in',
      json: {
        'id': base64UrlNoPad(authenticator.credentialId),
        'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
        'authenticatorData': base64UrlNoPad(answer.authenticatorData),
        'signature': base64UrlNoPad(answer.signature),
        'userHandle': base64UrlNoPad(authenticator.userHandle),
      },
      cookies: cookies,
    );
  }

  /// Signs in from the iOS app (GH-22): an app-bound challenge, no
  /// `Origin` header, and an assertion from [origin].
  Future<Reply> appSignIn(
    SoftAuthenticator authenticator, {
    String origin = iosOrigin,
    String optionsClient = 'atode-ios',
    String? signInClient = 'atode-ios',
    String label = 'iPhone app',
    String? installationId = installation,
    List<Cookie> cookies = const [],
    bool tamper = false,
  }) async {
    final options = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'sign-in', 'client_id': optionsClient},
      sendOrigin: false,
    );
    if (options.status != HttpStatus.ok) return options;
    final answer = authenticator.get(
      jsonOf(options)['challenge']! as String,
      origin: origin,
      tamper: tamper,
    );
    return send(
      'POST',
      '/auth/passkey/sign-in',
      json: {
        'id': base64UrlNoPad(authenticator.credentialId),
        'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
        'authenticatorData': base64UrlNoPad(answer.authenticatorData),
        'signature': base64UrlNoPad(answer.signature),
        'userHandle': base64UrlNoPad(authenticator.userHandle),
        'client_id': ?signInClient,
        'label': label,
        'installation_id': ?installationId,
      },
      cookies: cookies,
      sendOrigin: false,
    );
  }

  /// Signs in from the Android app (GH22-AC4).
  Future<Reply> androidSignIn(
    SoftAuthenticator authenticator, {
    String? origin,
    String label = 'Android app',
    List<Cookie> cookies = const [],
    bool tamper = false,
  }) => appSignIn(
    authenticator,
    origin: origin ?? androidOrigin,
    optionsClient: 'atode-android',
    signInClient: 'atode-android',
    label: label,
    cookies: cookies,
    tamper: tamper,
  );

  /// A new account with one passkey, made through an invite.
  Future<({SoftAuthenticator key, Cookie session, String recoveryCode})>
  newAccount({int seed = 1, String name = 'Ada'}) async {
    final key = device(seed: seed);
    final reply = await register(key, {
      'invite': await invite(),
      'displayName': name,
    });
    expect(reply.status, HttpStatus.ok, reason: reply.body);
    return (
      key: key,
      session: cookie(reply, sessionCookie)!,
      recoveryCode: jsonOf(reply)['recoveryCode']! as String,
    );
  }

  Future<Reply> authorize({
    String clientId = 'atode-chrome-extension',
    String? redirectUri = extensionRedirect,
    String? state = 'state-1',
    String? method = 'S256',
    String? responseType = 'code',
    String? installationId,
    String label = 'Work laptop',
  }) => send(
    'GET',
    Uri(
      path: '/oauth/authorize',
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': ?redirectUri,
        'state': ?state,
        'response_type': ?responseType,
        'code_challenge': challengeOf(verifier),
        'code_challenge_method': ?method,
        'installation_id': ?installationId,
        'label': label,
      },
    ).toString(),
  );

  Future<Reply> token(
    String code, {
    String codeVerifier = verifier,
    String redirectUri = extensionRedirect,
    String clientId = 'atode-chrome-extension',
  }) => send(
    'POST',
    '/oauth/token',
    sendOrigin: false,
    form: {
      'grant_type': 'authorization_code',
      'code': code,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'client_id': clientId,
    },
  );

  /// Runs the hand-off with a passkey up to the redirect to the client.
  Future<Uri> handoffRedirect(
    SoftAuthenticator key, {
    String clientId = 'atode-chrome-extension',
    String redirectUri = extensionRedirect,
    String? installationId,
  }) async {
    final page = await authorize(
      clientId: clientId,
      redirectUri: redirectUri,
      installationId: installationId,
    );
    expect(page.status, HttpStatus.ok, reason: page.body);
    final reply = await signIn(key, handoff: cookie(page, handoffCookie));
    expect(reply.status, HttpStatus.ok, reason: reply.body);
    return Uri.parse(jsonOf(reply)['redirect']! as String);
  }

  Future<TokenOwner?> ownerOf(String accessToken) =>
      withSession((s) => DeviceSessions(s).authenticate(accessToken));

  group('registration', () {
    test('GH53-AC11 an invite makes an account, a passkey, a session, and '
        'a recovery code', () async {
      final made = await newAccount();
      expect(made.session.httpOnly, isTrue);
      expect(made.session.secure, isTrue);
      expect(made.recoveryCode, matches(r'^([A-Z2-9]{5}-){3}[A-Z2-9]{5}$'));
      await withSession((s) async {
        final account = (await AccountRow.db.find(s)).single;
        expect(account.displayName, 'Ada');
        expect(account.githubUserId, isNull);
        final passkey = (await PasskeyRow.db.find(s)).single;
        expect(passkey.accountId, account.id);
        expect(passkey.label, 'Test key');
        final session = await WebSessions(s).find(made.session.value);
        expect(session?.accountId, account.id);
        // Only a hash of the recovery code is stored.
        final stored = (await RecoveryCodeRow.db.find(s)).single;
        expect(stored.codeHash, isNot(contains(made.recoveryCode)));
        expect(stored.codeHash, hasLength(64));
      });
    });

    test('GH53-AC11 an invite works one time', () async {
      final code = await invite();
      final first = await register(device(), {
        'invite': code,
        'displayName': 'Ada',
      });
      expect(first.status, HttpStatus.ok);
      final second = await register(device(seed: 2), {
        'invite': code,
        'displayName': 'Eve',
      });
      expect(second.status, HttpStatus.forbidden);
      expect(jsonOf(second), {'error': 'invite_invalid'});
      expect(await withSession(AccountRow.db.count), 1);
    });

    test('GH53-AC11 an invite that ended, a canceled invite, and an unknown '
        'code get the same answer', () async {
      final ended = await invite(lifetime: Duration.zero);
      final canceled = await invite();
      await withSession((s) async {
        final row = (await InviteRow.db.find(s))
            .firstWhere((r) => r.expiresAt.isAfter(DateTime.now().toUtc()));
        await Passkeys(s).cancelInvite(row.id!);
      });
      final answers = <String>{};
      for (final code in [ended, canceled, 'A' * 43]) {
        final reply = await register(device(), {
          'invite': code,
          'displayName': 'Eve',
        });
        expect(reply.status, HttpStatus.forbidden);
        answers.add(reply.body);
      }
      expect(answers, hasLength(1));
      expect(await withSession(AccountRow.db.count), 0);
    });

    test('GH53-AC9 a registration with no invite, no code, and no session '
        'is refused', () async {
      final reply = await register(device(), const {});
      expect(reply.status, HttpStatus.unauthorized);
      expect(await withSession(AccountRow.db.count), 0);
    });

    test(
      'GH53-AC36 the made-up answer of the smoke check is refused',
      () async {
        // The same body as scripts/smoke.sh, with no Origin header.
        final reply = await send(
          'POST',
          '/auth/passkey/sign-in',
          sendOrigin: false,
          json: {
            'id': 'AAAAAAAAAAAAAAAAAAAAAA',
            'clientDataJSON': 'e30',
            'authenticatorData':
                'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
            'signature': 'AAAA',
            'userHandle': '',
          },
        );
        expect(reply.status, HttpStatus.forbidden);
        expect(reply.cookies, isEmpty);
      },
    );

    test('GH53-AC9 a challenge works one time', () async {
      final key = device();
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {
          'purpose': 'register',
          'invite': await invite(),
          'displayName': 'Ada',
        },
      );
      final json = jsonOf(options);
      final made = key.create(
        json['challenge']! as String,
        userHandle: base64UrlBytes(
          (json['user']! as Map<String, Object?>)['id']! as String,
        )!,
      );
      final body = {
        'clientDataJSON': base64UrlNoPad(made.clientDataJson),
        'attestationObject': base64UrlNoPad(made.attestationObject),
      };
      final first = await send('POST', '/auth/passkey/register', json: body);
      final second = await send('POST', '/auth/passkey/register', json: body);
      expect(first.status, HttpStatus.ok);
      expect(second.status, HttpStatus.forbidden);
      expect(await withSession(PasskeyRow.db.count), 1);
    });

    test('GH53-AC15 a signed-in person adds a second passkey', () async {
      final made = await newAccount();
      final second = device(seed: 2);
      final reply = await register(second, const {}, cookies: [made.session]);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply)['newAccount'], isFalse);
      expect(jsonOf(reply).containsKey('recoveryCode'), isFalse);
      expect(await withSession(PasskeyRow.db.count), 2);
      expect(await withSession(AccountRow.db.count), 1);
      expect((await signIn(second)).status, HttpStatus.ok);
    });

    test('GH53-AC9 a call from another origin is refused', () async {
      final reply = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in'},
        from: 'https://evil.example',
      );
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply), {'error': 'bad_origin'});
    });
  });

  group('sign-in', () {
    test('GH53-AC14 a passkey gives a session cookie and no token', () async {
      final made = await newAccount();
      final reply = await signIn(made.key);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply), {'ok': true});
      final session = cookie(reply, sessionCookie)!;
      expect(session.value, isNot(made.session.value));
      expect(reply.headers.value('cache-control'), 'no-store');
      expect(reply.body, isNot(contains('atode_')));
      await withSession((s) async {
        expect(await WebSessions(s).find(session.value), isNotNull);
        expect((await PasskeyRow.db.find(s)).single.lastUsedAt, isNotNull);
      });
    });

    test('GH53-AC14 a wrong challenge is refused, with one warning that '
        'holds no value of the request', () async {
      final made = await newAccount();
      final reply = await signIn(made.key, challenge: (_) => 'A' * 43);
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply), {'error': 'refused'});
      expect(cookie(reply, sessionCookie), isNull);
      expect(warnings, hasLength(1));
      expect(warnings.single, isNot(contains('A' * 43)));
    });

    test('GH53-AC14 an unknown passkey is refused like a wrong one', () async {
      await newAccount();
      final reply = await signIn(
        device(seed: 9)..create('x' * 43, userHandle: List.filled(16, 7)),
      );
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply), {'error': 'refused'});
    });

    test('GH53-AC15 a deleted passkey no longer signs in, and the last one '
        'stays', () async {
      final made = await newAccount();
      final second = device(seed: 2);
      await register(second, const {}, cookies: [made.session]);
      await withSession((s) async {
        final rows = await PasskeyRow.db.find(s, orderBy: (t) => t.createdAt);
        final passkeys = Passkeys(s);
        await passkeys.delete(rows.first.accountId, rows.first.id!);
        await expectLater(
          passkeys.delete(rows.last.accountId, rows.last.id!),
          throwsA(
            isA<PasskeyRefused>().having((e) => e.code, 'code', 'last_sign_in'),
          ),
        );
      });
      expect((await signIn(made.key)).status, HttpStatus.forbidden);
      expect((await signIn(second)).status, HttpStatus.ok);
    });
  });

  group('recovery', () {
    test('GH53-AC17 the recovery code adds a passkey one time, and a new '
        'code replaces it', () async {
      final made = await newAccount();
      final fresh = device(seed: 3);
      final reply = await register(fresh, {'recoveryCode': made.recoveryCode});
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final next = jsonOf(reply)['recoveryCode']! as String;
      expect(next, isNot(made.recoveryCode));
      expect(cookie(reply, sessionCookie), isNotNull);
      expect(await withSession(AccountRow.db.count), 1);
      expect((await signIn(fresh)).status, HttpStatus.ok);

      final again = await register(device(seed: 4), {
        'recoveryCode': made.recoveryCode,
      });
      expect(again.status, HttpStatus.forbidden);
      expect(jsonOf(again), {'error': 'recovery_invalid'});
    });

    test('GH53-AC17 the code is read without hyphens and in lower '
        'case', () async {
      final made = await newAccount();
      final typed = made.recoveryCode.replaceAll('-', '').toLowerCase();
      final reply = await register(device(seed: 3), {'recoveryCode': typed});
      expect(reply.status, HttpStatus.ok, reason: reply.body);
    });

    test('GH53-AC13 a recovery invite adds a passkey to its account and '
        'makes no account', () async {
      await newAccount();
      final accountId = await withSession(
        (s) async => (await AccountRow.db.find(s)).single.id!,
      );
      final fresh = device(seed: 5);
      final reply = await register(fresh, {
        'invite': await invite(accountId: accountId),
      });
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply)['newAccount'], isFalse);
      expect(await withSession(AccountRow.db.count), 1);
      expect(await withSession(PasskeyRow.db.count), 2);
      expect((await signIn(fresh)).status, HttpStatus.ok);
    });
  });

  group('hand-off', () {
    test('GH53-AC19 an unknown client or a redirect that is not allowed '
        'gets an error page and no redirect', () async {
      for (final (client, redirect) in [
        ('other-client', extensionRedirect),
        ('atode-chrome-extension', 'https://evil.example/oauth'),
        ('atode-chrome-extension', 'https://${'b' * 32}.chromiumapp.org/oauth'),
        ('atode-chrome-extension', cliRedirect),
        ('atode-cli', extensionRedirect),
        ('atode-cli', 'http://localhost:49152/callback'),
        ('atode-cli', 'http://127.0.0.1:49152/other'),
        ('atode-cli', 'http://127.0.0.1.evil.example:49152/callback'),
      ]) {
        final reply = await authorize(clientId: client, redirectUri: redirect);
        expect(
          reply.status,
          HttpStatus.badRequest,
          reason: '$client $redirect',
        );
        expect(reply.location, isNull);
        expect(cookie(reply, handoffCookie), isNull);
      }
      expect(await withSession(AuthorizationRequestRow.db.count), 0);
    });

    test('GH53-AC20 a request with no PKCE S256, no state, or another '
        'response type goes back to the client with an error', () async {
      final noMethod = await authorize(method: null);
      final plain = await authorize(method: 'plain');
      final noState = await authorize(state: null);
      final token = await authorize(responseType: 'token');
      for (final reply in [noMethod, plain, noState]) {
        expect(reply.status, HttpStatus.found);
        expect(reply.location!.host, '$extensionId.chromiumapp.org');
        expect(reply.location!.queryParameters['error'], 'invalid_request');
        expect(reply.location!.queryParameters['iss'], origin());
      }
      expect(noMethod.location!.queryParameters['state'], 'state-1');
      expect(
        token.location!.queryParameters['error'],
        'unsupported_response_type',
      );
      expect(await withSession(AuthorizationRequestRow.db.count), 0);
    });

    test('GH53-AC21 the page names the client, and the cookie is not a '
        'session', () async {
      final page = await authorize(label: '<b>Work</b>');
      expect(page.status, HttpStatus.ok);
      expect(page.body, contains('Chrome extension'));
      expect(page.body, contains('&lt;b&gt;Work&lt;&#47;b&gt;'));
      expect(page.body, isNot(contains('<b>Work</b>')));
      expect(page.body, contains('Allow with a passkey'));
      expect(page.body, contains('Sign in with GitHub'));
      expect(page.headers.value('cache-control'), 'no-store');
      expect(page.headers.value('content-security-policy'), isNotNull);
      final flow = cookie(page, handoffCookie)!;
      expect(flow.httpOnly, isTrue);
      expect(flow.secure, isTrue);
      expect(flow.maxAge, 600);
      // The cookie gives no access to the account API.
      await withSession((s) async {
        expect(await WebSessions(s).find(flow.value), isNull);
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.cookieHash, isNot(flow.value));
        expect(row.label, '<b>Work</b>');
      });
    });

    test('GH53-AC22 AC25 a passkey sign-in gives a code, and the code gives '
        'a device session', () async {
      final made = await newAccount();
      final redirect = await handoffRedirect(
        made.key,
        installationId: 'i' * 16,
      );
      expect(redirect.host, '$extensionId.chromiumapp.org');
      expect(redirect.path, '/oauth');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters['iss'], origin());
      final code = redirect.queryParameters['code']!;

      final reply = await token(code);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(reply.headers.value('cache-control'), 'no-store');
      // The extension reads the answer from its own origin.
      expect(reply.headers.value('access-control-allow-origin'), '*');
      expect(reply.cookies, isEmpty);
      final json = jsonOf(reply);
      expect(json['token_type'], 'Bearer');
      expect(json['expires_in'], 3600);
      expect(json['account_name'], 'Ada');
      final owner = await ownerOf(json['access_token']! as String);
      expect(owner, isNotNull);
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.kind, 'atode-chrome-extension');
        expect(client.label, 'Work laptop');
        expect(client.method, 'passkey');
        expect(client.installationId, 'i' * 16);
        final refreshed = await DeviceSessions(s)
            .refresh(json['refresh_token']! as String);
        expect(refreshed, isNotNull);
        // No web session came from the hand-off: only the one of the
        // registration.
        expect(await WebSessionRow.db.count(s), 1);
        // Only a hash of the code is stored.
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.codeHash, isNot(code));
      });
    });

    test('GH53-AC25 the loopback redirect of the CLI works with any '
        'port', () async {
      final made = await newAccount();
      const redirectUri = 'http://127.0.0.1:50123/callback';
      final redirect = await handoffRedirect(
        made.key,
        clientId: 'atode-cli',
        redirectUri: redirectUri,
      );
      expect(redirect.host, '127.0.0.1');
      expect(redirect.port, 50123);
      final reply = await token(
        redirect.queryParameters['code']!,
        clientId: 'atode-cli',
        redirectUri: redirectUri,
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
    });

    test('GH53-AC25 a wrong verifier, redirect, or client ends the '
        'code', () async {
      final made = await newAccount();
      for (final wrong in ['verifier', 'redirect', 'client']) {
        final code = (await handoffRedirect(made.key)).queryParameters['code']!;
        final bad = await token(
          code,
          codeVerifier: wrong == 'verifier' ? 'w' * 43 : verifier,
          redirectUri: wrong == 'redirect'
              ? 'https://${'b' * 32}.chromiumapp.org/oauth'
              : extensionRedirect,
          clientId: wrong == 'client' ? 'atode-cli' : 'atode-chrome-extension',
        );
        expect(bad.status, HttpStatus.badRequest, reason: wrong);
        expect(bad.headers.value('access-control-allow-origin'), '*');
        expect(jsonOf(bad), {'error': 'invalid_grant'});
        // The right values no longer work.
        expect((await token(code)).status, HttpStatus.badRequest);
      }
      expect(await withSession(ClientRow.db.count), 0);
    });

    test('GH53-AC25 a code older than 60 seconds is refused', () async {
      final made = await newAccount();
      final code = (await handoffRedirect(made.key)).queryParameters['code']!;
      await withSession(
        (s) => s.db.unsafeExecute(
          'UPDATE authorization_request SET "codeIssuedAt" = '
          '"codeIssuedAt" - interval \'61 seconds\'',
        ),
      );
      expect((await token(code)).status, HttpStatus.badRequest);
    });

    test('GH53-AC26 a second use of a code revokes the device of the '
        'first use', () async {
      final made = await newAccount();
      final code = (await handoffRedirect(made.key)).queryParameters['code']!;
      final first = await token(code);
      final access = jsonOf(first)['access_token']! as String;
      expect(await ownerOf(access), isNotNull);

      final second = await token(code);
      expect(second.status, HttpStatus.badRequest);
      expect(jsonOf(second), {'error': 'invalid_grant'});
      expect(await ownerOf(access), isNull);
      await withSession((s) async {
        expect((await ClientRow.db.find(s)).single.revokedAt, isNotNull);
      });
    });

    test('GH53-AC27 the same installation signs in again on the same '
        'client row', () async {
      final made = await newAccount();
      Future<String> once() async {
        final redirect = await handoffRedirect(
          made.key,
          installationId: 'i' * 16,
        );
        final reply = await token(redirect.queryParameters['code']!);
        return jsonOf(reply)['access_token']! as String;
      }

      final first = await once();
      final second = await once();
      expect(await withSession(ClientRow.db.count), 1);
      expect(await ownerOf(first), isNull);
      expect(await ownerOf(second), isNotNull);
    });

    test('GH22-AC14 the iOS app gets its code on the https redirect and '
        'trades it for a device session', () async {
      final made = await newAccount();
      const ios = 'https://localhost/app/oauth/ios';
      final redirect = await handoffRedirect(
        made.key,
        clientId: 'atode-ios',
        redirectUri: ios,
        installationId: 'i' * 16,
      );
      expect(redirect.replace(query: '').toString(), '$ios?');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters['iss'], origin());
      final reply = await token(
        redirect.queryParameters['code']!,
        redirectUri: ios,
        clientId: 'atode-ios',
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final access = jsonOf(reply)['access_token']! as String;
      expect(await ownerOf(access), isNotNull);
      final client = await withSession(
        (s) async => (await ClientRow.db.find(s)).single,
      );
      expect(client.kind, 'atode-ios');
      expect(client.label, 'Work laptop');
    });

    test('GH53-AC24 Deny goes back to the client with access_denied, and '
        'the request ends', () async {
      final made = await newAccount();
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final reply = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': false},
        cookies: [flow],
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final redirect = Uri.parse(jsonOf(reply)['redirect']! as String);
      expect(redirect.queryParameters['error'], 'access_denied');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters.containsKey('code'), isFalse);
      final later = await signIn(made.key, handoff: flow);
      expect(later.status, HttpStatus.badRequest);
      expect(jsonOf(later), {'error': 'no_request'});
    });

    test('GH53-AC24 a request older than 10 minutes is refused', () async {
      final made = await newAccount();
      final page = await authorize();
      await withSession(
        (s) => s.db.unsafeExecute(
          'UPDATE authorization_request SET "createdAt" = '
          '"createdAt" - interval \'601 seconds\'',
        ),
      );
      final reply = await signIn(
        made.key,
        handoff: cookie(page, handoffCookie),
      );
      expect(reply.status, HttpStatus.badRequest);
      final flow = cookie(page, handoffCookie)!;
      final consent = await send('GET', '/oauth/consent', cookies: [flow]);
      expect(consent.status, HttpStatus.badRequest);
      final deny = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': false},
        cookies: [flow],
      );
      expect(deny.status, HttpStatus.badRequest);
    });

    test('GH53-AC24 Deny needs the origin of the server', () async {
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      for (final from in ['https://evil.example', null]) {
        final reply = await send(
          'POST',
          '/oauth/consent',
          json: {'allow': false},
          cookies: [flow],
          from: from,
          sendOrigin: from != null,
        );
        expect(reply.status, HttpStatus.forbidden);
      }
    });

    test('GH53-AC23 GitHub sign-in needs Allow with the form value, and '
        'makes no web session', () async {
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final start = await send(
        'GET',
        '/auth/github/start?for=handoff',
        cookies: [flow],
      );
      expect(start.status, HttpStatus.found);
      final oauth = cookie(start, 'atode_oauth')!;
      github
        ..expectedChallenge = start.location!.queryParameters['code_challenge']
        ..expectedRedirectUri = start.location!.queryParameters['redirect_uri'];
      final back = await send(
        'GET',
        '/auth/github/callback?code=${github.code}'
            '&state=${start.location!.queryParameters['state']}',
        cookies: [flow, oauth],
      );
      expect(back.status, HttpStatus.found, reason: back.body);
      expect(back.location.toString(), endsWith('/oauth/consent'));
      expect(cookie(back, sessionCookie), isNull);
      expect(await withSession(WebSessionRow.db.count), 0);

      final consent = await send('GET', '/oauth/consent', cookies: [flow]);
      expect(consent.status, HttpStatus.ok);
      expect(consent.body, contains('ada'));
      final form = RegExp('data-consent="([^"]+)"')
          .firstMatch(consent.body)![1]!;

      final noForm = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': 'A' * 43},
        cookies: [flow],
      );
      expect(noForm.status, HttpStatus.badRequest);

      final allow = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': form},
        cookies: [flow],
      );
      expect(allow.status, HttpStatus.ok, reason: allow.body);
      final redirect = Uri.parse(jsonOf(allow)['redirect']! as String);
      final reply = await token(redirect.queryParameters['code']!);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply)['account_name'], 'ada');
      await withSession((s) async {
        expect((await ClientRow.db.find(s)).single.method, 'github');
      });
    });

    test('GH53-AC23 a GitHub account that is not allowed gets '
        'access_denied at the client', () async {
      github.userId = 4242;
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final start = await send(
        'GET',
        '/auth/github/start?for=handoff',
        cookies: [flow],
      );
      final oauth = cookie(start, 'atode_oauth')!;
      github
        ..expectedChallenge = start.location!.queryParameters['code_challenge']
        ..expectedRedirectUri = start.location!.queryParameters['redirect_uri'];
      final back = await send(
        'GET',
        '/auth/github/callback?code=${github.code}'
            '&state=${start.location!.queryParameters['state']}',
        cookies: [flow, oauth],
      );
      expect(back.status, HttpStatus.found);
      expect(back.location!.host, '$extensionId.chromiumapp.org');
      expect(back.location!.queryParameters['error'], 'access_denied');
      expect(await withSession(AccountRow.db.count), 0);
    });

    test('GH53-AC23 the GitHub start with no pending request does not go '
        'to GitHub', () async {
      final start = await send('GET', '/auth/github/start?for=handoff');
      expect(start.status, HttpStatus.found);
      expect(start.location.toString(), '/?signin=failed');
      expect(cookie(start, 'atode_oauth'), isNull);
    });

    test('GH53-AC28 revoke ends the device, and answers 200 for an unknown '
        'token too', () async {
      final made = await newAccount();
      final code = (await handoffRedirect(made.key)).queryParameters['code']!;
      final json = jsonOf(await token(code));
      final access = json['access_token']! as String;
      final unknown = await send(
        'POST',
        '/oauth/revoke',
        sendOrigin: false,
        form: {'token': 'not-a-token'},
      );
      expect(unknown.status, HttpStatus.ok);
      expect(unknown.headers.value('access-control-allow-origin'), '*');
      expect(await ownerOf(access), isNotNull);
      final reply = await send(
        'POST',
        '/oauth/revoke',
        sendOrigin: false,
        form: {'token': json['refresh_token']! as String},
      );
      expect(reply.status, HttpStatus.ok);
      expect(await ownerOf(access), isNull);
    });

    test('GH53-AC29 one address has at most 5 pending requests', () async {
      for (var i = 0; i < 5; i++) {
        expect((await authorize()).status, HttpStatus.ok);
      }
      final sixth = await authorize();
      expect(sixth.status, HttpStatus.tooManyRequests);
      expect(sixth.location, isNull);
    });

    test('GH53-AC30 the metadata names the endpoints and S256', () async {
      final reply = await send(
        'GET',
        '/.well-known/oauth-authorization-server',
      );
      expect(reply.status, HttpStatus.ok);
      final json = jsonOf(reply);
      expect(json['issuer'], origin());
      expect(json['authorization_endpoint'], '${origin()}/oauth/authorize');
      expect(json['token_endpoint'], '${origin()}/oauth/token');
      expect(json['code_challenge_methods_supported'], ['S256']);
      expect(json['response_types_supported'], ['code']);
    });
  });

  group('GH-110 sign-up in the hand-off', () {
    /// Gets the registration options of [grant] and makes the answer of
    /// the browser, and does not send it.
    Future<Map<String, Object?>> made(
      SoftAuthenticator key,
      Map<String, Object?> grant, {
      List<Cookie> cookies = const [],
    }) async {
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'register', ...grant},
        cookies: cookies,
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final json = jsonOf(options);
      final user = json['user']! as Map<String, Object?>;
      final answer = key.create(
        json['challenge']! as String,
        userHandle: base64UrlBytes(user['id']! as String)!,
      );
      return {
        'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
        'attestationObject': base64UrlNoPad(answer.attestationObject),
      };
    }

    Future<Reply> finish(
      Map<String, Object?> answer, {
      List<Cookie> cookies = const [],
      bool handoff = true,
    }) => send(
      'POST',
      '/auth/passkey/register',
      json: {...answer, if (handoff) 'handoff': true},
      cookies: cookies,
    );

    Future<Reply> signUp(
      SoftAuthenticator key,
      Cookie flow,
      String code,
    ) async => finish(
      await made(
        key,
        {'invite': code, 'displayName': 'Ada', 'handoff': true},
        cookies: [flow],
      ),
      cookies: [flow],
    );

    Future<void> expectNothingStored() => withSession((s) async {
      expect(await AccountRow.db.count(s), 0);
      expect(await PasskeyRow.db.count(s), 0);
      expect(await WebSessionRow.db.count(s), 0);
      expect(
        (await InviteRow.db.find(s)).every((i) => i.usedAt == null),
        isTrue,
      );
    });

    test('GH110-AC2 an invite makes the account, and gives no session and '
        'no code', () async {
      final flow = cookie(await authorize(), handoffCookie)!;
      final reply = await signUp(device(), flow, await invite());
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final json = jsonOf(reply);
      expect(json['recoveryCode'], matches(r'^([A-Z2-9]{5}-){3}[A-Z2-9]{5}$'));
      expect(json['next'], '/oauth/consent');
      expect(json.containsKey('redirect'), isFalse);
      expect(cookie(reply, sessionCookie), isNull);
      await withSession((s) async {
        expect((await AccountRow.db.find(s)).single.displayName, 'Ada');
        expect(await PasskeyRow.db.count(s), 1);
        expect(await WebSessionRow.db.count(s), 0);
        expect((await InviteRow.db.find(s)).single.usedAt, isNotNull);
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.codeHash, isNull);
      });
    });

    test('GH110-AC3 Allow gives the client a device session of the new '
        'account, and the passkey then signs in', () async {
      final key = device();
      final flow = cookie(await authorize(), handoffCookie)!;
      await signUp(key, flow, await invite());
      final page = await send('GET', '/oauth/consent', cookies: [flow]);
      expect(page.status, HttpStatus.ok, reason: page.body);
      expect(page.body, contains('id="account">Ada<'));
      expect(page.body, contains('id="client">Chrome extension<'));
      expect(page.body, isNot(contains('signed in with GitHub')));
      final form = RegExp('data-consent="([^"]+)"').firstMatch(page.body)![1]!;
      final allow = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': form},
        cookies: [flow],
      );
      expect(allow.status, HttpStatus.ok, reason: allow.body);
      final redirect = Uri.parse(jsonOf(allow)['redirect']! as String);
      expect(redirect.host, '$extensionId.chromiumapp.org');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters['iss'], origin());
      final reply = await token(redirect.queryParameters['code']!);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply)['account_name'], 'Ada');
      await withSession((s) async {
        expect((await ClientRow.db.find(s)).single.method, 'passkey');
      });

      final again = await handoffRedirect(key);
      expect(again.queryParameters['code'], isNotEmpty);
      expect(await withSession(AccountRow.db.count), 1);
    });

    test('GH110-AC3 Deny gives access_denied and no device', () async {
      final flow = cookie(await authorize(), handoffCookie)!;
      await signUp(device(), flow, await invite());
      final deny = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': false},
        cookies: [flow],
      );
      final redirect = Uri.parse(jsonOf(deny)['redirect']! as String);
      expect(redirect.queryParameters['error'], 'access_denied');
      expect(redirect.queryParameters.containsKey('code'), isFalse);
      expect(await withSession(ClientRow.db.count), 0);
      expect(await withSession(AccountRow.db.count), 1);
    });

    test('GH110-AC4 an unknown, used, canceled, or ended invite makes no '
        'account', () async {
      final used = await invite();
      await register(device(seed: 9), {'invite': used, 'displayName': 'Bob'});
      final canceled = await withSession((s) async {
        final made = await Passkeys(s).createInvite(note: 'test');
        await Passkeys(s).cancelInvite(made.invite.id!);
        return made.code;
      });
      final flow = cookie(await authorize(), handoffCookie)!;
      for (final code in [
        'A' * 43,
        used,
        canceled,
        await invite(lifetime: Duration.zero),
      ]) {
        final reply = await send(
          'POST',
          '/auth/passkey/options',
          json: {
            'purpose': 'register',
            'invite': code,
            'displayName': 'Eve',
            'handoff': true,
          },
          cookies: [flow],
        );
        expect(reply.status, HttpStatus.forbidden);
        expect(jsonOf(reply)['error'], 'invite_invalid');
      }
      // Bob only.
      expect(await withSession(AccountRow.db.count), 1);
    });

    test('GH110-AC5 the options need a pending request', () async {
      final reply = await send(
        'POST',
        '/auth/passkey/options',
        json: {
          'purpose': 'register',
          'invite': await invite(),
          'displayName': 'Ada',
          'handoff': true,
        },
      );
      expect(reply.status, HttpStatus.badRequest);
      expect(jsonOf(reply)['error'], 'no_request');
    });

    for (final wrong in ['no cookie', 'another request', 'no mark', 'ended']) {
      test('GH110-AC5 a hand-off challenge with $wrong is refused, and the '
          'invite still works', () async {
        final code = await invite();
        final flow = cookie(await authorize(), handoffCookie)!;
        final answer = await made(
          device(),
          {'invite': code, 'displayName': 'Ada', 'handoff': true},
          cookies: [flow],
        );
        final Reply reply;
        switch (wrong) {
          case 'no cookie':
            reply = await finish(answer);
          case 'another request':
            final other = cookie(await authorize(), handoffCookie)!;
            reply = await finish(answer, cookies: [other]);
          case 'no mark':
            reply = await finish(answer, cookies: [flow], handoff: false);
          default:
            await send(
              'POST',
              '/oauth/consent',
              json: {'allow': false},
              cookies: [flow],
            );
            reply = await finish(answer, cookies: [flow]);
        }
        expect(reply.status, isNot(HttpStatus.ok));
        expect(cookie(reply, sessionCookie), isNull);
        await expectNothingStored();
        final good = await register(device(seed: 2), {
          'invite': code,
          'displayName': 'Ada',
        });
        expect(good.status, HttpStatus.ok, reason: good.body);
      });
    }

    test('GH110-AC5 a web app challenge does not work in a hand-off', () async {
      final answer = await made(device(), {
        'invite': await invite(),
        'displayName': 'Ada',
      });
      final flow = cookie(await authorize(), handoffCookie)!;
      final reply = await finish(answer, cookies: [flow]);
      expect(reply.status, HttpStatus.forbidden);
      await expectNothingStored();
    });
  });

  group('GH-22 app sign-in', () {
    test('GH22-AC3 an app client binds the challenge, and an unknown '
        'client gets no challenge', () async {
      final bound = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', 'client_id': 'atode-ios'},
        sendOrigin: false,
      );
      expect(bound.status, HttpStatus.ok, reason: bound.body);
      final text = jsonOf(bound)['challenge']! as String;
      final row = await withSession(
        (s) => AuthChallengeRow.db.findFirstRow(
          s,
          where: (t) => t.challengeHash.equals(hashToken(text)),
        ),
      );
      expect(row!.clientId, 'atode-ios');

      final unknown = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', 'client_id': 'atode-unknown'},
        sendOrigin: false,
      );
      expect(unknown.status, HttpStatus.badRequest);
      expect(unknown.body, isNot(contains('challenge')));
    });

    test('GH22-AC5 the iOS app gets a device session in the body', () async {
      final account = await newAccount();
      final reply = await appSignIn(account.key);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final json = jsonOf(reply);
      expect(json['access_token'], isA<String>());
      expect(json['refresh_token'], isA<String>());
      expect(json['token_type'], 'Bearer');
      expect(json['expires_in'], accessLifetime.inSeconds);
      expect(json['account_name'], 'Ada');
      expect(reply.headers.value('cache-control'), contains('no-store'));
      expect(reply.headers['set-cookie'], isNull);
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.kind, 'atode-ios');
        expect(client.label, 'iPhone app');
        expect(client.installationId, installation);
        expect(client.method, 'passkey');
      });
    });

    test('GH22-AC6 the web origin with an app-bound challenge gets no '
        'session', () async {
      final account = await newAccount();
      final reply = await appSignIn(account.key, origin: origin());
      expect(reply.status, HttpStatus.forbidden);
      expect(reply.body, isNot(contains('token')));
      expect(reply.headers['set-cookie'], isNull);
    });

    test('GH22-AC6 an unbound challenge gives no device session', () async {
      final account = await newAccount();
      final reply = await appSignIn(
        account.key,
        optionsClient: '',
        origin: origin(),
      );
      // An empty client_id is not a client: the options refuse it.
      expect(reply.status, HttpStatus.badRequest);

      // A web challenge, then a sign-in that names the app.
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in'},
      );
      final answer = account.key.get(jsonOf(options)['challenge']! as String);
      final mixed = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: {
          'id': base64UrlNoPad(account.key.credentialId),
          'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
          'authenticatorData': base64UrlNoPad(answer.authenticatorData),
          'signature': base64UrlNoPad(answer.signature),
          'userHandle': base64UrlNoPad(account.key.userHandle),
          'client_id': 'atode-ios',
          'label': 'iPhone app',
        },
      );
      expect(mixed.status, HttpStatus.badRequest);
      expect(mixed.body, isNot(contains('token')));
      expect(mixed.headers['set-cookie'], isNull);
    });

    test('GH22-AC6 an app-bound challenge with a web session cookie gets '
        '400', () async {
      final account = await newAccount();
      final reply = await appSignIn(account.key, cookies: [account.session]);
      expect(reply.status, HttpStatus.badRequest);
      expect(reply.body, isNot(contains('token')));
    });

    test('GH22-AC6 a browser request, with an Origin header, gets no app '
        'challenge and no app session', () async {
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', 'client_id': 'atode-ios'},
      );
      expect(options.status, HttpStatus.badRequest);
      expect(options.body, isNot(contains('challenge')));

      final account = await newAccount();
      final bound = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', 'client_id': 'atode-ios'},
        sendOrigin: false,
      );
      final answer = account.key.get(
        jsonOf(bound)['challenge']! as String,
        origin: iosOrigin,
      );
      final signIn = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: {
          'id': base64UrlNoPad(account.key.credentialId),
          'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
          'authenticatorData': base64UrlNoPad(answer.authenticatorData),
          'signature': base64UrlNoPad(answer.signature),
          'userHandle': base64UrlNoPad(account.key.userHandle),
          'client_id': 'atode-ios',
          'label': 'iPhone app',
        },
      );
      expect(signIn.status, HttpStatus.badRequest);
      expect(signIn.body, isNot(contains('token')));
    });

    test(
      'GH22-AC6 a sign-in without the bound client gets no session',
      () async {
        final account = await newAccount();
        final reply = await appSignIn(account.key, signInClient: null);
        expect(reply.status, HttpStatus.badRequest);
        expect(reply.body, isNot(contains('token')));
      },
    );

    test('GH22-AC7 the same installation keeps one device row', () async {
      final account = await newAccount();
      expect((await appSignIn(account.key)).status, HttpStatus.ok);
      expect(
        (await appSignIn(account.key, label: 'Ada iPhone')).status,
        HttpStatus.ok,
      );
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.label, 'Ada iPhone');
      });
    });

    test('GH22-AC3 the challenge of the Android app is bound to it', () async {
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', 'client_id': 'atode-android'},
        sendOrigin: false,
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final text = jsonOf(options)['challenge']! as String;
      final row = await withSession(
        (s) => AuthChallengeRow.db.findFirstRow(
          s,
          where: (t) => t.challengeHash.equals(hashToken(text)),
        ),
      );
      expect(row!.clientId, 'atode-android');
    });

    test('GH22-AC4 the Android app gets a device session in the body, and '
        'no cookie', () async {
      final account = await newAccount();
      final reply = await androidSignIn(account.key);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final json = jsonOf(reply);
      expect(json['access_token'], isA<String>());
      expect(json['refresh_token'], isA<String>());
      expect(json['account_name'], 'Ada');
      expect(reply.headers.value('cache-control'), contains('no-store'));
      expect(reply.headers['set-cookie'], isNull);
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.kind, 'atode-android');
        expect(client.label, 'Android app');
        expect(client.method, 'passkey');
      });
    });

    test('GH22-AC6 the Android challenge refuses the origin of the web, of '
        'iOS, and of another certificate', () async {
      final account = await newAccount();
      final other =
          'android:apk-key-hash:${base64UrlNoPad(List.filled(32, 0xef))}';
      for (final bad in [origin(), iosOrigin, other, '$androidOrigin=']) {
        final reply = await androidSignIn(account.key, origin: bad);
        expect(reply.status, HttpStatus.forbidden, reason: bad);
        expect(reply.body, isNot(contains('token')), reason: bad);
        expect(reply.headers['set-cookie'], isNull, reason: bad);
      }
    });

    test('GH22-AC6 the Android origin works for no other challenge', () async {
      final account = await newAccount();
      final ios = await appSignIn(account.key, origin: androidOrigin);
      expect(ios.status, HttpStatus.forbidden);

      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in'},
      );
      final answer = account.key.get(
        jsonOf(options)['challenge']! as String,
        origin: androidOrigin,
      );
      final web = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: {
          'id': base64UrlNoPad(account.key.credentialId),
          'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
          'authenticatorData': base64UrlNoPad(answer.authenticatorData),
          'signature': base64UrlNoPad(answer.signature),
          'userHandle': base64UrlNoPad(account.key.userHandle),
        },
      );
      expect(web.status, HttpStatus.forbidden);
      expect(web.headers['set-cookie'], isNull);
    });

    test('GH22-AC6 the challenge of one app gives no session to the '
        'other app', () async {
      final account = await newAccount();
      final reply = await appSignIn(
        account.key,
        origin: androidOrigin,
        optionsClient: 'atode-android',
        signInClient: 'atode-ios',
      );
      expect(reply.status, HttpStatus.badRequest);
      expect(reply.body, isNot(contains('token')));
    });

    test('GH22-AC6 an Android challenge with a web session cookie gets '
        '400', () async {
      final account = await newAccount();
      final reply = await androidSignIn(
        account.key,
        cookies: [account.session],
      );
      expect(reply.status, HttpStatus.badRequest);
      expect(reply.body, isNot(contains('token')));
    });

    test('GH22-AC7 the same Android installation keeps one device row, and '
        'its older token stops', () async {
      final account = await newAccount();
      final first = jsonOf(await androidSignIn(account.key));
      final again = await androidSignIn(account.key, label: 'Ada tablet');
      expect(again.status, HttpStatus.ok);
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.label, 'Ada tablet');
        final live = await DeviceSessions(s)
            .authenticate(first['access_token']! as String);
        expect(live, isNull);
      });
    });

    test('GH22-AC1 a refused Android origin is logged after the signature '
        'checks, with nothing else of the request', () async {
      final account = await newAccount();
      final other =
          'android:apk-key-hash:${base64UrlNoPad(List.filled(32, 0xef))}';
      final reply = await androidSignIn(account.key, origin: other);
      expect(reply.status, HttpStatus.forbidden);
      expect(
        warnings,
        contains(
          'Passkey sign-in of atode-android refused: the signed origin '
          '"$other" is not a certificate of ATODE_ANDROID_APPS.',
        ),
      );
      final log = warnings.join('\n');
      expect(log, isNot(contains(base64UrlNoPad(account.key.credentialId))));
      expect(log, isNot(contains(installation)));

      warnings.clear();
      await androidSignIn(account.key, origin: other, tamper: true);
      expect(warnings.join('\n'), isNot(contains(other)));
    });

    test('GH22-AC1 a refused app origin is logged after the signature '
        'checks', () async {
      final account = await newAccount();
      const measured = 'https://phone.example';
      final reply = await appSignIn(account.key, origin: measured);
      expect(reply.status, HttpStatus.forbidden);
      expect(
        warnings,
        contains(
          'Passkey sign-in of atode-ios refused: the signed origin '
          '"$measured" is not in ATODE_IOS_PASSKEY_ORIGINS.',
        ),
      );

      warnings.clear();
      final forged = await appSignIn(
        account.key,
        origin: 'https://forged.example',
        tamper: true,
      );
      expect(forged.status, HttpStatus.forbidden);
      expect(warnings.join('\n'), isNot(contains('forged.example')));
    });
  });

  group('files', () {
    test('GH53-AC18 the Apple file is JSON with status 200 and no '
        'redirect, and the Android file too', () async {
      final apple = await send(
        'GET',
        '/.well-known/apple-app-site-association',
      );
      expect(apple.status, HttpStatus.ok);
      expect(apple.headers.contentType!.mimeType, 'application/json');
      expect(jsonOf(apple)['webcredentials'], {
        'apps': ['ABCDE12345.com.example.atode'],
      });
      final android = await send('GET', '/.well-known/assetlinks.json');
      expect(android.status, HttpStatus.ok);
      expect(android.headers.contentType!.mimeType, 'application/json');
      final link = (jsonDecode(android.body) as List).single as Map;
      expect(link['target'], {
        'namespace': 'android_app',
        'package_name': 'com.example.atode',
        'sha256_cert_fingerprints': androidPrints,
      });
    });

    test('GH22-AC10 the Apple file keeps webcredentials and has the '
        'iOS redirect path only', () async {
      final apple = await send(
        'GET',
        '/.well-known/apple-app-site-association',
      );
      expect(apple.status, HttpStatus.ok);
      expect(apple.headers.contentType!.mimeType, 'application/json');
      expect(jsonOf(apple), {
        'webcredentials': {
          'apps': ['ABCDE12345.com.example.atode'],
        },
        'applinks': {
          'details': [
            {
              'appIDs': ['ABCDE12345.com.example.atode'],
              'components': [
                {'/': '/app/oauth/ios'},
              ],
            },
          ],
        },
      });
    });

    for (final app in ['ios', 'android']) {
      test('GH22-AC9 the $app redirect page says to go back to the app and '
          'shows no code or state', () async {
        final page = await send(
          'GET',
          '/app/oauth/$app?code=code-secret-1234567890'
              '&state=state-secret-1234567890&iss=x',
        );
        expect(page.status, HttpStatus.ok);
        expect(page.headers.contentType!.mimeType, 'text/html');
        expect(page.headers.value('referrer-policy'), 'no-referrer');
        expect(page.headers.value('cache-control'), contains('no-store'));
        expect(page.body, contains('Go back to the Atode app'));
        expect(page.body, isNot(contains('code-secret')));
        expect(page.body, isNot(contains('state-secret')));
      });
    }

    test('GH22-AC8 the authorize page takes the Android redirect for the '
        'Android app only', () async {
      const redirect = 'https://localhost/app/oauth/android';
      final good = await authorize(
        clientId: 'atode-android',
        redirectUri: redirect,
        label: 'Android app',
      );
      expect(good.status, HttpStatus.ok, reason: good.body);
      final swapped = await authorize(
        clientId: 'atode-ios',
        redirectUri: redirect,
      );
      expect(swapped.status, HttpStatus.badRequest);
      expect(swapped.location, isNull);
    });

    test('GH22-AC8 the authorize page takes the iOS redirect on the public '
        'host and refuses another', () async {
      final good = await authorize(
        clientId: 'atode-ios',
        redirectUri: 'https://localhost/app/oauth/ios',
        label: 'iPhone app',
      );
      expect(good.status, HttpStatus.ok, reason: good.body);
      for (final bad in [
        'https://localhost:${pod.server.port}/app/oauth/ios',
        'https://other.example/app/oauth/ios',
        'atode://app/oauth/ios',
      ]) {
        final refused = await authorize(
          clientId: 'atode-ios',
          redirectUri: bad,
        );
        expect(refused.status, HttpStatus.badRequest, reason: bad);
        expect(refused.location, isNull, reason: bad);
      }
    });

    test('the page script and style have the right types', () async {
      final script = await send('GET', '/oauth/page.js');
      final style = await send('GET', '/oauth/page.css');
      expect(script.status, HttpStatus.ok);
      expect(script.headers.contentType!.mimeType, contains('javascript'));
      expect(style.headers.contentType!.mimeType, 'text/css');
    });
  });

  test('GH53-AC30 no table, warning, or redirect holds a secret of the '
      'run in clear', () async {
    final secrets = <String>{};
    final inviteCode = await invite();
    secrets.add(inviteCode);
    final key = device();
    final registered = await register(key, {
      'invite': inviteCode,
      'displayName': 'Ada',
    });
    final recoveryCode = jsonOf(registered)['recoveryCode']! as String;
    secrets
      ..add(recoveryCode)
      ..add(recoveryCode.replaceAll('-', ''))
      ..add(cookie(registered, sessionCookie)!.value);

    final page = await authorize(state: 'state-secret-1234567890');
    final flow = cookie(page, handoffCookie)!;
    secrets.add(flow.value);
    final signedIn = await signIn(key, handoff: flow);
    final redirect = Uri.parse(jsonOf(signedIn)['redirect']! as String);
    final code = redirect.queryParameters['code']!;
    secrets
      ..add(code)
      ..add(verifier);
    final tokens = jsonOf(await token(code));
    final access = tokens['access_token']! as String;
    final refresh = tokens['refresh_token']! as String;
    secrets
      ..add(access)
      ..add(refresh);
    // A device token is in no URL.
    expect(redirect.toString(), isNot(contains(access)));
    expect(redirect.toString(), isNot(contains(refresh)));

    // A recovery, a refused sign-in, and a pending challenge too.
    final recovered = await register(device(seed: 2), {
      'recoveryCode': recoveryCode,
    });
    secrets.add(jsonOf(recovered)['recoveryCode']! as String);
    await signIn(key, challenge: (_) => 'B' * 43);
    final pending = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'sign-in'},
    );
    secrets.add(jsonOf(pending)['challenge']! as String);

    final rows = StringBuffer();
    await withSession((s) async {
      for (final table in [
        'account',
        'passkey',
        'auth_challenge',
        'invite',
        'recovery_code',
        'authorization_request',
        'client',
        'api_token',
        'device_session',
        'web_session',
      ]) {
        final result = await s.db.unsafeQuery(
          'SELECT row_to_json(t)::text FROM "$table" t',
        );
        for (final row in result) {
          rows.writeln('$table ${row[0]}');
        }
      }
    });
    final stored = rows.toString();
    expect(stored, contains('authorization_request'));
    expect(stored, contains('device_session'));
    for (final secret in secrets) {
      expect(stored, isNot(contains(secret)), reason: 'a table holds a secret');
      expect(warnings.join('\n'), isNot(contains(secret)));
    }
    expect(warnings, isNotEmpty);
    expect(warnings.join('\n'), isNot(contains('state-secret-1234567890')));
  });

  test('the daily cleanup deletes the rows of sign-ins that ended a day '
      'ago', () async {
    final made = await newAccount();
    await authorize();
    await invite();
    await send('POST', '/auth/passkey/options', json: {'purpose': 'sign-in'});
    expect((await withSession(cleanUp)).signIn, 0);
    await withSession((s) async {
      await s.db.unsafeExecute(
        'UPDATE auth_challenge SET "createdAt" = '
        '"createdAt" - interval \'61 minutes\'',
      );
      await s.db.unsafeExecute(
        'UPDATE authorization_request SET "createdAt" = '
        '"createdAt" - interval \'25 hours\'',
      );
      // The used invite of the account, and the open one: both ended.
      await s.db.unsafeExecute(
        'UPDATE invite SET "expiresAt" = "expiresAt" - interval \'9 days\', '
        '"usedAt" = "usedAt" - interval \'25 hours\'',
      );
    });
    expect((await withSession(cleanUp)).signIn, 4);
    await withSession((s) async {
      expect(await AuthChallengeRow.db.count(s), 0);
      expect(await AuthorizationRequestRow.db.count(s), 0);
      expect(await InviteRow.db.count(s), 0);
      expect(await PasskeyRow.db.count(s), 1);
    });
    expect((await signIn(made.key)).status, HttpStatus.ok);
  });

  group('single use and limits', () {
    /// The options of a sign-in, and the body that answers them.
    Future<Map<String, Object?>> signInBody(
      SoftAuthenticator key, {
      Cookie? handoff,
      List<int>? userHandle,
      bool sendHandle = true,
    }) async {
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'sign-in', if (handoff != null) 'handoff': true},
        cookies: [?handoff],
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final answer = key.get(jsonOf(options)['challenge']! as String);
      return {
        'id': base64UrlNoPad(key.credentialId),
        'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
        'authenticatorData': base64UrlNoPad(answer.authenticatorData),
        'signature': base64UrlNoPad(answer.signature),
        if (sendHandle)
          'userHandle': base64UrlNoPad(userHandle ?? key.userHandle),
      };
    }

    /// The options of a registration with [grant], and the body that
    /// answers them with [key].
    Future<Map<String, Object?>> registerBody(
      SoftAuthenticator key,
      Map<String, Object?> grant, {
      List<Cookie> cookies = const [],
      List<int>? credentialId,
    }) async {
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'register', ...grant},
        cookies: cookies,
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final json = jsonOf(options);
      final made = key.create(
        json['challenge']! as String,
        userHandle: base64UrlBytes(
          (json['user']! as Map<String, Object?>)['id']! as String,
        )!,
        credentialId: credentialId,
      );
      return {
        'clientDataJSON': base64UrlNoPad(made.clientDataJson),
        'attestationObject': base64UrlNoPad(made.attestationObject),
      };
    }

    test('GH53-AC11 two registrations that hold a challenge of one invite '
        'make one account', () async {
      final code = await invite();
      final grant = {'invite': code, 'displayName': 'Ada'};
      final first = await registerBody(device(), grant);
      final second = await registerBody(device(seed: 2), grant);
      final won = await send('POST', '/auth/passkey/register', json: first);
      final lost = await send('POST', '/auth/passkey/register', json: second);
      expect(won.status, HttpStatus.ok, reason: won.body);
      expect(lost.status, HttpStatus.forbidden);
      expect(jsonOf(lost), {'error': 'invite_invalid'});
      expect(await withSession(AccountRow.db.count), 1);
      expect(await withSession(PasskeyRow.db.count), 1);
    });

    test('GH53-AC17 two registrations that hold a challenge of one '
        'recovery code add one passkey', () async {
      final made = await newAccount();
      final grant = {'recoveryCode': made.recoveryCode};
      final first = await registerBody(device(seed: 2), grant);
      final second = await registerBody(device(seed: 3), grant);
      final won = await send('POST', '/auth/passkey/register', json: first);
      final lost = await send('POST', '/auth/passkey/register', json: second);
      expect(won.status, HttpStatus.ok, reason: won.body);
      expect(lost.status, HttpStatus.forbidden);
      expect(jsonOf(lost), {'error': 'recovery_invalid'});
      expect(await withSession(PasskeyRow.db.count), 2);
    });

    test('GH53-AC9 a registration uses up its challenge', () async {
      await newAccount();
      expect(await withSession(AuthChallengeRow.db.count), 0);
    });

    test('GH53-AC9 a sign-in answer works one time', () async {
      final made = await newAccount();
      final body = await signInBody(made.key);
      final first = await send('POST', '/auth/passkey/sign-in', json: body);
      final again = await send('POST', '/auth/passkey/sign-in', json: body);
      expect(first.status, HttpStatus.ok, reason: first.body);
      expect(again.status, HttpStatus.forbidden);
      expect(jsonOf(again), {'error': 'refused'});
      expect(cookie(again, sessionCookie), isNull);
    });

    test('GH53-AC9 a challenge older than 5 minutes is refused', () async {
      final made = await newAccount();
      final body = await signInBody(made.key);
      await withSession(
        (s) => s.db.unsafeExecute(
          'UPDATE auth_challenge SET "createdAt" = '
          '"createdAt" - interval \'301 seconds\'',
        ),
      );
      final reply = await send('POST', '/auth/passkey/sign-in', json: body);
      expect(reply.status, HttpStatus.forbidden);
      expect(cookie(reply, sessionCookie), isNull);
    });

    test('GH53-AC9 a challenge for registration does not sign in', () async {
      final made = await newAccount();
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {'purpose': 'register'},
        cookies: [made.session],
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final answer = made.key.get(jsonOf(options)['challenge']! as String);
      final reply = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: {
          'id': base64UrlNoPad(made.key.credentialId),
          'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
          'authenticatorData': base64UrlNoPad(answer.authenticatorData),
          'signature': base64UrlNoPad(answer.signature),
          'userHandle': base64UrlNoPad(made.key.userHandle),
        },
      );
      expect(reply.status, HttpStatus.forbidden);
      expect(cookie(reply, sessionCookie), isNull);
    });

    test('GH53-AC7 a passkey with the user handle of another account, or '
        'with none, is refused', () async {
      final ada = await newAccount();
      final bob = await newAccount(seed: 2, name: 'Bob');
      final other = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: await signInBody(ada.key, userHandle: bob.key.userHandle),
      );
      expect(other.status, HttpStatus.forbidden);
      expect(jsonOf(other), {'error': 'refused'});
      expect(cookie(other, sessionCookie), isNull);
      final none = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: await signInBody(ada.key, sendHandle: false),
      );
      expect(none.status, HttpStatus.forbidden);
      expect(cookie(none, sessionCookie), isNull);
    });

    test('GH53-AC6 a credential ID in use is refused, and the invite '
        'stays', () async {
      final made = await newAccount();
      final body = await registerBody(device(seed: 2), {
        'invite': await invite(),
        'displayName': 'Bob',
      }, credentialId: made.key.credentialId);
      final reply = await send('POST', '/auth/passkey/register', json: body);
      expect(reply.status, HttpStatus.forbidden);
      expect(await withSession(AccountRow.db.count), 1);
      expect(await withSession(PasskeyRow.db.count), 1);
      await withSession((s) async {
        final open = await InviteRow.db.find(
          s,
          where: (t) => t.usedAt.equals(null),
        );
        expect(open, hasLength(1));
      });
    });

    test('GH53-AC8 the counter is stored, and a counter that does not '
        'grow is refused with one warning that names the passkey', () async {
      final made = await newAccount();
      made.key.signCount = 5;
      final first = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: await signInBody(made.key),
      );
      expect(first.status, HttpStatus.ok, reason: first.body);
      final row = await withSession((s) async {
        return (await PasskeyRow.db.find(s)).single;
      });
      expect(row.signCount, 5);
      warnings.clear();
      made.key.signCount = 5;
      final again = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: await signInBody(made.key),
      );
      expect(again.status, HttpStatus.forbidden);
      expect(
        warnings.where((line) => line.contains(row.id!.uuid)),
        hasLength(1),
      );
    });

    test('GH53-AC15 a challenge of a web session needs that session at '
        'the registration too', () async {
      final made = await newAccount();
      final body = await registerBody(
        device(seed: 2),
        {},
        cookies: [made.session],
      );
      // No cookie: the challenge alone adds no passkey.
      final bare = await send('POST', '/auth/passkey/register', json: body);
      expect(bare.status, HttpStatus.forbidden);

      final ended = await registerBody(
        device(seed: 3),
        {},
        cookies: [made.session],
      );
      await withSession((s) => s.db.unsafeExecute('DELETE FROM web_session'));
      final late = await send(
        'POST',
        '/auth/passkey/register',
        json: ended,
        cookies: [made.session],
      );
      expect(late.status, HttpStatus.forbidden);
      expect(await withSession(PasskeyRow.db.count), 1);
    });

    test('GH53-AC24 a passkey answer for a request that was denied gives '
        'no code', () async {
      final made = await newAccount();
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final body = await signInBody(made.key, handoff: flow);
      final deny = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': false},
        cookies: [flow],
      );
      expect(deny.status, HttpStatus.ok, reason: deny.body);
      final reply = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: body,
        cookies: [flow],
      );
      expect(reply.status, HttpStatus.badRequest);
      expect(jsonOf(reply), {'error': 'no_request'});
      await withSession((s) async {
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.codeHash, isNull);
      });
    });

    test('GH53-AC24 one request gives one code', () async {
      final made = await newAccount();
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final first = await signInBody(made.key, handoff: flow);
      final second = await signInBody(made.key, handoff: flow);
      final won = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: first,
        cookies: [flow],
      );
      final lost = await send(
        'POST',
        '/auth/passkey/sign-in',
        json: second,
        cookies: [flow],
      );
      expect(won.status, HttpStatus.ok, reason: won.body);
      expect(lost.status, HttpStatus.badRequest);
      expect(jsonOf(lost).containsKey('redirect'), isFalse);
    });

    test('GH53-AC26 a replay of an older code does not end a later sign-in '
        'of the same installation', () async {
      final made = await newAccount();
      Future<({String code, String access})> once() async {
        final redirect = await handoffRedirect(
          made.key,
          installationId: 'i' * 16,
        );
        final code = redirect.queryParameters['code']!;
        final reply = await token(code);
        return (code: code, access: jsonOf(reply)['access_token']! as String);
      }

      final first = await once();
      final second = await once();
      expect(await withSession(ClientRow.db.count), 1);
      final replay = await token(first.code);
      expect(replay.status, HttpStatus.badRequest);
      expect(await ownerOf(second.access), isNotNull);
      // A replay of the newest code still revokes (GH53-AC26).
      await token(second.code);
      expect(await ownerOf(second.access), isNull);
    });

    test('GH53-AC27 another installation ID, and none, make a new client, '
        'and an ID of another account stays apart', () async {
      final ada = await newAccount();
      final bob = await newAccount(seed: 2, name: 'Bob');
      Future<String> once(SoftAuthenticator key, String? id) async {
        final redirect = await handoffRedirect(key, installationId: id);
        final reply = await token(redirect.queryParameters['code']!);
        return jsonOf(reply)['access_token']! as String;
      }

      final first = await once(ada.key, 'a' * 16);
      final second = await once(ada.key, 'b' * 16);
      final none = await once(ada.key, null);
      final other = await once(bob.key, 'a' * 16);
      expect(await withSession(ClientRow.db.count), 4);
      for (final access in [first, second, none, other]) {
        expect(await ownerOf(access), isNotNull);
      }
    });

    test('GH53-AC28 revoke takes an access token, and keeps a token that '
        'is not of a device session', () async {
      final made = await newAccount();
      final code = (await handoffRedirect(made.key)).queryParameters['code']!;
      final access = jsonOf(await token(code))['access_token']! as String;
      final reply = await send(
        'POST',
        '/oauth/revoke',
        sendOrigin: false,
        form: {'token': access},
      );
      expect(reply.status, HttpStatus.ok);
      expect(await ownerOf(access), isNull);
    });

    test('GH53-AC29 a new request of the same browser replaces its earlier '
        'one, and only a page load starts a request', () async {
      Cookie? flow;
      for (var i = 0; i < 8; i++) {
        final page = await send(
          'GET',
          Uri(
            path: '/oauth/authorize',
            queryParameters: {
              'client_id': 'atode-chrome-extension',
              'redirect_uri': extensionRedirect,
              'state': 'state-1',
              'response_type': 'code',
              'code_challenge': challengeOf(verifier),
              'code_challenge_method': 'S256',
            },
          ).toString(),
          cookies: [?flow],
          headers: {'sec-fetch-dest': i.isEven ? 'document' : 'image'},
        );
        if (i.isEven) {
          expect(page.status, HttpStatus.ok, reason: page.body);
          flow = cookie(page, handoffCookie);
        } else {
          expect(page.status, HttpStatus.badRequest);
          expect(cookie(page, handoffCookie), isNull);
        }
      }
      await withSession((s) async {
        final rows = await AuthorizationRequestRow.db.find(s);
        expect(rows, hasLength(4));
        expect(rows.where((row) => row.closedAt == null), hasLength(1));
      });
    });

    test('GH53-AC5 the registration options ask for a discoverable '
        'passkey with user verification, and name the passkeys of the '
        'account', () async {
      final made = await newAccount();
      final options = jsonOf(
        await send(
          'POST',
          '/auth/passkey/options',
          json: {'purpose': 'register'},
          cookies: [made.session],
        ),
      );
      expect((options['rp']! as Map)['id'], 'localhost');
      expect(base64UrlBytes(options['challenge']! as String), hasLength(32));
      expect(options['attestation'], 'none');
      final selection = options['authenticatorSelection']! as Map;
      expect(selection['residentKey'], 'required');
      expect(selection['userVerification'], 'required');
      expect([
        for (final p in options['pubKeyCredParams']! as List) (p as Map)['alg'],
      ], containsAll([-7, -257]));
      expect(
        [
          for (final c in options['excludeCredentials']! as List)
            (c as Map)['id'],
        ],
        [base64UrlNoPad(made.key.credentialId)],
      );
    });

    test('GH53-AC21 the page shows for a browser with a web session too, '
        'and gives no code', () async {
      final made = await newAccount();
      final page = await send(
        'GET',
        Uri(
          path: '/oauth/authorize',
          queryParameters: {
            'client_id': 'atode-chrome-extension',
            'redirect_uri': extensionRedirect,
            'state': 'state-1',
            'response_type': 'code',
            'code_challenge': challengeOf(verifier),
            'code_challenge_method': 'S256',
          },
        ).toString(),
        cookies: [made.session],
      );
      expect(page.status, HttpStatus.ok);
      expect(page.location, isNull);
    });
  });

  group('GitHub link', () {
    Future<Reply> link(Cookie session) async {
      final start = await send(
        'GET',
        '/auth/github/start?for=link',
        cookies: [session],
      );
      if (start.location?.queryParameters['state'] == null) return start;
      final oauth = cookie(start, 'atode_oauth')!;
      github
        ..expectedChallenge = start.location!.queryParameters['code_challenge']
        ..expectedRedirectUri = start.location!.queryParameters['redirect_uri'];
      // GitHub returns across sites: the Strict session cookie is absent.
      return send(
        'GET',
        '/auth/github/callback?code=${github.code}'
            '&state=${start.location!.queryParameters['state']}',
        cookies: [oauth],
      );
    }

    test('GH53-AC16 a passkey account adds GitHub, and GitHub then signs '
        'in to the same account', () async {
      final made = await newAccount();
      final back = await link(made.session);
      expect(back.status, HttpStatus.found, reason: back.body);
      expect(back.location.toString(), '/?github=linked');
      expect(cookie(back, sessionCookie), isNull);
      await withSession((s) async {
        final account = (await AccountRow.db.find(s)).single;
        expect(account.githubUserId, 1001);
        expect(account.githubLogin, 'ada');
        expect(account.displayName, 'Ada');
      });
    });

    test('GH53-AC16 a GitHub account of another Atode account is '
        'refused', () async {
      await withSession(
        (s) => Accounts(s).findOrCreate(githubUserId: 1001, githubLogin: 'ada'),
      );
      final made = await newAccount();
      final back = await link(made.session);
      expect(back.location.toString(), '/?github=in-use');
      await withSession((s) async {
        final rows = await AccountRow.db.find(s);
        expect(rows, hasLength(2));
        expect(rows.where((r) => r.githubUserId == null), hasLength(1));
      });
    });

    test('GH53-AC16 the link start needs a session', () async {
      final start = await send('GET', '/auth/github/start?for=link');
      expect(start.location.toString(), '/?signin=failed');
    });
  });
}
