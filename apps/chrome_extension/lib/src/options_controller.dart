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
    this.signedIn = false,
    this.notice,
    this.busy = false,
  });

  final String serverUrl;

  /// What the person typed in the token field. Never a stored token
  /// (GH54-AC40).
  final String token;

  /// Whether the extension holds a sign-in for [serverUrl].
  final bool signedIn;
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

  /// Fills the server URL from the stored settings. The stored token is a
  /// credential of the device, so the page does not show it (GH54-AC40).
  Future<void> start() async {
    final settings = await backend.settings();
    if (settings != null) {
      _stored = settings.serverUrl;
      _set(OptionsState(serverUrl: settings.serverUrl, signedIn: true));
    }
  }

  /// The server URL of the stored settings, or null when there are none.
  String? _stored;

  /// Checks the input, then asks the worker to store it and check the server.
  ///
  /// An empty token keeps the stored sign-in when the server URL is the
  /// stored one (GH54-AC40).
  Future<void> save(String serverUrl, String token) async {
    final String url;
    final keep = token.trim().isEmpty && _stored != null;
    try {
      url = keep
          ? SyncSettings.parseServerUrl(serverUrl)
          : SyncSettings.parse(serverUrl: serverUrl, token: token).serverUrl;
      if (keep && url != _stored) {
        throw const FormatException(
          'Paste a token from the Atode web app for the new server.',
        );
      }
    } on FormatException catch (error) {
      _set(_with(serverUrl, token, error.message));
      return;
    }
    _set(
      OptionsState(
        serverUrl: serverUrl,
        token: token,
        signedIn: state.signedIn,
        busy: true,
      ),
    );
    final reply = await _send({
      'type': 'saveSettings',
      'serverUrl': url,
      if (!keep) 'token': token.trim(),
    });
    final notice =
        _notices[reply['check']] ??
        (reply['error'] as String?) ??
        'The extension did not answer.';
    if (reply['check'] != null) {
      // The worker stored the settings. The token field is empty again.
      _stored = url;
      _set(OptionsState(serverUrl: url, signedIn: true, notice: notice));
    } else {
      _set(_with(serverUrl, token, notice));
    }
  }

  /// Asks the worker to remove the settings.
  Future<void> turnOff() async {
    _set(
      OptionsState(
        serverUrl: state.serverUrl,
        token: state.token,
        signedIn: state.signedIn,
        busy: true,
      ),
    );
    final reply = await _send({'type': 'clearSettings'});
    if (reply['ok'] == true) {
      _stored = null;
      _set(const OptionsState(notice: 'Sync is off.'));
    } else {
      _set(
        _with(
          state.serverUrl,
          state.token,
          (reply['error'] as String?) ?? 'The extension did not answer.',
        ),
      );
    }
  }

  Future<Map<String, Object?>> _send(Map<String, Object?> message) async {
    try {
      return await backend.send(message);
    } on Object {
      return const {};
    }
  }

  OptionsState _with(String serverUrl, String token, String notice) =>
      OptionsState(
        serverUrl: serverUrl,
        token: token,
        signedIn: _stored != null,
        notice: notice,
      );

  void _set(OptionsState next) {
    state = next;
    onChange?.call();
  }
}
