import 'package:atode_local/atode_local.dart';

/// What the options page needs from the browser.
abstract interface class OptionsBackend {
  /// The stored settings, read directly from storage.
  Future<SyncSettings?> settings();

  /// Sends [message] to the worker and returns its reply.
  Future<Map<String, Object?>> send(Map<String, Object?> message);
}

/// What the options page shows.
final class OptionsState {
  const OptionsState({
    this.serverUrl = '',
    this.token = '',
    this.notice,
    this.busy = false,
  });

  final String serverUrl;
  final String token;
  final String? notice;

  /// True while a save or turn off waits for the worker.
  final bool busy;
}

/// The options page logic, without the DOM (M5-AC2).
final class OptionsController {
  OptionsController(this.backend);

  final OptionsBackend backend;

  /// The server URL the page suggests when nothing is stored (GH31-AC7).
  /// A self-hosted user can type another one.
  static const defaultServerUrl = 'https://atode.nakamadevs.com/';

  OptionsState state = const OptionsState(serverUrl: defaultServerUrl);

  /// Called after [state] changes.
  void Function()? onChange;

  static const _notices = {
    'connected': 'Connected.',
    'unauthenticated': 'The server refused the token.',
    'unreachable': 'Could not reach the server.',
  };

  /// Fills the fields from the stored settings.
  Future<void> start() async {
    final settings = await backend.settings();
    if (settings != null) {
      _set(OptionsState(serverUrl: settings.serverUrl, token: settings.token));
    }
  }

  /// Checks the input, then asks the worker to store it and check the server.
  Future<void> save(String serverUrl, String token) async {
    final SyncSettings settings;
    try {
      settings = SyncSettings.parse(serverUrl: serverUrl, token: token);
    } on FormatException catch (error) {
      _set(_with(serverUrl, token, error.message));
      return;
    }
    _set(OptionsState(serverUrl: serverUrl, token: token, busy: true));
    final reply = await _send({
      'type': 'saveSettings',
      'serverUrl': settings.serverUrl,
      'token': settings.token,
    });
    final notice =
        _notices[reply['check']] ??
        (reply['error'] as String?) ??
        'The extension did not answer.';
    _set(_with(settings.serverUrl, settings.token, notice));
  }

  /// Asks the worker to remove the settings.
  Future<void> turnOff() async {
    _set(
      OptionsState(serverUrl: state.serverUrl, token: state.token, busy: true),
    );
    final reply = await _send({'type': 'clearSettings'});
    _set(
      reply['ok'] == true
          ? const OptionsState(notice: 'Sync is off.')
          : _with(
              state.serverUrl,
              state.token,
              (reply['error'] as String?) ?? 'The extension did not answer.',
            ),
    );
  }

  Future<Map<String, Object?>> _send(Map<String, Object?> message) async {
    try {
      return await backend.send(message);
    } on Object {
      return const {};
    }
  }

  OptionsState _with(String serverUrl, String token, String notice) =>
      OptionsState(serverUrl: serverUrl, token: token, notice: notice);

  void _set(OptionsState next) {
    state = next;
    onChange?.call();
  }
}
