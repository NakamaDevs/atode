import 'dart:async';

import 'package:atode_client/atode_client.dart';

import 'serial_lock.dart';
import 'storage_area.dart';
import 'sync_settings.dart';

/// The [CredentialStore] of a client that keeps [SyncSettings] (GH54-AC38).
///
/// The refresh token is the token of the settings, which the client keeps
/// in a lasting store (`chrome.storage.local`). The access token goes to
/// [access], a store that lasts as long as the program
/// (`chrome.storage.session`): the browser stops a service worker after
/// 30 seconds, so the memory of the worker is too short.
final class SettingsCredentialStore implements CredentialStore {
  SettingsCredentialStore(this.settings, this.access);

  static const accessKey = 'atode.access.v1';

  final SyncSettingsStore settings;
  final StorageArea access;
  final _serial = SerialLock();

  /// The token of the settings at the last [read] inside [locked]. A
  /// [write] is for these settings only. A read outside the lock, for
  /// example of a check that waits for the lock, does not change it.
  String? _seen;

  static final _held = Object();

  /// How many [locked] bodies run or wait.
  var _holders = 0;

  /// Whether this read or write is of the holder of the lock, or no body
  /// holds the lock.
  bool get _mine => Zone.current[_held] == true || _holders == 0;

  @override
  bool get canWrite => true;

  @override
  Future<DeviceCredential?> read() async {
    final current = await settings.read();
    if (_mine) _seen = current?.token;
    if (current == null) return null;
    final entry = await access.get(accessKey);
    if (entry is! Map || entry['for'] != _name(current.token)) {
      return DeviceCredential(token: current.token);
    }
    final accessToken = entry['access'];
    final until = entry['until'];
    return DeviceCredential(
      token: current.token,
      accessToken: accessToken is String ? accessToken : null,
      accessUntil: until is String ? DateTime.tryParse(until)?.toUtc() : null,
      keep: entry['keep'] == true,
    );
  }

  /// Stores [credential] when the settings still hold the token that the
  /// holder of the lock read. When the person saved other settings in
  /// between, the pair belongs to the old ones and is dropped.
  @override
  Future<void> write(DeviceCredential credential) async {
    final current = await settings.read();
    if (current == null || current.token != _seen) return;
    if (credential.token != current.token) {
      await settings.write(current.withToken(credential.token));
      _seen = credential.token;
    }
    await access.set(accessKey, {
      'for': _name(credential.token),
      if (credential.accessToken != null) 'access': credential.accessToken,
      if (credential.accessUntil != null)
        'until': credential.accessUntil!.toUtc().toIso8601String(),
      if (credential.keep) 'keep': true,
    });
  }

  /// Removes the access token, for a client that turns sync off.
  Future<void> forget() => access.remove(accessKey);

  /// One program uses this store, so a lock in memory is enough.
  @override
  Future<T> locked<T>(Future<T> Function() body) {
    _holders++;
    return _serial
        .run(() => runZoned(body, zoneValues: {_held: true}))
        .whenComplete(() => _holders--);
  }

  /// A name for [token] that is not the token: the session id of a
  /// refresh token, or a small checksum (FNV-1a) of any other token. It
  /// only tells whether the entry belongs to the token of the settings.
  static String _name(String token) {
    final id = DeviceCredential(token: token).sessionId;
    if (id != null) return id;
    var hash = 0x811c9dc5;
    for (final unit in token.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return 'sum:${hash.toRadixString(16)}';
  }
}
