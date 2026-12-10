import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

const token = 'a-token-that-has-thirty-two-char';

void main() {
  group('M5-AC1: SyncSettings.parse', () {
    test('adds the trailing slash and trims', () {
      final settings = SyncSettings.parse(
        serverUrl: ' http://localhost:8190 ',
        token: ' $token ',
      );
      expect(settings.serverUrl, 'http://localhost:8190/');
      expect(settings.token, token);
      expect(
        SyncSettings.parse(
          serverUrl: 'https://atode.example/api/',
          token: token,
        ).serverUrl,
        'https://atode.example/api/',
      );
    });

    for (final url in [
      '',
      'localhost:8190',
      'ftp://example.com/',
      'http:///path',
      'https://example.com/?q=1',
      'https://example.com/#top',
      'https://user:pass@example.com/',
    ]) {
      test('refuses the URL "$url"', () {
        expect(
          () => SyncSettings.parse(serverUrl: url, token: token),
          throwsFormatException,
        );
      });
    }

    test('refuses a token shorter than 32 characters', () {
      expect(
        () => SyncSettings.parse(
          serverUrl: 'http://localhost:8190',
          token: token.substring(1),
        ),
        throwsFormatException,
      );
    });
  });

  group('M5-AC1: SyncSettingsStore', () {
    late FakeStorageArea area;
    late SyncSettingsStore store;

    setUp(() {
      area = FakeStorageArea();
      store = StorageAreaSyncSettings(area);
    });

    test('keeps the settings under atode.settings.v1', () async {
      expect(await store.read(), isNull);
      await store.write(
        SyncSettings.parse(serverUrl: 'http://localhost:8190', token: token),
      );
      expect(area.values.keys, ['atode.settings.v1']);
      final read = await StorageAreaSyncSettings(area).read();
      expect(read!.serverUrl, 'http://localhost:8190/');
      expect(read.token, token);
    });

    test('clear removes the key', () async {
      await store.write(
        SyncSettings.parse(serverUrl: 'http://localhost:8190', token: token),
      );
      await store.clear();
      expect(area.values, isEmpty);
      expect(await store.read(), isNull);
    });

    for (final (name, value) in [
      ('not an object', 'text'),
      ('a missing token', {'serverUrl': 'http://localhost:8190/'}),
      ('an invalid URL', {'serverUrl': 'nope', 'token': token}),
    ]) {
      test('reads $name as no settings', () async {
        await area.set(StorageAreaSyncSettings.key, value);
        expect(await store.read(), isNull);
      });
    }
  });
}
