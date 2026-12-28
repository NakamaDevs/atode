import 'package:atode_client/atode_client.dart' show accountDeletionPage;
import 'package:atode_local/atode_local.dart';

import 'server_url.dart';

/// What the options page needs from the browser.
abstract interface class OptionsBackend {
  /// The stored settings, read directly from storage.
  Future<SyncSettings?> settings();

  /// Sends [message] to the worker and returns its reply.
  Future<Map<String, Object?>> send(Map<String, Object?> message);

  /// The address that the sign-in window comes back to:
  /// `https://<extension id>.chromiumapp.org/oauth` (GH53-AC31).
  String get redirectUri;

  /// A name for this browser in the device list, such as
  /// "Chrome on macOS".
  String get deviceLabel;

  /// The account and the device name of the stored sign-in, or null for
  /// no sign-in and for a pasted token.
  Future<({String name, String label})?> account();

  /// Opens the sign-in window on [url]. Returns the URL that it came
  /// back with, or null when the person closed the window.
  Future<String?> launchSignIn(String url);
}

/// The name of this browser for the device list, from the platform that
/// the browser reports: `navigator.userAgentData.platform`, or the older
/// `navigator.platform`. For example "Chrome on macOS".
String browserLabel(String platform, String oldPlatform) {
  final text = (platform.isNotEmpty ? platform : oldPlatform).toLowerCase();
  final system = text.contains('mac')
      ? 'macOS'
      : text.contains('win')
      ? 'Windows'
      : text.contains('cros') || text.contains('chrome os')
      ? 'ChromeOS'
      : text.contains('android')
      ? 'Android'
      : text.contains('linux')
      ? 'Linux'
      : '';
  return system.isEmpty ? 'Chrome' : 'Chrome on $system';
}

/// What the options page shows.
final class OptionsState {
  const OptionsState({
    this.serverUrl = '',
    this.token = '',
    this.signedIn = false,
    this.notice,
    this.busy = false,
    this.account,
    this.device,
  });

  /// The name of the account, after "Sign in" (GH53-AC32). Null for a
  /// pasted token: the extension does not know the name then.
  final String? account;

  /// The name of this browser in the device list.
  final String? device;

  /// "Signed in as NAME (DEVICE)", or null with no [account].
  String? get signedInText =>
      account == null ? null : 'Signed in as $account ($device)';

  final String serverUrl;

  /// What the person typed in the token field. Never a stored token
  /// (GH54-AC40).
  final String token;

  /// Whether the extension holds a sign-in for [serverUrl].
  final bool signedIn;
  final String? notice;

  /// True while a save or turn off waits for the worker.
  final bool busy;

  /// The page of the server that backs up and deletes the account
  /// (GH105-AC1). Null with no sign-in, or when the address is not valid.
  String? get accountDeletionUrl {
    if (!signedIn) return null;
    try {
      return '${accountDeletionPage(serverUrl)}';
    } on FormatException {
      return null;
    }
  }
}

/// The options page logic, without the DOM (M5-AC2).
final class OptionsController {
  OptionsController(this.backend);

  final OptionsBackend backend;

  /// The server URL the page suggests when nothing is stored (GH31-AC7).
  /// A self-hosted user can type another one.
  static const defaultServerUrl = 'https://atode.nakamadevs.com/';

  /// The privacy policy of the extension and of the default server
  /// (GH132-AC1).
  static const privacyPolicyUrl = '${defaultServerUrl}privacy';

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
      ({String name, String label})? account;
      try {
        account = await backend.account();
      } on Object {
        account = null;
      }
      _set(
        OptionsState(
          serverUrl: settings.serverUrl,
          signedIn: true,
          account: account?.name,
          device: account?.label,
        ),
      );
    }
  }

  /// Signs in through the server's page (GH53-AC31): the worker makes the
  /// request, this page opens the sign-in window, and the worker trades
  /// the result. The page never has a verifier or a token.
  Future<void> signIn(String serverUrl) async {
    final String url;
    try {
      url = parseNewServerUrl(serverUrl);
    } on FormatException catch (error) {
      _set(_with(serverUrl, '', error.message));
      return;
    }
    _set(
      OptionsState(
        serverUrl: serverUrl,
        signedIn: state.signedIn,
        account: state.account,
        device: state.device,
        busy: true,
      ),
    );
    final begun = await _send({
      'type': 'beginSignIn',
      'serverUrl': url,
      'redirectUri': backend.redirectUri,
      'label': backend.deviceLabel,
    });
    final page = begun['url'];
    if (page is! String) {
      _set(
        _with(
          serverUrl,
          '',
          (begun['error'] as String?) ?? 'The extension did not answer.',
        ),
      );
      return;
    }
    String? returned;
    try {
      returned = await backend.launchSignIn(page);
    } on Object {
      // Chrome rejects the call when the person closes the window.
      returned = null;
    }
    // With no result the worker still gets the message: it drops the
    // pending request.
    final reply = await _send({'type': 'finishSignIn', 'url': ?returned});
    if (reply['check'] != null) {
      _stored = url;
      _set(
        OptionsState(
          serverUrl: url,
          signedIn: true,
          account: reply['name'] as String?,
          device: reply['label'] as String?,
          notice: _notices[reply['check']],
        ),
      );
    } else {
      _set(
        _with(
          serverUrl,
          '',
          (reply['error'] as String?) ?? 'The extension did not answer.',
        ),
      );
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
          : SyncSettings.parse(
              serverUrl: parseNewServerUrl(serverUrl),
              token: token,
            ).serverUrl;
      if (keep && url != _stored) {
        throw const FormatException(
          'Paste a token from the Atode web app for the new server.',
        );
      }
    } on FormatException catch (error) {
      _set(_with(serverUrl, token, error.message));
      return;
    }
    // The name stays only while the stored sign-in stays.
    final account = keep ? state.account : null;
    final device = keep ? state.device : null;
    _set(
      OptionsState(
        serverUrl: serverUrl,
        token: token,
        signedIn: state.signedIn,
        account: state.account,
        device: state.device,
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
      // A pasted token replaces a sign-in, so the name goes.
      _set(
        OptionsState(
          serverUrl: url,
          signedIn: true,
          notice: notice,
          account: account,
          device: device,
        ),
      );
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
        account: state.account,
        device: state.device,
        busy: true,
      ),
    );
    final hadAccount = state.account != null;
    final reply = await _send({'type': 'clearSettings'});
    if (reply['ok'] == true) {
      _stored = null;
      _set(OptionsState(notice: hadAccount ? 'Signed out.' : 'Sync is off.'));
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
        // The name stays only while the stored sign-in stays.
        account: _stored != null ? state.account : null,
        device: _stored != null ? state.device : null,
        notice: notice,
      );

  void _set(OptionsState next) {
    state = next;
    onChange?.call();
  }
}
