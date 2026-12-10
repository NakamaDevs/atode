import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_local/atode_local.dart';
import 'package:test/test.dart';

const token = 'a-token-that-has-thirty-two-char';

final class FakeOptionsBackend implements OptionsBackend {
  SyncSettings? stored;
  Map<String, Object?> reply = {'check': 'connected'};
  Object? sendError;
  final sent = <Map<String, Object?>>[];

  @override
  Future<SyncSettings?> settings() async => stored;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (sendError != null) throw sendError!;
    return reply;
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
}
