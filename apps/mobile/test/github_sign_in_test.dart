import 'dart:convert';

import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/app_client.dart';
import 'package:atode_mobile/src/github_sign_in.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'passkey_sign_in_test.dart' show FakeSheet, access, refresh, server;
import 'support.dart';

const _redirect = 'https://atode.example/app/oauth/ios';

/// `ASWebAuthenticationSession`, faked (GH22-AC14). It answers with the
/// redirect that [answer] makes from the state of the opened page.
final class FakeBrowser implements HandoffBrowser {
  FakeBrowser({this.supported = true});

  final bool supported;

  final opened = <({Uri url, String host, String path})>[];
  Object? error;
  String Function(String state) answer = (state) =>
      '$_redirect?code=code-1&state=$state&iss=https%3A%2F%2Fatode.example';

  @override
  Future<bool> available() async => supported;

  @override
  Future<String> open(
    String url,
    String callbackHost,
    String callbackPath,
  ) async {
    final parsed = Uri.parse(url);
    opened.add((url: parsed, host: callbackHost, path: callbackPath));
    if (error case final e?) throw e;
    return answer(parsed.queryParameters['state']!);
  }
}

/// The token route and the revoke route, faked.
final class FakeTokenRoutes {
  final tokenCalls = <Map<String, String>>[];
  final revoked = <String>[];
  int tokenStatus = 200;

  Future<({int status, String body})> postJson(
    Uri url,
    Map<String, Object?> body,
  ) async => (status: 404, body: '');

  Future<({int status, String body})> postForm(
    Uri url,
    Map<String, String> body,
  ) async {
    if (url.path.endsWith('/oauth/revoke')) {
      revoked.add(body['token']!);
      return (status: 200, body: '{}');
    }
    tokenCalls.add(body);
    if (tokenStatus != 200) return (status: tokenStatus, body: '{}');
    return (
      status: 200,
      body: jsonEncode({
        'access_token': access,
        'refresh_token': refresh,
        'token_type': 'Bearer',
        'expires_in': 900,
        'account_name': 'Ada',
      }),
    );
  }
}

