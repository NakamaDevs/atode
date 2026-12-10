import 'dart:async';

import 'package:atode_client/atode_client.dart' show DeviceCredential;
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

const _pasted = 'atode_pasted-token-0000000000000000000000000000000';
const _id = '0123456789abcdef0123456789abcdef';
final _refresh1 = 'atode_rt_$_id${'a' * 43}';
final _refresh2 = 'atode_rt_$_id${'b' * 43}';

void main() {
  late FakeStorageArea local;
  late FakeStorageArea session;
  late StorageAreaSyncSettings settings;
  late SettingsCredentialStore store;

  setUp(() {
    local = FakeStorageArea();
    session = FakeStorageArea();
    settings = StorageAreaSyncSettings(local);
    store = SettingsCredentialStore(settings, session);
  });

  Future<void> save(String token) => settings.write(
    SyncSettings.parse(serverUrl: 'https://atode.example/', token: token),
  );

  test('no settings is no credential', () async {
    expect(await store.read(), isNull);
    expect(store.canWrite, isTrue);
  });

  test('a pasted token in the settings is a credential that does not '
      'rotate', () async {
    await save(_pasted);
    final credential = (await store.read())!;
    expect(credential.token, _pasted);
    expect(credential.rotates, isFalse);
    expect(credential.accessToken, isNull);
  });

  test('GH54-AC38: a pair puts the refresh token in the settings and the '
      'access token in the session area', () async {
    await save(_pasted);
    await store.read();
    final until = DateTime.utc(2026, 12, 10, 13);
    await store.write(
      DeviceCredential(
        token: _refresh1,
        accessToken: 'atode_at_1',
        accessUntil: until,
      ),
    );
    final stored = (await settings.read())!;
    expect(stored.token, _refresh1);
    expect(stored.serverUrl, 'https://atode.example/');
    expect(
      '${await local.get(StorageAreaSyncSettings.key)}',
      isNot(contains('atode_at_')),
    );
    expect(
      '${await session.get(SettingsCredentialStore.accessKey)}',
      isNot(contains('atode_rt_')),
    );
    final back = (await store.read())!;
    expect(back.token, _refresh1);
    expect(back.accessToken, 'atode_at_1');
    expect(back.accessUntil, until);
  });

  test('a read outside the lock does not let an old pair replace new '
      'settings', () async {
    await save(_refresh1);
    final read = Completer<void>();
    final saved = Completer<void>();
    final refresh = store.locked(() async {
      await store.read();
      read.complete();
      await saved.future;
      await store.write(
        DeviceCredential(
          token: _refresh2,
          accessToken: 'atode_at_2',
          accessUntil: DateTime.utc(2026, 12, 10, 13),
        ),
      );
    });
    // The person saves another token, and a check of it reads the store
    // before it waits for the lock.
    await read.future;
    await save(_pasted);
    expect((await store.read())!.token, _pasted);
    saved.complete();
    await refresh;
    expect((await settings.read())!.token, _pasted);
    expect(await session.get(SettingsCredentialStore.accessKey), isNull);
  });

  test('an access token of an earlier refresh token is not used', () async {
    await save(_refresh1);
    await store.read();
    await store.write(
      DeviceCredential(
        token: _refresh2,
        accessToken: 'atode_at_2',
        accessUntil: DateTime.utc(2026, 12, 10, 13),
      ),
    );
    // The person pastes a new token: the access token is of the old one.
    await save(_pasted);
    expect((await store.read())!.accessToken, isNull);
    // A browser restart empties the session area.
    await save(_refresh2);
    await session.remove(SettingsCredentialStore.accessKey);
    final back = (await store.read())!;
    expect(back.token, _refresh2);
    expect(back.accessToken, isNull);
  });

  test('a write for settings that changed in between is dropped', () async {
    await save(_pasted);
    await store.read();
    const other = 'atode_another-pasted-token-00000000000000000000000';
    await settings.write(
      SyncSettings.parse(serverUrl: 'https://other.example/', token: other),
    );
    await store.write(
      DeviceCredential(
        token: _refresh1,
        accessToken: 'atode_at_1',
        accessUntil: DateTime.utc(2026, 12, 10, 13),
      ),
    );
    final stored = (await settings.read())!;
    expect(stored.token, other);
    expect(stored.serverUrl, 'https://other.example/');
    expect((await store.read())!.accessToken, isNull);
  });

  test('a kept token stays kept until the settings change', () async {
    await save(_pasted);
    await store.read();
    await store.write(const DeviceCredential(token: _pasted, keep: true));
    expect((await settings.read())!.token, _pasted);
    expect((await store.read())!.keep, isTrue);
    await save('atode_another-pasted-token-00000000000000000000000');
    expect((await store.read())!.keep, isFalse);
  });

  test('forget removes the access token', () async {
    await save(_pasted);
    await store.read();
    await store.write(
      DeviceCredential(
        token: _refresh1,
        accessToken: 'atode_at_1',
        accessUntil: DateTime.utc(2026, 12, 10, 13),
      ),
    );
    await store.forget();
    expect(await session.get(SettingsCredentialStore.accessKey), isNull);
  });

  test('locked runs one body at a time', () async {
    final order = <String>[];
    final first = store.locked(() async {
      order.add('first in');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      order.add('first out');
    });
    final second = store.locked(() async => order.add('second'));
    await Future.wait([first, second]);
    expect(order, ['first in', 'first out', 'second']);
  });

  group('SyncSettings', () {
    test('withToken keeps the server URL', () {
      final next = SyncSettings.parse(
        serverUrl: 'https://atode.example',
        token: _pasted,
      ).withToken(_refresh1);
      expect(next.serverUrl, 'https://atode.example/');
      expect(next.token, _refresh1);
    });

    test('parseServerUrl checks and cleans the URL alone', () {
      expect(
        SyncSettings.parseServerUrl(' https://atode.example '),
        'https://atode.example/',
      );
      expect(
        () => SyncSettings.parseServerUrl('ftp://atode.example'),
        throwsFormatException,
      );
    });
  });
}
