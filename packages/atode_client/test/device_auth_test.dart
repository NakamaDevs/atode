import 'dart:async';

import 'package:atode_client/atode_client.dart';
import 'package:test/test.dart';

/// A fake `device` endpoint. It gives numbered pairs and records the calls.
final class _Server {
  final calls = <String>[];
  var _next = 1;
  Object? failure;
  Completer<void>? gate;

  DeviceCalls open() => (start: _start, refresh: _refresh, close: () {});

  Future<DeviceTokens> _start(String token) => _answer('start $token');

  Future<DeviceTokens> _refresh(String token) => _answer('refresh $token');

  Future<DeviceTokens> _answer(String call) async {
    calls.add(call);
    await gate?.future;
    final error = failure;
    if (error != null) throw error;
    final n = _next++;
    return DeviceTokens(
      accessToken: 'atode_at_$n',
      refreshToken: 'atode_rt_$n',
      accessSeconds: 3600,
    );
  }
}

const _pasted = 'atode_pasted-token-0000000000000000000000000000000';

void main() {
  late _Server server;
  late MemoryCredentialStore store;
  var now = DateTime.utc(2026, 12, 10, 12);

  DeviceAuth auth({CredentialStore? from}) =>
      DeviceAuth(store: from ?? store, open: server.open, clock: () => now);

  setUp(() {
    server = _Server();
    store = MemoryCredentialStore();
    now = DateTime.utc(2026, 12, 10, 12);
  });

  test('no credential sends no header', () async {
    expect(await auth().authHeaderValue, isNull);
    expect(server.calls, isEmpty);
  });

  test('GH54-AC24: a stored atode_ token is traded one time', () async {
    await store.write(const DeviceCredential(token: _pasted));
    final device = auth();
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['start $_pasted']);
    final stored = (await store.read())!;
    expect(stored.token, 'atode_rt_1');
    expect(stored.accessToken, 'atode_at_1');
    expect(stored.accessUntil, now.add(const Duration(hours: 1)));
  });

  test('GH54-AC25: a good stored access token makes no call', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(minutes: 5)),
      ),
    );
    expect(await auth().authHeaderValue, 'Bearer atode_at_0');
    expect(server.calls, isEmpty);
  });

  test('GH54-AC26: an access token near its end is refreshed first', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(seconds: 59)),
      ),
    );
    expect(await auth().authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
    expect((await store.read())!.token, 'atode_rt_1');
  });

  test('a refresh token with no access token is refreshed', () async {
    await store.write(const DeviceCredential(token: 'atode_rt_0'));
    expect(await auth().authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
  });

  test('GH54-AC27: a 401 on a call refreshes one time', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(minutes: 30)),
      ),
    );
    final device = auth();
    expect(await device.authHeaderValue, 'Bearer atode_at_0');
    expect(await device.refreshAuthKey(), RefreshAuthKeyResult.success);
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
  });

  test('a 401 takes the pair that another process stored', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(minutes: 30)),
      ),
    );
    final device = auth();
    expect(await device.authHeaderValue, 'Bearer atode_at_0');
    await store.write(
      DeviceCredential(
        token: 'atode_rt_9',
        accessToken: 'atode_at_9',
        accessUntil: now.add(const Duration(minutes: 60)),
      ),
    );
    expect(await device.refreshAuthKey(), RefreshAuthKeyResult.success);
    expect(await device.authHeaderValue, 'Bearer atode_at_9');
    expect(server.calls, isEmpty);
  });

  test('GH54-AC28: two calls at the same time make one refresh', () async {
    await store.write(const DeviceCredential(token: 'atode_rt_0'));
    server.gate = Completer<void>();
    final device = auth();
    final first = device.authHeaderValue;
    final second = device.authHeaderValue;
    await Future<void>.delayed(Duration.zero);
    server.gate!.complete();
    expect(await first, 'Bearer atode_at_1');
    expect(await second, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
  });

  test('a 401 while another call reads the header still refreshes', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(minutes: 30)),
      ),
    );
    final device = auth();
    expect(await device.authHeaderValue, 'Bearer atode_at_0');
    // A second call starts to read the header, and the first call's 401
    // arrives before that read ends.
    final reading = device.authHeaderValue;
    final refreshed = device.refreshAuthKey();
    expect(await reading, 'Bearer atode_at_0');
    expect(await refreshed, RefreshAuthKeyResult.success);
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
  });

  test('a late 401 for the token before a rotation makes no second '
      'rotation', () async {
    await store.write(
      DeviceCredential(
        token: 'atode_rt_0',
        accessToken: 'atode_at_0',
        accessUntil: now.add(const Duration(minutes: 30)),
      ),
    );
    final device = auth();
    // Two calls go out with the same access token.
    expect(await device.authHeaderValue, 'Bearer atode_at_0');
    expect(await device.authHeaderValue, 'Bearer atode_at_0');
    // The first 401 rotates, and its call goes out again.
    expect(await device.refreshAuthKey(), RefreshAuthKeyResult.success);
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    // The 401 of the second call arrives after that.
    now = now.add(const Duration(seconds: 2));
    expect(await device.refreshAuthKey(), RefreshAuthKeyResult.success);
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0']);
    // Later, a 401 for the new token is a real one.
    now = now.add(const Duration(seconds: 10));
    expect(await device.refreshAuthKey(), RefreshAuthKeyResult.success);
    expect(server.calls, ['refresh atode_rt_0', 'refresh atode_rt_1']);
  });

  test('a pasted token that starts with the prefix of a refresh token is '
      'traded, not refreshed', () async {
    final pasted = 'atode_rt_${'x' * 40}';
    expect(DeviceCredential(token: pasted).rotates, isFalse);
    await store.write(DeviceCredential(token: pasted));
    expect(await auth().authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['start $pasted']);
  });

  test('GH54-AC29: a refused refresh fails with 401 and is not tried '
      'again', () async {
    await store.write(const DeviceCredential(token: 'atode_rt_0'));
    server.failure = ServerpodClientUnauthorized();
    final device = auth();
    final is401 = throwsA(
      isA<ServerpodClientHttpException>().having(
        (e) => e.statusCode,
        'code',
        401,
      ),
    );
    await expectLater(device.authHeaderValue, is401);
    await expectLater(device.authHeaderValue, is401);
    expect(
      await device.refreshAuthKey(),
      RefreshAuthKeyResult.failedUnauthorized,
    );
    expect(server.calls, ['refresh atode_rt_0']);
    expect((await store.read())!.token, 'atode_rt_0');
  });

  test('a refused token is tried again after the store changes', () async {
    await store.write(const DeviceCredential(token: 'atode_rt_0'));
    server.failure = ServerpodClientUnauthorized();
    final device = auth();
    await expectLater(device.authHeaderValue, throwsA(anything));
    server.failure = null;
    await store.write(const DeviceCredential(token: _pasted));
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
  });

  test('GH54-AC30: a network error keeps the refresh token', () async {
    await store.write(const DeviceCredential(token: 'atode_rt_0'));
    server.failure = const ServerpodClientNetworkException('no network');
    final device = auth();
    await expectLater(
      device.authHeaderValue,
      throwsA(isA<ServerpodClientException>()),
    );
    expect((await store.read())!.token, 'atode_rt_0');
    server.failure = null;
    expect(await device.authHeaderValue, 'Bearer atode_at_1');
    expect(server.calls, ['refresh atode_rt_0', 'refresh atode_rt_0']);
  });

  test('GH54-AC31: a store that cannot write sends the atode_ token', () async {
    final fixed = FixedCredentialStore(_pasted);
    final device = auth(from: fixed);
    expect(await device.authHeaderValue, 'Bearer $_pasted');
    expect(
      await device.refreshAuthKey(),
      RefreshAuthKeyResult.failedUnauthorized,
    );
    expect(server.calls, isEmpty);
  });

  test('a token that the server does not trade is kept and not asked '
      'again', () async {
    await store.write(const DeviceCredential(token: _pasted));
    server.failure = TokenNotTraded(message: 'kept');
    final device = auth();
    expect(await device.authHeaderValue, 'Bearer $_pasted');
    expect(await device.authHeaderValue, 'Bearer $_pasted');
    expect(await auth().authHeaderValue, 'Bearer $_pasted');
    expect(server.calls, ['start $_pasted']);
    final stored = (await store.read())!;
    expect(stored.keep, isTrue);
    expect(DeviceCredential.decode(stored.encode())!.keep, isTrue);
    expect(
      await device.refreshAuthKey(),
      RefreshAuthKeyResult.failedUnauthorized,
    );
  });

  test('the refresh runs inside the lock of the store', () async {
    final locked = _LockedStore();
    await locked.write(const DeviceCredential(token: 'atode_rt_0'));
    server = _Server();
    final device = DeviceAuth(
      store: locked,
      open: server.open,
      clock: () => now,
    );
    await device.authHeaderValue;
    expect(locked.log, ['lock', 'read', 'write atode_rt_1', 'unlock']);
  });

  test('a credential does not print its tokens', () {
    const credential = DeviceCredential(
      token: 'atode_rt_secret',
      accessToken: 'atode_at_secret',
    );
    expect('$credential', isNot(contains('secret')));
  });

  group('the stored text of a credential', () {
    test('a bare token is a pasted or an earlier token', () {
      final credential = DeviceCredential.decode(_pasted)!;
      expect(credential.token, _pasted);
      expect(credential.accessToken, isNull);
      expect(credential.rotates, isFalse);
    });

    test('a pair survives encode and decode', () {
      final credential = DeviceCredential(
        token: 'atode_rt_1',
        accessToken: 'atode_at_1',
        accessUntil: DateTime.utc(2026, 12, 10, 13),
      );
      final back = DeviceCredential.decode(credential.encode())!;
      expect(back.token, 'atode_rt_1');
      expect(back.accessToken, 'atode_at_1');
      expect(back.accessUntil, DateTime.utc(2026, 12, 10, 13));
      expect(back.rotates, isTrue);
    });

    test('empty or broken text is no credential', () {
      expect(DeviceCredential.decode(''), isNull);
      expect(DeviceCredential.decode('  '), isNull);
      expect(DeviceCredential.decode('{"token":7}'), isNull);
      expect(DeviceCredential.decode('{broken'), isNull);
    });

    test('the session id stays the same after a rotation', () {
      const id = '0123456789abcdef0123456789abcdef';
      final a = DeviceCredential(token: 'atode_rt_$id${'a' * 43}');
      final b = DeviceCredential(token: 'atode_rt_$id${'b' * 43}');
      expect(a.sessionId, id);
      expect(b.sessionId, id);
      expect(const DeviceCredential(token: _pasted).sessionId, isNull);
    });
  });
}

final class _LockedStore extends MemoryCredentialStore {
  final log = <String>[];

  @override
  Future<DeviceCredential?> read() {
    if (log.isNotEmpty) log.add('read');
    return super.read();
  }

  @override
  Future<void> write(DeviceCredential credential) {
    if (log.isNotEmpty) log.add('write ${credential.token}');
    return super.write(credential);
  }

  @override
  Future<T> locked<T>(Future<T> Function() body) async {
    log.add('lock');
    try {
      return await body();
    } finally {
      log.add('unlock');
    }
  }
}
