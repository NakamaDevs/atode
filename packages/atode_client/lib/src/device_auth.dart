import 'dart:convert';

import 'package:serverpod_client/serverpod_client.dart';

import 'protocol/protocol.dart';
import 'transport_client.dart';

/// What a device keeps to stay signed in (GH-54).
///
/// [token] is the refresh token of the device session. Before the first
/// trade it is the `atode_` token that the person pasted, and for a store
/// that cannot write it stays that token.
final class DeviceCredential {
  const DeviceCredential({
    required this.token,
    this.accessToken,
    this.accessUntil,
    this.keep = false,
  });

  /// The prefix of a refresh token.
  static const refreshPrefix = 'atode_rt_';

  static final _refreshFormat = RegExp(
    r'^atode_rt_([0-9a-f]{32})[A-Za-z0-9_-]{43}$',
  );

  /// The refresh token, or a pasted `atode_` token. Never print it.
  final String token;

  /// The access token of the API calls, or null. Never print it.
  final String? accessToken;

  /// When this client stops using [accessToken], by its own clock.
  final DateTime? accessUntil;

  /// True after the server said that it does not trade [token]: it is the
  /// server's own token. The client sends it as it is and asks no more.
  final bool keep;

  /// Whether [token] is a refresh token, which changes at each refresh.
  ///
  /// A pasted token has [pastedLength] characters and can start with the
  /// prefix by chance, so the length decides too.
  bool get rotates =>
      token.startsWith(refreshPrefix) && token.length != pastedLength;

  /// The length of an `atode_` token: the prefix and 43 characters.
  static const pastedLength = 49;

  /// The id of the device session in a refresh token, or null. It is not
  /// a secret, and it stays the same after a rotation.
  String? get sessionId => _refreshFormat.firstMatch(token)?.group(1);

  /// The text for a secret store. A credential with no access token is the
  /// bare token, as the versions before GH-54 stored it.
  String encode() => accessToken == null && !keep
      ? token
      : jsonEncode({
          'token': token,
          if (accessToken != null) 'access': accessToken,
          if (accessUntil != null)
            'until': accessUntil!.toUtc().toIso8601String(),
          if (keep) 'keep': true,
        });

  /// Reads the text of a secret store: a bare token, or what [encode]
  /// wrote. Returns null for text that is neither.
  static DeviceCredential? decode(String? text) {
    final clean = text?.trim() ?? '';
    if (clean.isEmpty) return null;
    if (!clean.startsWith('{')) return DeviceCredential(token: clean);
    try {
      final json = jsonDecode(clean);
      if (json is! Map) return null;
      final token = json['token'];
      final access = json['access'];
      final until = json['until'];
      if (token is! String || token.isEmpty) return null;
      return DeviceCredential(
        token: token,
        accessToken: access is String ? access : null,
        accessUntil: until is String ? DateTime.tryParse(until)?.toUtc() : null,
        keep: json['keep'] == true,
      );
    } on FormatException {
      return null;
    }
  }

  /// Never the tokens.
  @override
  String toString() =>
      'DeviceCredential(${rotates ? 'device session' : 'token'})';
}

/// Where a client keeps its [DeviceCredential].
abstract interface class CredentialStore {
  /// The stored credential, or null when there is none.
  Future<DeviceCredential?> read();

  /// False for a store that only reads, such as an environment variable.
  /// Then [DeviceAuth] makes no trade and sends the stored token as it is
  /// (GH54-AC31).
  bool get canWrite;

  /// Stores [credential] in place of the earlier one.
  Future<void> write(DeviceCredential credential);

  /// Runs [body] while no other process or isolate of this device reads
  /// and refreshes the credential (GH54-AC34). A store that only one
  /// process uses runs [body] at once.
  Future<T> locked<T>(Future<T> Function() body);
}

/// A [CredentialStore] in memory, for tests and for a process that keeps
/// nothing.
base class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this._credential]);

  DeviceCredential? _credential;

  @override
  bool get canWrite => true;

  @override
  Future<DeviceCredential?> read() async => _credential;

  @override
  Future<void> write(DeviceCredential credential) async =>
      _credential = credential;

  @override
  Future<T> locked<T>(Future<T> Function() body) => body();
}

/// A store with one token that never changes, such as `ATODE_TOKEN`.
final class FixedCredentialStore implements CredentialStore {
  FixedCredentialStore(String token)
    : _credential = DeviceCredential(token: token);

  final DeviceCredential _credential;

  @override
  bool get canWrite => false;

  @override
  Future<DeviceCredential?> read() async => _credential;

  @override
  Future<void> write(DeviceCredential credential) async =>
      throw UnsupportedError('This store only reads.');

  @override
  Future<T> locked<T>(Future<T> Function() body) => body();
}

/// The two calls of the server's `device` endpoint, and how to release
/// their connection.
typedef DeviceCalls = ({
  Future<DeviceTokens> Function(String token) start,
  Future<DeviceTokens> Function(String token) refresh,
  void Function() close,
});

/// Opens [DeviceCalls] on the server at [serverUrl]. The connection sends
/// no `Authorization` header: the token is in the body of the call.
///
/// With [transport], each call goes through the HTTP client that it makes
/// (GH21-AC13).
DeviceCalls openDeviceCalls(
  String serverUrl, {
  Duration connectionTimeout = const Duration(seconds: 30),
  OpenTransport? transport,
}) {
  final client = openAtodeClient(
    serverUrl,
    transport: transport,
    connectionTimeout: connectionTimeout,
  );
  return (
    start: client.device.start,
    refresh: client.device.refresh,
    close: client.close,
  );
}

