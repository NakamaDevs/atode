import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

const token = 'a-token-that-has-thirty-two-char';

final class SilentBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {}
}

void main() {
  late FakeStorageArea area;
  late List<SyncSettings?> changes;
  late ServerCheck answer;
  late WorkerCommands commands;

  setUp(() {
    area = FakeStorageArea();
    changes = [];
    answer = ServerCheck.connected;
    final store = InMemoryLinkStore();
    commands = WorkerCommands(
      store,
      TabSaver(store, SilentBadge()),
      settings: SettingsCommands(
        StorageAreaSyncSettings(area),
        (settings) async => answer,
        onChanged: changes.add,
      ),
    );
  });

  group('M5-AC2: settings messages to the worker', () {
    test('saveSettings stores, checks the server, and reports it', () async {
      for (final check in ServerCheck.values) {
        answer = check;
        final reply = await commands.handle({
          'type': 'saveSettings',
          'serverUrl': 'http://localhost:8190',
          'token': token,
        });
        expect(reply, {'check': check.name});
      }
      final stored = await StorageAreaSyncSettings(area).read();
      expect(stored!.serverUrl, 'http://localhost:8190/');
      expect(changes, hasLength(3));
    });

    test('GH54-AC40: saveSettings with no token keeps the stored sign-in '
        'of the same server', () async {
      await commands.handle({
        'type': 'saveSettings',
        'serverUrl': 'http://localhost:8190',
        'token': token,
      });
      changes.clear();
      for (final message in [
        {'type': 'saveSettings', 'serverUrl': 'http://localhost:8190'},
        {
          'type': 'saveSettings',
          'serverUrl': 'http://localhost:8190/',
          'token': ' ',
        },
      ]) {
        expect(await commands.handle(message), {'check': 'connected'});
      }
      expect((await StorageAreaSyncSettings(area).read())!.token, token);
      expect(changes, isEmpty, reason: 'the settings did not change');
    });

    test('saveSettings with no token and another server, or no sign-in, '
        'stores nothing', () async {
      expect(
        (await commands.handle({
          'type': 'saveSettings',
          'serverUrl': 'http://localhost:8190',
        })).keys,
        ['error'],
      );
      await commands.handle({
        'type': 'saveSettings',
        'serverUrl': 'http://localhost:8190',
        'token': token,
      });
      final reply = await commands.handle({
        'type': 'saveSettings',
        'serverUrl': 'https://other.example',
        'token': '',
      });
      expect(reply.keys, ['error']);
      expect(
        (await StorageAreaSyncSettings(area).read())!.serverUrl,
        'http://localhost:8190/',
      );
    });

    test('saveSettings with invalid input stores nothing', () async {
      final reply = await commands.handle({
        'type': 'saveSettings',
        'serverUrl': 'localhost',
        'token': token,
      });
      expect(reply.keys, ['error']);
      expect(area.values, isEmpty);
      expect(changes, isEmpty);
    });

    test('clearSettings removes the settings', () async {
      await commands.handle({
        'type': 'saveSettings',
        'serverUrl': 'http://localhost:8190',
        'token': token,
      });
      expect(await commands.handle({'type': 'clearSettings'}), {'ok': true});
      expect(area.values, isEmpty);
      expect(changes.last, isNull);
    });

    test('a worker without settings support refuses the messages', () async {
      final store = InMemoryLinkStore();
      final plain = WorkerCommands(store, TabSaver(store, SilentBadge()));
      expect((await plain.handle({'type': 'clearSettings'})).keys, ['error']);
    });
  });

  group('M5-AC2: classifyServerError', () {
    test('a 401 means the token was refused', () {
      expect(
        classifyServerError(
          ServerpodClientUnknownHttpException('Unauthorized', 401),
        ),
        ServerCheck.unauthenticated,
      );
    });

    test('anything else means the server was not reached', () {
      expect(
        classifyServerError(
          ServerpodClientUnknownHttpException('Internal', 500),
        ),
        ServerCheck.unreachable,
      );
      expect(
        classifyServerError(StateError('offline')),
        ServerCheck.unreachable,
      );
    });
  });

  group('M5-AC6: the sync message', () {
    test('runs a sync and replies when it ends', () async {
      final store = InMemoryLinkStore();
      var syncs = 0;
      final worker = WorkerCommands(
        store,
        TabSaver(store, SilentBadge()),
        sync: () async => syncs++,
      );
      expect(await worker.handle({'type': 'sync'}), {'ok': true});
      expect(syncs, 1);
    });
  });
}
