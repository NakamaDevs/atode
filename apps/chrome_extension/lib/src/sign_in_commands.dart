import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_local/atode_local.dart';

import 'server_check.dart';
import 'server_url.dart';

/// The worker's side of "Sign in" on the options page (GH53-AC31, AC32).
///
/// The options page opens the sign-in window, because a page lives as
/// long as the person needs. The worker makes the request, keeps its
/// verifier, trades the code, and owns every write. So the page never
/// has a verifier or a token.
final class SignInCommands {
  SignInCommands({
    required this.settings,
    required this.credentials,
    required this.session,
    required this.local,
    required this.post,
    required this.check,
    this.onChanged,
    Random? random,
  }) : _random = random ?? Random.secure();

  /// The pending request, in `chrome.storage.session`: Chrome can stop
  /// the worker while the sign-in window is open.
  /// How long sign-out waits for the server.
  static const revokeTimeout = Duration(seconds: 10);

  static const pendingEntry = 'atode.signin.pending.v1';

  /// A random name of this installation, in `chrome.storage.local`. With
  /// it a second sign-in reuses the entry in the device list
  /// (GH53-AC27). It is not a secret.
  static const installationKey = 'atode.installation.v1';

  /// The name of the account and of this device, for "Signed in as".
  static const accountKey = 'atode.account.v1';

  static final _extensionRedirect = RegExp(
    r'^https://[a-p]{32}\.chromiumapp\.org/oauth$',
  );

  final SyncSettingsStore settings;
  final CredentialStore credentials;
  final StorageArea session;
  final StorageArea local;
  final PostForm post;
  final CheckServer check;

  /// Called after a sign-in stored new settings.
  final void Function(SyncSettings? settings)? onChanged;

  final Random _random;

  /// Makes the request of [message] (`serverUrl`, `redirectUri`, and
  /// `label`), and replies `{url}`: the page to open in the sign-in
  /// window. Invalid input replies `{error: text}`.
  Future<Map<String, Object?>> begin(Map<dynamic, dynamic> message) async {
    final serverUrl = message['serverUrl'];
    final redirectUri = message['redirectUri'];
    final label = message['label'];
    if (serverUrl is! String || redirectUri is! String || label is! String) {
      return {'error': 'beginSignIn needs serverUrl, redirectUri, and label.'};
    }
    final String url;
    try {
      url = parseNewServerUrl(serverUrl);
    } on FormatException catch (error) {
      return {'error': error.message};
    }
    if (!_extensionRedirect.hasMatch(redirectUri)) {
      return {'error': 'The redirect address is not of this extension.'};
    }
    final request = HandoffRequest.create(
      serverUrl: url,
      clientId: HandoffClients.chromeExtension,
      redirectUri: redirectUri,
      label: label.trim().isEmpty ? 'Chrome' : label.trim(),
      installationId: await _installationId(),
      random: _random,
    );
    await session.set(pendingEntry, {
      ...request.toJson(),
      'label': label.trim().isEmpty ? 'Chrome' : label.trim(),
    });
    return {'url': '${request.authorizeUrl}'};
  }

  /// Reads the URL that the sign-in window came back with (`url` of
  /// [message]), trades its code, and stores the device session.
  ///
  /// Replies `{check, name, label}`, or `{error: text}`: "Sign-in
  /// failed." for a wrong `state`, a wrong `iss`, an error, or a refused
  /// code, and "Not invited." for `access_denied`. A failure stores
  /// nothing. The pending request works one time.
  Future<Map<String, Object?>> finish(Map<dynamic, dynamic> message) async {
    final stored = await session.get(pendingEntry);
    await session.remove(pendingEntry);
    final request = HandoffRequest.fromJson(stored);
    final returned = message['url'];
    if (returned is! String || returned.isEmpty) {
      return {'error': 'Sign-in was canceled.'};
    }
    final uri = Uri.tryParse(returned);
    if (request == null || uri == null) return {'error': 'Sign-in failed.'};
    final HandoffResult result;
    try {
      result = await request.exchange(request.readRedirect(uri), post);
    } on HandoffException catch (error) {
      return {
        'error': switch (error.failure) {
          HandoffFailure.denied => 'Not invited.',
          HandoffFailure.failed => 'Sign-in failed.',
          HandoffFailure.network => 'Could not reach the server.',
        },
      };
    }
    final next = SyncSettings.parse(
      serverUrl: request.serverUrl,
      token: result.credential.token,
    );
    await settings.write(next);
    // The read inside the lock tells the store which settings the pair
    // is for.
    await credentials.locked(() async {
      await credentials.read();
      await credentials.write(result.credential);
    });
    final label = (stored as Map)['label'];
    final account = {
      'name': result.accountName,
      'label': label is String ? label : 'Chrome',
    };
    await local.set(accountKey, {
      ...account,
      'session': result.credential.sessionId,
    });
    onChanged?.call(next);
    return {'check': (await check(next)).name, ...account};
  }

  /// Replies `{name, label}` of the sign-in that the stored settings
  /// belong to, `{signedIn: true}` for a pasted token, and an empty map
  /// for no sign-in.
  Future<Map<String, Object?>> account() async {
    final stored = await local.get(accountKey);
    final current = await settings.read();
    if (current == null) return const {};
    if (stored is! Map) return const {'signedIn': true};
    final session = DeviceCredential(token: current.token).sessionId;
    final name = stored['name'];
    final label = stored['label'];
    if (session == null ||
        stored['session'] != session ||
        name is! String ||
        label is! String) {
      return const {'signedIn': true};
    }
    return {'name': name, 'label': label};
  }

  /// Signs the device of [old] out on the server, before the settings
  /// go (GH53-AC32). A token that the person pasted, and that the server
  /// did not trade yet, is not a device session and is not sent.
  ///
  /// The server can be away. The settings go in both cases.
  Future<void> signedOut(SyncSettings old) async {
    await local.remove(accountKey);
    if (DeviceCredential(token: old.token).rotates) {
      // A server that does not answer must not hold the options page.
      await revokeDevice(
        old.serverUrl,
        old.token,
        post,
      ).timeout(revokeTimeout, onTimeout: () => false);
    }
  }

  Future<String> _installationId() async {
    final stored = await local.get(installationKey);
    if (stored is String &&
        RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(stored)) {
      return stored;
    }
    final id = base64Url
        .encode([for (var i = 0; i < 16; i++) _random.nextInt(256)])
        .replaceAll('=', '');
    await local.set(installationKey, id);
    return id;
  }
}