/// Keeps a device signed in (GH-54). Set it on the client:
/// `client.authKeyProvider = DeviceAuth(...)`.
///
/// It sends the access token of the device session. It trades a pasted
/// `atode_` token one time (GH54-AC24), refreshes the pair shortly before
/// the access token ends (GH54-AC26), and refreshes after a 401, when the
/// Serverpod client asks for it (GH54-AC27). Each refresh stores the new
/// refresh token before any call uses the new access token.
final class DeviceAuth implements RefresherClientAuthKeyProvider {
  DeviceAuth({
    required this.store,
    required this.open,
    DateTime Function()? clock,
    this.margin = const Duration(seconds: 60),
  }) : _clock = clock ?? DateTime.now;

  final CredentialStore store;

  /// Opens the `device` calls for one trade or refresh.
  final DeviceCalls Function() open;

  /// How long before its end this client stops using an access token.
  final Duration margin;

  final DateTime Function() _clock;

  /// What the last call sent, to see after a 401 if the store has a newer
  /// one.
  String? _sent;

  /// The token that the server refused in a trade or a refresh. It is not
  /// sent again (GH54-AC29).
  String? _refused;

  Future<String?>? _running;

  /// The access token that got the 401, while [refreshAuthKey] runs.
  String? _failed;

  /// When this object last stored a new pair.
  DateTime? _rotatedAt;

  /// For this long after a rotation, a 401 is for the token before it: a
  /// call that went out with the old token gets its answer late. Such a
  /// 401 gets the new token and no second rotation.
  static const settle = Duration(seconds: 5);

  bool get _settling {
    final at = _rotatedAt;
    return at != null && _clock().difference(at).abs() < settle;
  }

  @override
  Future<String?> get authHeaderValue async {
    final token = await _bearer(force: false);
    return token == null ? null : wrapAsBearerAuthHeaderValue(token);
  }

  /// The Serverpod client calls this after a 401, and sends the call again
  /// after [RefreshAuthKeyResult.success].
  @override
  Future<RefreshAuthKeyResult> refreshAuthKey({bool force = false}) async {
    final before = _failed = _sent;
    try {
      final token = await _bearer(force: true);
      return token != null && (token != before || _settling)
          ? RefreshAuthKeyResult.success
          : RefreshAuthKeyResult.failedUnauthorized;
    } on ServerpodClientException catch (error) {
      return error is ServerpodClientHttpException && error.statusCode == 401
          ? RefreshAuthKeyResult.failedUnauthorized
          : RefreshAuthKeyResult.failedOther;
    } on Object {
      return RefreshAuthKeyResult.failedOther;
    } finally {
      _failed = null;
    }
  }

  /// One refresh at a time in this process (GH54-AC28). A call after a 401
  /// ([force]) first waits for the run in flight, then looks again: that
  /// run can have started before the 401.
  Future<String?> _bearer({required bool force}) async {
    final running = _running;
    if (running != null) {
      if (!force) return running;
      try {
        await running;
      } on Object {
        // This call makes its own try.
      }
      return _bearer(force: true);
    }
    final next = _next(force: force);
    _running = next;
    try {
      return await next;
    } finally {
      if (identical(_running, next)) _running = null;
    }
  }

  Future<String?> _next({required bool force}) async {
    final refusedBefore = force && !_settling ? (_failed ??= _sent) : null;
    final stored = await store.read();
    if (stored != null && stored.keep && !stored.rotates) {
      return _sent = stored.token;
    }
    final quick = _usable(stored, refusedBefore);
    if (quick != null) return _sent = quick;
    return store.locked(() async {
      // Another process can have stored a new pair while this one waited.
      final current = await store.read();
      if (current == null) return _sent = null;
      final usable = _usable(current, refusedBefore);
      if (usable != null) return _sent = usable;
      if (!current.rotates && (current.keep || !store.canWrite)) {
        return _sent = current.token;
      }
      if (current.token == _refused) throw ServerpodClientUnauthorized();
      final calls = open();
      final DeviceTokens pair;
      try {
        pair = await (current.rotates ? calls.refresh : calls.start)(
          current.token,
        );
      } on TokenNotTraded {
        // The server's own token. Keep it, and do not ask again.
        await store.write(DeviceCredential(token: current.token, keep: true));
        return _sent = current.token;
      } on ServerpodClientException catch (error) {
        if (error is ServerpodClientHttpException && error.statusCode == 401) {
          _refused = current.token;
        }
        rethrow;
      } finally {
        calls.close();
      }
      await store.write(
        DeviceCredential(
          token: pair.refreshToken,
          accessToken: pair.accessToken,
          accessUntil: _clock().toUtc().add(
            Duration(seconds: pair.accessSeconds),
          ),
        ),
      );
      _rotatedAt = _clock();
      return _sent = pair.accessToken;
    });
  }

  /// The access token of [credential] when this client can still use it,
  /// and it is not [refused], the one that just got a 401.
  String? _usable(DeviceCredential? credential, String? refused) {
    if (credential == null) return null;
    final access = credential.accessToken;
    final until = credential.accessUntil;
    if (access == null || until == null || access == refused) return null;
    if (!_clock().toUtc().add(margin).isBefore(until)) return null;
    return access;
  }
}
