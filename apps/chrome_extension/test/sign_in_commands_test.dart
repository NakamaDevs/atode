import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

import 'support.dart' show plainWorker;

const redirect =
    'https://abcdefghijklmnopabcdefghijklmnop.chromiumapp.org/oauth';
const server = 'https://atode.example/';
final refresh = 'atode_rt_${'a' * 32}${'B' * 43}';

void main() {
  late FakeStorageArea local;
  late FakeStorageArea session;
  late List<SyncSettings?> changes;
  late List<(Uri, Map<String, String>)> posts;
  late ({int status, String body}) tokenAnswer;
  late int revokeStatus;
  Completer<void>? hang;
  late SettingsCredentialStore credentials;
  late WorkerCommands commands;

  setUp(() {
    local = FakeStorageArea();
    session = FakeStorageArea();
    changes = [];
    posts = [];
    revokeStatus = 200;
    hang = null;
    tokenAnswer = (
      status: 200,
      body: jsonEncode({
        'access_token': 'atode_at_access',
        'refresh_token': refresh,
        'token_type': 'Bearer',
        'expires_in': 3600,
        'account_name': 'Ada',
      }),
    );
    final settings = StorageAreaSyncSettings(local);
    credentials = SettingsCredentialStore(settings, session);
    final signIn = SignInCommands(
      settings: settings,
      credentials: credentials,
      session: session,
      local: local,
      post: (url, form) async {
        posts.add((url, form));
        if (url.path == '/oauth/revoke') await hang?.future;
        return url.path == '/oauth/revoke'
            ? (status: revokeStatus, body: '{}')
            : tokenAnswer;
      },
      check: (settings) async => ServerCheck.connected,
      onChanged: changes.add,
      random: Random(7),
    );
    commands = plainWorker(
      settings: SettingsCommands(
        settings,
        (settings) async => ServerCheck.connected,
        onChanged: changes.add,
        onClear: signIn.signedOut,
      ),
      signIn: signIn,
    );
  });

  Future<Map<String, Object?>> begin({String serverUrl = server}) =>
      commands.handle({
        'type': 'beginSignIn',
        'serverUrl': serverUrl,
        'redirectUri': redirect,
        'label': 'Chrome on macOS',
      });

  Uri returned(Uri authorize, Map<String, String> parameters) =>
      Uri.parse(redirect).replace(
        queryParameters: {
          'state': authorize.queryParameters['state']!,
          'iss': 'https://atode.example',
          ...parameters,
        },
      );

  Future<Map<String, Object?>> finish(Uri url) =>
      commands.handle({'type': 'finishSignIn', 'url': '$url'});

  group('GH53-AC31 beginSignIn', () {
    test('answers the authorize URL, and keeps the verifier in the '
        'session store only', () async {
      final reply = await begin();
      final url = Uri.parse(reply['url']! as String);
      expect(url.origin, 'https://atode.example');
      expect(url.path, '/oauth/authorize');
      expect(url.queryParameters['client_id'], 'atode-chrome-extension');
      expect(url.queryParameters['redirect_uri'], redirect);
      expect(url.queryParameters['label'], 'Chrome on macOS');
      expect(url.queryParameters['code_challenge_method'], 'S256');
      expect(reply.keys, ['url']);
      final pending = HandoffRequest.fromJson(
        await session.get(SignInCommands.pendingEntry),
      )!;
      expect(reply['url'], isNot(contains(pending.verifier)));
      expect(await local.get(SignInCommands.pendingEntry), isNull);
      expect(await StorageAreaSyncSettings(local).read(), isNull);
    });

    test('GH53-AC27 sends the same installation ID each time', () async {
      final first = Uri.parse((await begin())['url']! as String);
      final second = Uri.parse((await begin())['url']! as String);
      final id = first.queryParameters['installation_id']!;
      expect(id, hasLength(greaterThanOrEqualTo(16)));
      expect(second.queryParameters['installation_id'], id);
      expect(
        second.queryParameters['state'],
        isNot(first.queryParameters['state']),
      );
      expect(await local.get(SignInCommands.installationKey), id);
    });

    test('GH132-AC2: refuses plain http to another computer', () async {
      final reply = await begin(serverUrl: 'http://192.0.2.10:8190/');
      expect(reply.keys, ['error']);
      expect(reply['error'], contains('Use https'));
      expect(await session.get(SignInCommands.pendingEntry), isNull);
      expect((await begin(serverUrl: 'http://localhost:8080/')).keys, ['url']);
    });

    test('GH132-AC2: the sign-in page keeps the port and the path of the '
        'server', () async {
      final reply = await begin(serverUrl: 'https://home.example:8443/atode');
      expect(
        reply['url'],
        startsWith('https://home.example:8443/atode/oauth/authorize?'),
      );
    });

    test('GH132-AC3: a refused sign-in keeps the stored http '
        'sign-in', () async {
      final store = StorageAreaSyncSettings(local);
      const url = 'http://192.0.2.10:8190/';
      await store.write(SyncSettings.parse(serverUrl: url, token: refresh));
      expect((await begin(serverUrl: url)).keys, ['error']);
      expect((await store.read())!.token, refresh);
      expect(changes, isEmpty);
      expect(posts, isEmpty);
    });

    test('refuses a bad server URL and a redirect that is not of an '
        'extension', () async {
      expect((await begin(serverUrl: 'ftp://x'))['error'], isNotNull);
      final reply = await commands.handle({
        'type': 'beginSignIn',
        'serverUrl': server,
        'redirectUri': 'https://evil.example/oauth',
        'label': 'Chrome',
      });
      expect(reply['error'], isNotNull);
      expect(await session.get(SignInCommands.pendingEntry), isNull);
    });
  });

  group('GH53-AC32 finishSignIn', () {
    test('trades the code, stores the device session, and names the '
        'account', () async {
      final authorize = Uri.parse((await begin())['url']! as String);
      final reply = await finish(returned(authorize, {'code': 'the-code'}));
      expect(reply, {
        'check': 'connected',
        'name': 'Ada',
        'label': 'Chrome on macOS',
      });
      expect(posts.single.$1.path, '/oauth/token');
      expect(posts.single.$2['code'], 'the-code');
      expect(posts.single.$2['redirect_uri'], redirect);

      final stored = await StorageAreaSyncSettings(local).read();
      expect(stored!.serverUrl, server);
      expect(stored.token, refresh);
      final credential = await credentials.read();
      expect(credential!.accessToken, 'atode_at_access');
      expect(credential.rotates, isTrue);
      // The access token is in the session store, never in the lasting one.
      expect(jsonEncode(local.values), isNot(contains('atode_at_access')));
      expect(changes.single!.serverUrl, server);
      // The request is used up.
      expect(await session.get(SignInCommands.pendingEntry), isNull);
      expect(await commands.handle({'type': 'account'}), {
        'name': 'Ada',
        'label': 'Chrome on macOS',
      });
    });

    test('a wrong state, a wrong issuer, or an error saves nothing', () async {
      for (final (change, error) in [
        ({'code': 'c', 'state': 'other'}, 'Sign-in failed.'),
        ({'code': 'c', 'iss': 'https://evil.example'}, 'Sign-in failed.'),
        ({'error': 'access_denied'}, 'Not invited.'),
        ({'error': 'server_error'}, 'Sign-in failed.'),
      ]) {
        final authorize = Uri.parse((await begin())['url']! as String);
        final reply = await finish(returned(authorize, change));
        expect(reply, {'error': error}, reason: '$change');
      }
      expect(posts, isEmpty);
      expect(await StorageAreaSyncSettings(local).read(), isNull);
      expect(changes, isEmpty);
    });

    test('a returned URL works one time', () async {
      final authorize = Uri.parse((await begin())['url']! as String);
      final url = returned(authorize, {'code': 'the-code'});
      await finish(url);
      expect(await finish(url), {'error': 'Sign-in failed.'});
      expect(posts, hasLength(1));
    });

    test('a refused code saves nothing', () async {
      tokenAnswer = (status: 400, body: '{"error":"invalid_grant"}');
      final authorize = Uri.parse((await begin())['url']! as String);
      final reply = await finish(returned(authorize, {'code': 'c'}));
      expect(reply, {'error': 'Sign-in failed.'});
      expect(await StorageAreaSyncSettings(local).read(), isNull);
    });

    test('with no window result the sign-in is canceled', () async {
      await begin();
      final reply = await commands.handle({'type': 'finishSignIn'});
      expect(reply, {'error': 'Sign-in was canceled.'});
      expect(await session.get(SignInCommands.pendingEntry), isNull);
    });

    test('no reply holds a token', () async {
      final authorize = Uri.parse((await begin())['url']! as String);
      final reply = await finish(returned(authorize, {'code': 'the-code'}));
      expect(jsonEncode(reply), isNot(contains('atode_')));
    });
  });

  group('GH53-AC32 sign out', () {
    Future<void> signIn() async {
      final authorize = Uri.parse((await begin())['url']! as String);
      await finish(returned(authorize, {'code': 'the-code'}));
      posts.clear();
      changes.clear();
    }

    test('revokes the device and clears the settings', () async {
      await signIn();
      final reply = await commands.handle({'type': 'clearSettings'});
      expect(reply, {'ok': true});
      expect(posts.single.$1.path, '/oauth/revoke');
      expect(posts.single.$2, {'token': refresh});
      expect(await StorageAreaSyncSettings(local).read(), isNull);
      expect(await commands.handle({'type': 'account'}), isEmpty);
      expect(changes, [null]);
    });

    test('clears the settings when the server does not answer', () async {
      await signIn();
      revokeStatus = 503;
      expect(await commands.handle({'type': 'clearSettings'}), {'ok': true});
      expect(await StorageAreaSyncSettings(local).read(), isNull);
    });

    test('clears the settings before a server that never answers', () async {
      await signIn();
      hang = Completer<void>();
      changes.clear();
      final cleared = commands.handle({'type': 'clearSettings'});
      await pumpEventQueue();
      // The revoke call still waits, and the sign-in is gone.
      expect(posts.last.$1.path, '/oauth/revoke');
      expect(await StorageAreaSyncSettings(local).read(), isNull);
      expect(changes, [null]);
      hang!.complete();
      expect(await cleared, {'ok': true});
    });

    test('does not send a pasted token to revoke', () async {
      await commands.handle({
        'type': 'saveSettings',
        'serverUrl': server,
        'token': 'a-token-that-has-thirty-two-char',
      });
      await commands.handle({'type': 'clearSettings'});
      expect(posts, isEmpty);
    });

    test('a pasted token drops the name of the earlier sign-in', () async {
      await signIn();
      await commands.handle({
        'type': 'saveSettings',
        'serverUrl': server,
        'token': 'a-token-that-has-thirty-two-char',
      });
      expect(await commands.handle({'type': 'account'}), {'signedIn': true});
    });
  });
}
