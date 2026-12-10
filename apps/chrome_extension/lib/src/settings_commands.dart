import 'package:atode_local/atode_local.dart';

import 'server_check.dart';

/// The worker's side of the options page (M5-AC2).
///
/// The worker owns every write, so the options page sends the settings here
/// instead of storing them itself.
final class SettingsCommands {
  SettingsCommands(this.store, this.check, {this.onChanged});

  final SyncSettingsStore store;
  final CheckServer check;

  /// Called after the settings change, with null when sync is turned off.
  final void Function(SyncSettings? settings)? onChanged;

  /// Stores the settings in [message] and checks the server.
  ///
  /// Replies `{check: name}`, or `{error: text}` for invalid input, which
  /// stores nothing.
  Future<Map<String, Object?>> save(Map<dynamic, dynamic> message) async {
    final serverUrl = message['serverUrl'];
    final token = message['token'];
    if (serverUrl is! String || token is! String) {
      return {'error': 'saveSettings needs serverUrl and token.'};
    }
    final SyncSettings settings;
    try {
      settings = SyncSettings.parse(serverUrl: serverUrl, token: token);
    } on FormatException catch (error) {
      return {'error': error.message};
    }
    await store.write(settings);
    onChanged?.call(settings);
    return {'check': (await check(settings)).name};
  }

  /// Removes the settings, which turns sync off.
  Future<Map<String, Object?>> clear() async {
    await store.clear();
    onChanged?.call(null);
    return {'ok': true};
  }
}
