import 'package:atode_local/atode_local.dart';

import 'server_check.dart';
import 'server_url.dart';

/// The worker's side of the options page (M5-AC2).
///
/// The worker owns every write, so the options page sends the settings here
/// instead of storing them itself.
final class SettingsCommands {
  SettingsCommands(this.store, this.check, {this.onChanged, this.onClear});

  /// Called with the settings that [clear] removed, to sign the device out
  /// on the server (GH53-AC32). An error in it changes nothing.
  final Future<void> Function(SyncSettings settings)? onClear;

  final SyncSettingsStore store;
  final CheckServer check;

  /// Called after the settings change, with null when sync is turned off.
  final void Function(SyncSettings? settings)? onChanged;

  /// Stores the settings in [message] and checks the server.
  ///
  /// With no token, or an empty one, and the server URL of the stored
  /// settings, it keeps the stored sign-in and only checks the server
  /// (GH54-AC40). The options page never has the stored token.
  ///
  /// Replies `{check: name}`, or `{error: text}` for invalid input, which
  /// stores nothing.
  Future<Map<String, Object?>> save(Map<dynamic, dynamic> message) async {
    final serverUrl = message['serverUrl'];
    final token = message['token'] ?? '';
    if (serverUrl is! String || token is! String) {
      return {'error': 'saveSettings needs serverUrl and token.'};
    }
    final SyncSettings settings;
    try {
      if (token.trim().isEmpty) {
        final stored = await store.read();
        if (stored == null ||
            stored.serverUrl != SyncSettings.parseServerUrl(serverUrl)) {
          return {'error': 'Paste a token from the Atode web app.'};
        }
        return {'check': (await check(stored)).name};
      }
      settings = SyncSettings.parse(
        serverUrl: parseNewServerUrl(serverUrl),
        token: token,
      );
    } on FormatException catch (error) {
      return {'error': error.message};
    }
    await store.write(settings);
    onChanged?.call(settings);
    return {'check': (await check(settings)).name};
  }

  /// Removes the settings, which turns sync off.
  Future<Map<String, Object?>> clear() async {
    final old = await store.read();
    // The settings go first: the worker can stop while the server does
    // not answer, and the sign-in must not stay then.
    await store.clear();
    onChanged?.call(null);
    if (old != null) {
      try {
        await onClear?.call(old);
      } on Object {
        // The settings are gone in both cases.
      }
    }
    return {'ok': true};
  }
}