void main() {
  late FakeBrowser browser;
  late FakeTokenRoutes routes;
  late FakeStorageArea secrets;
  late List<SyncSettings> checked;

  MobileController controller({
    KeyedStorageArea? area,
    AppClient? client = AppClient.ios,
  }) => MobileController.open(
    area ?? memoryArea(),
    client: client,
    secrets: secrets,
    clock: () => DateTime.utc(2026, 12, 15, 9),
    open: (_) => (backend: FakeServer(), close: () {}),
    check: (settings) async {
      checked.add(settings);
      return ServerCheck.connected;
    },
    passkeys: FakeSheet(),
    browser: browser,
    postJson: routes.postJson,
    postForm: routes.postForm,
  );

  setUp(() {
    browser = FakeBrowser();
    routes = FakeTokenRoutes();
    secrets = FakeStorageArea();
    checked = [];
  });

  test('GH22-AC14 the app opens the hand-off with its client and https '
      'redirect, trades the code, and keeps the session secret', () async {
    final app = controller();
    final message = await app.signInWithGitHub(serverUrl: server);
    expect(message, 'Signed in as Ada. Connected.');

    final opened = browser.opened.single;
    expect(opened.host, 'atode.example');
    expect(opened.path, '/app/oauth/ios');
    expect(opened.url.path, '/oauth/authorize');
    final query = opened.url.queryParameters;
    expect(query['client_id'], 'atode-ios');
    expect(query['redirect_uri'], _redirect);
    expect(query['label'], 'iPhone app');
    expect(query['code_challenge_method'], 'S256');
    expect(query['installation_id'], matches(RegExp(r'^[A-Za-z0-9_-]{8,64}$')));

    final token = routes.tokenCalls.single;
    expect(token['client_id'], 'atode-ios');
    expect(token['redirect_uri'], _redirect);
    expect(token['code'], 'code-1');
    expect(token['code_verifier'], isNotEmpty);

    expect(checked.single.token, refresh);
    expect(app.accountName, 'Ada');
    expect(app.connection, 'Signed in with GitHub as Ada, on atode.example.');
  });

  group('GH22-AC14 the Android app', () {
    const redirect = 'https://atode.example/app/oauth/android';

    test('opens the hand-off with its client and its redirect', () async {
      browser.answer = (state) =>
          '$redirect?code=code-1&state=$state&iss=https%3A%2F%2Fatode.example';
      final app = controller(client: AppClient.android);
      expect(
        await app.signInWithGitHub(serverUrl: server),
        'Signed in as Ada. Connected.',
      );
      final opened = browser.opened.single;
      expect(opened.path, '/app/oauth/android');
      expect(opened.url.queryParameters['client_id'], 'atode-android');
      expect(opened.url.queryParameters['redirect_uri'], redirect);
      expect(opened.url.queryParameters['label'], 'Android app');
      expect(routes.tokenCalls.single['client_id'], 'atode-android');
      expect(routes.tokenCalls.single['redirect_uri'], redirect);
      expect(checked.single.token, refresh);
    });

    test('refuses the redirect of the iOS app', () async {
      final app = controller(client: AppClient.android);
      expect(await app.signInWithGitHub(serverUrl: server), 'Sign-in failed.');
      expect(routes.tokenCalls, isEmpty);
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
    });

    test('GH22-AC21 says when the browser does not know this app', () async {
      browser.error = PlatformException(code: 'unverified');
      final app = controller(client: AppClient.android);
      expect(
        await app.signInWithGitHub(serverUrl: server),
        'This sign-in needs the app from Google Play and a server that is '
        'set up for it. Use a token for atode.example.',
      );
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
    });
  });

  group('GH22-AC14 an answer that is not for this request stores '
      'nothing', () {
    Future<void> expectNothing(String message, String expected) async {
      expect(message, expected);
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
      expect(checked, isEmpty);
    }

    test('a wrong state', () async {
      browser.answer = (_) =>
          '$_redirect?code=code-1&state=other&iss=https%3A%2F%2Fatode.example';
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'Sign-in failed.',
      );
      expect(routes.tokenCalls, isEmpty);
    });

    test('a wrong iss', () async {
      browser.answer = (state) =>
          '$_redirect?code=code-1&state=$state&iss=https%3A%2F%2Fevil.example';
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'Sign-in failed.',
      );
      expect(routes.tokenCalls, isEmpty);
    });

    test('another redirect address', () async {
      browser.answer = (state) =>
          'https://evil.example/app/oauth/ios?code=code-1&state=$state'
          '&iss=https%3A%2F%2Fatode.example';
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'Sign-in failed.',
      );
    });

    test('an error from the server', () async {
      browser.answer = (state) =>
          '$_redirect?error=access_denied&state=$state'
          '&iss=https%3A%2F%2Fatode.example';
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'Not invited, or the sign-in was denied.',
      );
    });

    test('a cancel', () async {
      browser.error = PlatformException(code: 'canceled');
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'You stopped the sign-in.',
      );
    });

    test('a browser that fails', () async {
      browser.error = PlatformException(code: 'failed');
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'The GitHub sign-in did not open. Use a passkey or a token.',
      );
    });

    test('a refused code', () async {
      routes.tokenStatus = 400;
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: server),
        'Sign-in failed.',
      );
    });

    test('a URL that is not https', () async {
      await expectNothing(
        await controller().signInWithGitHub(serverUrl: 'http://atode.example'),
        MobileController.httpOnlyLoopback,
      );
      expect(browser.opened, isEmpty);
    });
  });

  test('GH22-AC15 sign-out after a GitHub sign-in revokes the session, and '
      'no secret is in a message or the file-backed store', () async {
    final area = memoryArea();
    final app = controller(area: area);
    final message = await app.signInWithGitHub(serverUrl: server);
    final stored = jsonEncode(area.values);
    for (final secret in [refresh, access, 'code-1']) {
      expect(message, isNot(contains(secret)));
      expect(stored, isNot(contains(secret)));
    }
    await app.signOut();
    expect(routes.revoked, [refresh]);
    expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
  });

  group('GH22-AC11 the sync screen', () {
    Future<void> open(WidgetTester tester, TargetPlatform platform) async {
      debugDefaultTargetPlatformOverride = platform;
      answerPendingShare(tester, null);
      await pumpApp(
        tester,
        AtodeMobileApp(controller: controller(client: null)),
      );
      await tester.pumpAndSettle();
      await goTo(tester, 'settings');
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('shows passkey, GitHub, and token, in this order, on '
          '${platform.name}', (tester) async {
        await open(tester, platform);
        double top(String key) =>
            tester.getTopLeft(find.byKey(ValueKey(key))).dy;
        expect(top('passkey-sign-in'), lessThan(top('github-sign-in')));
        expect(
          top('github-sign-in'),
          lessThan(tester.getTopLeft(find.text('Or use a token instead')).dy),
        );
        expect(find.text('Sign in with GitHub'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('signs in with GitHub on the production server', (
      tester,
    ) async {
      browser.answer = (state) =>
          'https://atode.nakamadevs.com/app/oauth/ios?code=code-1'
          '&state=$state&iss=https%3A%2F%2Fatode.nakamadevs.com';
      await open(tester, TargetPlatform.iOS);
      await tester.tap(find.byKey(const ValueKey('github-sign-in')));
      await tester.pumpAndSettle();
      expect(browser.opened.single.host, 'atode.nakamadevs.com');
      expect(
        find.text('Signed in with GitHub as Ada, on atode.nakamadevs.com.'),
        findsOneWidget,
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('has no GitHub button below iOS 17.4', (tester) async {
      browser = FakeBrowser(supported: false);
      await open(tester, TargetPlatform.iOS);
      expect(find.byKey(const ValueKey('passkey-sign-in')), findsOneWidget);
      expect(find.byKey(const ValueKey('github-sign-in')), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('has no GitHub button on Android with no Auth Tab and no '
        'verified App Link', (tester) async {
      browser = FakeBrowser(supported: false);
      await open(tester, TargetPlatform.android);
      expect(find.byKey(const ValueKey('passkey-sign-in')), findsOneWidget);
      expect(find.byKey(const ValueKey('token')), findsOneWidget);
      expect(find.byKey(const ValueKey('github-sign-in')), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
