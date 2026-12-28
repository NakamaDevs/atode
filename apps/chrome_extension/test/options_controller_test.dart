import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/atode_local.dart';
import 'package:test/test.dart';

const token = 'a-token-that-has-thirty-two-char';

final class FakeOptionsBackend implements OptionsBackend {
  SyncSettings? stored;
  Map<String, Object?> reply = {'check': 'connected'};
  Object? sendError;
  final sent = <Map<String, Object?>>[];

  /// The replies by message type, for the sign-in messages (GH-53).
  final replies = <String, Map<String, Object?>>{};
  String? returned = 'https://x.chromiumapp.org/oauth?code=c';
  Object? launchError;
  final launched = <String>[];

  @override
  Future<({String name, String label})?> account() async {
    final reply = replies['account'] ?? const {};
    final name = reply['name'];
    return name is String
        ? (name: name, label: reply['label']! as String)
        : null;
  }

  @override
  String get redirectUri => 'https://x.chromiumapp.org/oauth';

  @override
  String get deviceLabel => 'Chrome on macOS';

  @override
  Future<String?> launchSignIn(String url) async {
    launched.add(url);
    if (launchError != null) throw launchError!;
    return returned;
  }

  @override
  Future<SyncSettings?> settings() async => stored;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (sendError != null) throw sendError!;
    return replies[message['type']] ?? reply;
  }
}

