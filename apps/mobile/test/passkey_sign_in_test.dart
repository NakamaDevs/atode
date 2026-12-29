import 'dart:convert';

import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/app_client.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/passkey_sign_in.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const server = 'https://atode.example/';
const refresh =
    'atode_rt_0123456789abcdef0123456789abcdef'
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const access = 'atode_at_synthetic-access-token';

/// The passkey sheet of the system, faked (GH22-AC12, AC13).
final class FakeSheet implements PasskeyPlatform {
  final asked = <({String rpId, String challenge})>[];
  Object? error;

  @override
  Future<PasskeyAssertion> signIn(String rpId, String challenge) async {
    asked.add((rpId: rpId, challenge: challenge));
    if (error case final e?) throw e;
    return PasskeyAssertion(
      credentialId: 'cred-1',
      clientDataJson: 'Y2xpZW50',
      authenticatorData: 'YXV0aA',
      signature: 'c2ln',
      userHandle: 'dXNlcg',
    );
  }
}

/// The two passkey routes and the revoke route, faked.
final class FakeRoutes {
  final calls = <({Uri url, Map<String, Object?> body})>[];
  final revoked = <String>[];
  int signInStatus = 200;
  bool revokeFails = false;

  Future<({int status, String body})> postJson(
    Uri url,
    Map<String, Object?> body,
  ) async {
    calls.add((url: url, body: body));
    if (url.path.endsWith('/auth/passkey/options')) {
      return (
        status: 200,
        body: jsonEncode({'challenge': 'chal-1', 'rpId': 'atode.example'}),
      );
    }
    if (signInStatus != 200) {
      return (status: signInStatus, body: '{"error":"refused"}');
    }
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

  Future<({int status, String body})> postForm(
    Uri url,
    Map<String, String> body,
  ) async {
    if (revokeFails) throw StateError('offline');
    revoked.add(body['token']!);
    return (status: 200, body: '{}');
  }
}

void main() {
  late FakeSheet sheet;
  late FakeRoutes routes;
  late FakeStorageArea secrets;
  late List<SyncSettings> checked;

  MobileController controller([AppClient? client = AppClient.ios]) =>
      MobileController.open(
        memoryArea(),
        client: client,
        secrets: secrets,
        clock: () => DateTime.utc(2026, 12, 14, 9),
        open: (_) => (backend: FakeServer(), close: () {}),
        check: (settings) async {
          checked.add(settings);
          return ServerCheck.connected;
        },
        passkeys: sheet,
        postJson: routes.postJson,
        postForm: routes.postForm,
      );

  setUp(() {
    sheet = FakeSheet();
    routes = FakeRoutes();
    secrets = FakeStorageArea();
    checked = [];
  });

  test('GH22-AC12 a passkey sign-in posts the assertion with the app '
      'members, and keeps the session in the secure store', () async {
    final app = controller();
    final message = await app.signInWithPasskey(serverUrl: server);
    expect(message, 'Signed in as Ada. Connected.');

    final options = routes.calls.first;
    expect(options.url.toString(), '${server}auth/passkey/options');
    expect(options.body, {'purpose': 'sign-in', 'client_id': 'atode-ios'});
    expect(sheet.asked.single, (rpId: 'atode.example', challenge: 'chal-1'));

    final signIn = routes.calls.last;
    expect(signIn.url.toString(), '${server}auth/passkey/sign-in');
    expect(signIn.body, {
      'id': 'cred-1',
      'clientDataJSON': 'Y2xpZW50',
      'authenticatorData': 'YXV0aA',
      'signature': 'c2ln',
      'userHandle': 'dXNlcg',
      'client_id': 'atode-ios',
      'label': 'iPhone app',
      'installation_id': isA<String>(),
    });

    final settings = SyncSettings.fromJson(
      await secrets.get(StorageAreaSyncSettings.key),
    );
    expect(settings!.serverUrl, server);
    expect(settings.token, refresh);
    expect(checked.single.token, refresh);
    expect(app.serverUrl, server);
    expect(app.accountName, 'Ada');
  });

  test('GH22-AC12 the installation ID is made one time and reused', () async {
    final app = controller();
    await app.signInWithPasskey(serverUrl: server);
    await app.signInWithPasskey(serverUrl: server);
    final ids = [
      for (final call in routes.calls)
        if (call.url.path.endsWith('sign-in')) call.body['installation_id'],
    ];
    expect(ids, hasLength(2));
    expect(ids.first, ids.last);
    expect(ids.first as String, matches(RegExp(r'^[A-Za-z0-9_-]{8,64}$')));
  });

  group('GH22-AC13 a sheet or a server that does not sign in stores '
      'nothing', () {
    Future<void> expectNothing(String message, String expected) async {
      expect(message, expected);
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
      expect(checked, isEmpty);
    }

    test('cancel', () async {
      sheet.error = PlatformException(code: 'canceled');
      await expectNothing(
        await controller().signInWithPasskey(serverUrl: server),
        'The sign-in stopped. If iOS showed no passkey, this phone has none '
        'for atode.example. Make one in the Atode web app, or use a token.',
      );
    });

    test('no passkey on the phone', () async {
      sheet.error = PlatformException(code: 'failed');
      await expectNothing(
        await controller().signInWithPasskey(serverUrl: server),
        'No passkey for atode.example on this phone. Make one in the Atode '
        'web app, or use a token.',
      );
    });

    test('the server refuses', () async {
      routes.signInStatus = 403;
      await expectNothing(
        await controller().signInWithPasskey(serverUrl: server),
        'The server refused the passkey.',
      );
    });

    test('a URL that is not https', () async {
      await expectNothing(
        await controller().signInWithPasskey(serverUrl: 'http://atode.example'),
        MobileController.httpOnlyLoopback,
      );
      expect(routes.calls, isEmpty);
    });
  });

  test('GH22-AC12 the Android app signs in as atode-android', () async {
    final app = controller(AppClient.android);
    expect(
      await app.signInWithPasskey(serverUrl: server),
      'Signed in as Ada. Connected.',
    );
    expect(routes.calls.first.body, {
      'purpose': 'sign-in',
      'client_id': 'atode-android',
    });
    expect(routes.calls.last.body['client_id'], 'atode-android');
    expect(routes.calls.last.body['label'], 'Android app');
    expect(checked.single.token, refresh);
  });

  group('GH22-AC21 on Android the message says what happened', () {
    for (final (code, expected) in [
      (
        'canceled',
        'The sign-in stopped. If Android showed no passkey, this device has '
            'none for atode.example. Make one in the Atode web app, or use a '
            'token.',
      ),
      (
        'noPasskey',
        'No passkey for atode.example on this device. Make one in the Atode '
            'web app, or use a token.',
      ),
      ('unsupported', 'This device cannot use passkeys here. Use a token.'),
      (
        'unverified',
        'This sign-in needs the app from Google Play and a server that is '
            'set up for it. Use a token for atode.example.',
      ),
      (
        'failed',
        'The passkey sign-in did not work. Try again, or use a token.',
      ),
    ]) {
      test(code, () async {
        sheet.error = PlatformException(code: code);
        final message = await controller(AppClient.android)
            .signInWithPasskey(serverUrl: server);
        expect(message, expected);
        expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
        expect(checked, isEmpty);
        expect(routes.calls, hasLength(1));
      });
    }
  });

  group('GH22-AC15 sign out', () {
    test('revokes the session, then deletes it', () async {
      final app = controller();
      await app.signInWithPasskey(serverUrl: server);
      await app.signOut();
      expect(routes.revoked, [refresh]);
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
      expect(app.accountName, isNull);
      expect(app.serverUrl, isNull);
    });

    test('deletes the session when the revoke call fails', () async {
      final app = controller();
      await app.signInWithPasskey(serverUrl: server);
      routes.revokeFails = true;
      await app.signOut();
      expect(await secrets.get(StorageAreaSyncSettings.key), isNull);
    });

    test('a pasted token is not revoked', () async {
      final app = controller();
      await app.connect(serverUrl: server, token: 'atode_${'x' * 43}');
      await app.signOut();
      expect(routes.revoked, isEmpty);
    });

    test('no token is in a message or the file-backed store', () async {
      final area = memoryArea();
      final app = MobileController.open(
        area,
        client: AppClient.ios,
        secrets: secrets,
        open: (_) => (backend: FakeServer(), close: () {}),
        check: (_) async => ServerCheck.connected,
        passkeys: sheet,
        postJson: routes.postJson,
        postForm: routes.postForm,
      );
      final message = await app.signInWithPasskey(serverUrl: server);
      final stored = jsonEncode(area.values);
      for (final secret in [refresh, access, 'c2ln', 'chal-1']) {
        expect(message, isNot(contains(secret)));
        expect(stored, isNot(contains(secret)));
      }
    });
  });

  group('GH22-AC11 the sync screen', () {
    Future<void> open(WidgetTester tester, TargetPlatform platform) async {
      debugDefaultTargetPlatformOverride = platform;
      answerPendingShare(tester, null);
      await pumpApp(tester, AtodeMobileApp(controller: controller(null)));
      await tester.pumpAndSettle();
      await goTo(tester, 'settings');
    }

    testWidgets('shows the passkey button above the token on iOS', (
      tester,
    ) async {
      await open(tester, TargetPlatform.iOS);
      final passkey = tester.getTopLeft(
        find.byKey(const ValueKey('passkey-sign-in')),
      );
      final token = tester.getTopLeft(find.byKey(const ValueKey('token')));
      expect(passkey.dy, lessThan(token.dy));
      expect(find.text('Sign in with a passkey'), findsOneWidget);
      expect(find.text('Or use a token instead'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('signs in with the production server by default', (
      tester,
    ) async {
      await open(tester, TargetPlatform.iOS);
      await tester.tap(find.byKey(const ValueKey('passkey-sign-in')));
      await tester.pumpAndSettle();
      expect(
        routes.calls.first.url.toString(),
        'https://atode.nakamadevs.com/auth/passkey/options',
      );
      expect(
        find.text('Signed in with a passkey as Ada, on atode.nakamadevs.com.'),
        findsOneWidget,
      );
      expect(find.textContaining('saved token'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('signs in on Android as the Android app', (tester) async {
      await open(tester, TargetPlatform.android);
      await tester.tap(find.byKey(const ValueKey('passkey-sign-in')));
      await tester.pumpAndSettle();
      expect(routes.calls.first.body['client_id'], 'atode-android');
      expect(
        find.text('Signed in with a passkey as Ada, on atode.nakamadevs.com.'),
        findsOneWidget,
      );
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
