import 'dart:convert';

import 'package:atode_client/atode_client.dart'
    show ServerpodClientUnknownHttpException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import 'support.dart';

const _url = 'http://localhost:8080';
const _token = 'synthetic-token-0123456789-abcdefghijklmnop';

Link _remote(String path, String title) => Link.capture(
  url: 'https://atode-e2e.example/$path',
  title: title,
  savedAt: DateTime.utc(2026, 12, 14, 8),
  source: LinkSource.manual,
);

void main() {
  late FakeStorageArea files;
  late FakeStorageArea secrets;
  late FakeServer server;
  late List<SyncSettings> checks;
  late ServerCheck answer;

  setUp(() {
    files = memoryArea();
    secrets = memoryArea();
    server = FakeServer();
    checks = [];
    answer = ServerCheck.connected;
  });

  MobileController controller() => controllerFor(
    files,
    secrets: secrets,
    server: server,
    check: (settings) async {
      checks.add(settings);
      return answer;
    },
  );

  // The fake area waits for a timer, which a widget test does not run
  // outside a pump: so the tests read and write its map.
  void connected() => secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
    'serverUrl': '$_url/',
    'token': _token,
  });

  Future<void> start(WidgetTester tester, MobileController c) async {
    answerPendingShare(tester, null);
    await pumpApp(tester, AtodeMobileApp(controller: c));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String url, String token) async {
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('server-url')), url);
    await tester.enterText(find.byKey(const ValueKey('token')), token);
    await tester.tap(find.byKey(const ValueKey('save-sync')));
    await tester.pumpAndSettle();
  }

  testWidgets('GH20-AC1 Save stores the settings only in the secure store', (
    tester,
  ) async {
    await start(tester, controller());
    await save(tester, _url, _token);
    expect(jsonDecode(secrets.values[StorageAreaSyncSettings.key]!), {
      'serverUrl': '$_url/',
      'token': _token,
    });
    for (final json in files.values.values) {
      expect(json, isNot(contains(_token)));
    }
    expect(
      find.text('Connected to localhost:8080 with a saved token.'),
      findsOneWidget,
    );
    final field = tester.widget<ShadInput>(find.byKey(const ValueKey('token')));
    expect(field.controller!.text, isEmpty);
    expect(field.obscureText, isTrue);
    expect(find.textContaining(_token), findsNothing);
  });

  for (final (name, url, token, reason) in [
    (
      'a URL that is not http or https',
      'ftp://example.com',
      _token,
      'Enter an http or https URL with a host, and no ? or # part.',
    ),
    (
      'a token that is too short',
      _url,
      'short',
      'The token needs at least 32 characters.',
    ),
    (
      'plain http to a host that is not this phone',
      'http://nas.local:8080',
      _token,
      'Use https. Plain http works only for a server on this phone.',
    ),
  ]) {
    testWidgets('GH20-AC2 refuses $name', (tester) async {
      await start(tester, controller());
      await save(tester, url, token);
      expect(find.text(reason), findsOneWidget);
      expect(secrets.values, isEmpty);
      expect(checks, isEmpty);
      final field = tester.widget<ShadInput>(
        find.byKey(const ValueKey('token')),
      );
      expect(field.controller!.text, token);
    });
  }

  test('the sync line names the app, not the extension', () {
    expect(
      MobileController.syncText((
        on: true,
        syncedAt: null,
        error: 'the server sent a link the extension cannot read',
        retryAt: null,
        unsynced: 0,
      )),
      'Sync failed: the server sent a link the app cannot read.',
    );
  });

  for (final (result, message) in [
    (ServerCheck.connected, 'Connected.'),
    (ServerCheck.unauthenticated, 'The server refused the token.'),
    (ServerCheck.unreachable, 'Could not reach the server.'),
  ]) {
    testWidgets('GH20-AC3 Save checks the server once: $message', (
      tester,
    ) async {
      answer = result;
      await start(tester, controller());
      await save(tester, _url, _token);
      expect(checks, hasLength(1));
      expect(checks.single.serverUrl, '$_url/');
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('GH20-AC4 syncs at start, on resume, after a share, and on '
      'pull to refresh', (tester) async {
    connected();
    server.put(LinkState.created(_remote('start', 'Synthetic from start')));
    await start(tester, controller());
    expect(find.text('Synthetic from start'), findsOneWidget);
    expect(find.textContaining('Synced at'), findsOneWidget);

    server.put(LinkState.created(_remote('resume', 'Synthetic on resume')));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Synthetic on resume'), findsOneWidget);

    await sendShare(
      tester,
      SharedItem(text: 'Synthetic shared https://atode-e2e.example/shared'),
    );
    await tester.pumpAndSettle();
    expect(server.states.keys, isNot(contains('atode-e2e.example/shared')));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(
      server.states.values.map((s) => s.link.url),
      contains('https://atode-e2e.example/shared'),
    );

    server.put(LinkState.created(_remote('pull', 'Synthetic on pull')));
    await tester.fling(
      find.byKey(const ValueKey('links')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Synthetic on pull'), findsOneWidget);
  });

  testWidgets('GH20-AC5 a refused token shows a sync error with no secrets', (
    tester,
  ) async {
    connected();
    server.failure = ServerpodClientUnknownHttpException(
      'synthetic server text: token $_token is revoked',
      401,
    );
    await start(tester, controller());
    await sendShare(
      tester,
      SharedItem(text: 'https://atode-e2e.example/offline'),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-row')), findsOneWidget);
    expect(
      find.text('Sync failed: the server refused the token.'),
      findsOneWidget,
    );
    expect(find.textContaining(_token), findsNothing);
    expect(find.textContaining('synthetic server text'), findsNothing);
  });

  testWidgets('GH20-AC6 Sign out clears the secrets and keeps the links', (
    tester,
  ) async {
    connected();
    secrets.values[SettingsCredentialStore.accessKey] = '{"for":"x"}';
    server.put(LinkState.created(_remote('kept', 'Synthetic kept')));
    await start(tester, controller());
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('sign-out')));
    await tester.pumpAndSettle();
    expect(secrets.values, isEmpty);
    expect(
      find.text('Connected to localhost:8080 with a saved token.'),
      findsNothing,
    );
    // One line tells the state, and no second message repeats it
    // (GH22-AC19).
    expect(find.text('Sync is off.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sync-back')));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic kept'), findsOneWidget);
    expect(find.textContaining('Synced at'), findsNothing);
  });

  testWidgets('GH22-AC19 the first line says that sync is off', (tester) async {
    await start(tester, controller());
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('connection'));
    expect(tester.widget<Text>(line).data, 'Sync is off.');
    expect(
      tester.getTopLeft(line).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('server-url'))).dy),
    );
    expect(find.byKey(const ValueKey('sign-out')), findsNothing);
  });

  testWidgets('GH22-AC19 the first line names the host of a saved token', (
    tester,
  ) async {
    connected();
    await start(tester, controller());
    await tester.tap(find.byKey(const ValueKey('open-sync')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('connection'))).data,
      'Connected to localhost:8080 with a saved token.',
    );
    expect(find.text('A token is saved.'), findsNothing);
    expect(find.byKey(const ValueKey('saved-url')), findsNothing);
  });
}