void main() {
  late FakeOptionsBackend backend;
  late OptionsController controller;

  setUp(() {
    backend = FakeOptionsBackend();
    controller = OptionsController(backend);
  });

  group('M5-AC2: OptionsController', () {
    test('GH31-AC7: with no stored settings the server URL is the public '
        'Atode server', () async {
      expect(controller.state.serverUrl, 'https://atode.nakamadevs.com/');
      await controller.start();
      expect(controller.state.serverUrl, 'https://atode.nakamadevs.com/');
      expect(controller.state.token, '');
    });

    test('GH31-AC8: a stored old server URL stays', () async {
      backend.stored = SyncSettings.parse(
        serverUrl: 'https://atode-hdd.exe.xyz/',
        token: token,
      );
      await controller.start();
      expect(controller.state.serverUrl, 'https://atode-hdd.exe.xyz/');
    });

    test('GH54-AC40: start shows the stored server URL and never the '
        'stored token', () async {
      backend.stored = SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: token,
      );
      await controller.start();
      expect(controller.state.serverUrl, 'http://localhost:8190/');
      expect(controller.state.token, '');
      expect(controller.state.signedIn, isTrue);
      expect(controller.state.notice, isNull);
    });

    test('GH54-AC40: an empty token keeps the sign-in of the same '
        'server', () async {
      backend.stored = SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: token,
      );
      await controller.start();
      await controller.save('http://localhost:8190', '');
      expect(backend.sent, [
        {'type': 'saveSettings', 'serverUrl': 'http://localhost:8190/'},
      ]);
      expect(controller.state.notice, 'Connected.');
      expect(controller.state.signedIn, isTrue);
    });

    test('GH54-AC40: an empty token for another server asks for a '
        'token', () async {
      backend.stored = SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: token,
      );
      await controller.start();
      await controller.save('https://other.example', '');
      expect(backend.sent, isEmpty);
      expect(controller.state.notice, contains('Paste a token'));
    });

    test('an empty token with no sign-in is invalid input', () async {
      await controller.save('http://localhost:8190', '');
      expect(backend.sent, isEmpty);
      expect(controller.state.notice, contains('32'));
      expect(controller.state.signedIn, isFalse);
    });

    test('GH54-AC40: after a save the token field is empty', () async {
      await controller.save('http://localhost:8190', token);
      expect(controller.state.token, '');
      expect(controller.state.signedIn, isTrue);
      expect(controller.state.serverUrl, 'http://localhost:8190/');
    });

    for (final (check, notice) in [
      ('connected', 'Connected.'),
      ('unauthenticated', 'The server refused the token.'),
      ('unreachable', 'Could not reach the server.'),
    ]) {
      test(
        'save sends the settings to the worker and shows "$notice"',
        () async {
          backend.reply = {'check': check};
          await controller.save('http://localhost:8190', token);
          expect(backend.sent, [
            {
              'type': 'saveSettings',
              'serverUrl': 'http://localhost:8190/',
              'token': token,
            },
          ]);
          expect(controller.state.notice, notice);
          expect(controller.state.busy, isFalse);
        },
      );
    }

    test('invalid input shows the reason and sends nothing', () async {
      await controller.save('localhost', token);
      expect(controller.state.notice, contains('http'));
      await controller.save('http://localhost:8190', 'short');
      expect(controller.state.notice, contains('32'));
      expect(backend.sent, isEmpty);
    });

    test('an error from the worker shows its text', () async {
      backend.reply = {'error': 'Storage is full.'};
      await controller.save('http://localhost:8190', token);
      expect(controller.state.notice, 'Storage is full.');
    });

    test('a worker that does not answer shows a notice', () async {
      backend.sendError = StateError('no receiver');
      await controller.save('http://localhost:8190', token);
      expect(controller.state.notice, 'The extension did not answer.');
      expect(controller.state.busy, isFalse);
    });

    test(
      'turn off asks the worker to clear and shows "Sync is off."',
      () async {
        backend.reply = {'ok': true};
        await controller.turnOff();
        expect(backend.sent, [
          {'type': 'clearSettings'},
        ]);
        expect(controller.state.notice, 'Sync is off.');
        expect(controller.state.serverUrl, '');
        expect(controller.state.token, '');
      },
    );
  });

  group('GH53-AC31: Sign in', () {
    setUp(() {
      backend.replies
        ..['beginSignIn'] = {'url': 'https://atode.example/oauth/authorize?x'}
        ..['finishSignIn'] = {
          'check': 'connected',
          'name': 'Ada',
          'label': 'Chrome on macOS',
        }
        ..['account'] = const {};
    });

    test('asks the worker for the page, opens the window, and gives the '
        'worker the result', () async {
      await controller.signIn('https://atode.example');
      expect(backend.sent, [
        {
          'type': 'beginSignIn',
          'serverUrl': 'https://atode.example/',
          'redirectUri': 'https://x.chromiumapp.org/oauth',
          'label': 'Chrome on macOS',
        },
        {
          'type': 'finishSignIn',
          'url': 'https://x.chromiumapp.org/oauth?code=c',
        },
      ]);
      expect(backend.launched, ['https://atode.example/oauth/authorize?x']);
      expect(controller.state.signedIn, isTrue);
      expect(controller.state.account, 'Ada');
      expect(controller.state.device, 'Chrome on macOS');
      expect(controller.state.notice, 'Connected.');
      expect(controller.state.busy, isFalse);
      expect(controller.state.token, '');
    });

    test('a bad server URL opens no window', () async {
      await controller.signIn('not a url');
      expect(backend.sent, isEmpty);
      expect(backend.launched, isEmpty);
      expect(controller.state.notice, contains('http or https'));
    });

    test('the error of the worker shows, and nothing is signed in', () async {
      for (final error in ['Sign-in failed.', 'Not invited.']) {
        backend.replies['finishSignIn'] = {'error': error};
        await controller.signIn('https://atode.example');
        expect(controller.state.notice, error);
        expect(controller.state.signedIn, isFalse);
        expect(controller.state.account, isNull);
      }
    });

    test('a closed window is told to the worker, which drops the '
        'request', () async {
      backend
        ..returned = null
        ..replies['finishSignIn'] = {'error': 'Sign-in was canceled.'};
      await controller.signIn('https://atode.example');
      expect(backend.sent.last, {'type': 'finishSignIn'});
      expect(controller.state.notice, 'Sign-in was canceled.');
      expect(controller.state.busy, isFalse);
    });

    test('a window that fails is a canceled sign-in', () async {
      backend
        ..launchError = Exception('The user did not approve access.')
        ..replies['finishSignIn'] = {'error': 'Sign-in was canceled.'};
      await controller.signIn('https://atode.example');
      expect(backend.sent.last, {'type': 'finishSignIn'});
      expect(controller.state.signedIn, isFalse);
    });

    test('a worker that does not start the sign-in shows its error', () async {
      backend.replies['beginSignIn'] = {'error': 'No.'};
      await controller.signIn('https://atode.example');
      expect(backend.launched, isEmpty);
      expect(controller.state.notice, 'No.');
    });
  });

  test('GH53-AC32: the device name comes from the platform of the '
      'browser', () {
    expect(browserLabel('macOS', 'MacIntel'), 'Chrome on macOS');
    expect(browserLabel('', 'MacIntel'), 'Chrome on macOS');
    expect(browserLabel('Windows', ''), 'Chrome on Windows');
    expect(browserLabel('Linux', ''), 'Chrome on Linux');
    expect(browserLabel('Chrome OS', ''), 'Chrome on ChromeOS');
    expect(browserLabel('', 'Linux x86_64'), 'Chrome on Linux');
    expect(browserLabel('', ''), 'Chrome');
  });

  group('GH53-AC32: Signed in', () {
    test('start shows the account and the device of a sign-in', () async {
      backend
        ..stored = SyncSettings.parse(
          serverUrl: 'https://atode.example/',
          token: token,
        )
        ..replies['account'] = {'name': 'Ada', 'label': 'Chrome on macOS'};
      await controller.start();
      expect(controller.state.account, 'Ada');
      expect(controller.state.device, 'Chrome on macOS');
      expect(
        controller.state.signedInText,
        'Signed in as Ada (Chrome on macOS)',
      );
    });

    test('a save with an empty token keeps the account and the '
        'device', () async {
      backend
        ..stored = SyncSettings.parse(
          serverUrl: 'https://atode.example/',
          token: token,
        )
        ..replies['account'] = {'name': 'Ada', 'label': 'Chrome on macOS'};
      await controller.start();
      await controller.save('https://atode.example/', '');
      expect(controller.state.account, 'Ada');
      expect(controller.state.device, 'Chrome on macOS');
      // A failed check keeps them too.
      backend.reply = {'error': 'no'};
      await controller.save('https://atode.example/', '');
      expect(controller.state.account, 'Ada');
    });

    test('a pasted token has no account name', () async {
      backend
        ..stored = SyncSettings.parse(
          serverUrl: 'https://atode.example/',
          token: token,
        )
        ..replies['account'] = const {};
      await controller.start();
      expect(controller.state.signedIn, isTrue);
      expect(controller.state.account, isNull);
      expect(controller.state.signedInText, isNull);
    });

    test('sign out clears the page', () async {
      backend
        ..stored = SyncSettings.parse(
          serverUrl: 'https://atode.example/',
          token: token,
        )
        ..replies['account'] = {'name': 'Ada', 'label': 'Chrome on macOS'}
        ..replies['clearSettings'] = {'ok': true};
      await controller.start();
      await controller.turnOff();
      expect(backend.sent.last, {'type': 'clearSettings'});
      expect(controller.state.signedIn, isFalse);
      expect(controller.state.account, isNull);
      expect(controller.state.notice, 'Signed out.');
    });
  });

  group('GH132: plain http', () {
    const remote = 'http://192.0.2.10:8190/';

    test('GH132-AC2: "Sign in" and a new token send nothing to an http '
        'server on another computer', () async {
      await controller.start();
      await controller.signIn(remote);
      expect(controller.state.notice, contains('Use https'));
      await controller.save(remote, token);
      expect(controller.state.notice, contains('Use https'));
      expect(backend.sent, isEmpty);
      expect(backend.launched, isEmpty);
    });

    test('GH132-AC3: a stored http sign-in stays', () async {
      backend.stored = SyncSettings.parse(serverUrl: remote, token: token);
      await controller.start();
      expect(controller.state.signedIn, isTrue);
      await controller.save(remote, '');
      expect(backend.sent.single, {
        'type': 'saveSettings',
        'serverUrl': remote,
      });
      expect(controller.state.notice, 'Connected.');
      expect(controller.state.signedIn, isTrue);
    });

    test('GH132-AC3: "Sign in again" and a new token for a stored http '
        'server send nothing, and the sign-in and its name stay', () async {
      backend
        ..stored = SyncSettings.parse(serverUrl: remote, token: token)
        ..replies['account'] = {'name': 'Ada', 'label': 'Chrome on macOS'};
      await controller.start();
      backend.sent.clear();
      for (final step in [
        () => controller.signIn(remote),
        () => controller.save(remote, token),
      ]) {
        await step();
        expect(controller.state.notice, contains('Use https'));
        expect(controller.state.signedIn, isTrue);
        expect(
          controller.state.signedInText,
          'Signed in as Ada (Chrome on macOS)',
        );
      }
      expect(backend.sent, isEmpty);
      expect(backend.launched, isEmpty);
    });

    test(
      'GH132-AC5: opening the page with a sign-in changes nothing',
      () async {
        backend.stored = SyncSettings.parse(serverUrl: remote, token: token);
        await controller.start();
        expect(controller.state.serverUrl, remote);
        expect(controller.state.notice, isNull);
        expect(backend.sent, isEmpty);
      },
    );

    test('GH132-AC2: a server on this computer, or with a port and a path, '
        'gets the sign-in request', () async {
      backend.replies['beginSignIn'] = {'error': 'stop'};
      for (final (raw, url) in [
        ('http://localhost:8190', 'http://localhost:8190/'),
        ('http://[::1]:8190/atode', 'http://[::1]:8190/atode/'),
        ('https://home.example:8443/atode', 'https://home.example:8443/atode/'),
      ]) {
        backend.sent.clear();
        await controller.signIn(raw);
        expect(backend.sent.single['serverUrl'], url, reason: raw);
      }
    });
  });

  group('the account deletion page', () {
    test('is the /delete-account page of the server once signed in', () {
      const state = OptionsState(
        serverUrl: 'https://atode.example.test/',
        signedIn: true,
      );
      expect(
        state.accountDeletionUrl,
        'https://atode.example.test/delete-account',
      );
    });

    test('follows a self-hosted server', () {
      const state = OptionsState(
        serverUrl: 'http://192.0.2.10:8190',
        signedIn: true,
      );
      expect(state.accountDeletionUrl, 'http://192.0.2.10:8190/delete-account');
    });

    test('is null when signed out or for an invalid address', () {
      expect(
        const OptionsState(serverUrl: 'https://atode.example.test/')
            .accountDeletionUrl,
        isNull,
      );
      expect(
        const OptionsState(
          serverUrl: 'not a url',
          signedIn: true,
        ).accountDeletionUrl,
        isNull,
      );
    });
  });
}
