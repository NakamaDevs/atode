/// The options page's [OptionsBackend] over `chrome.*`. Browser only.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:atode_local/atode_local.dart';

import 'chrome_api.dart';
import 'options_controller.dart';

@JS('chrome')
external JSObject get _chrome;

final class ChromeOptionsBackend implements OptionsBackend {
  final _store = StorageAreaSyncSettings(ChromeLocalStorage());

  @override
  Future<SyncSettings?> settings() => _store.read();

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    final runtime = _chrome.getProperty<JSObject>('runtime'.toJS);
    final reply = jsToDart(
      await runtime
          .callMethod<JSPromise<JSAny?>>('sendMessage'.toJS, dartToJs(message))
          .toDart,
    );
    return reply is Map ? reply.cast<String, Object?>() : {};
  }

  @override
  Future<({String name, String label})?> account() async {
    final reply = await send({'type': 'account'});
    final name = reply['name'];
    final label = reply['label'];
    return name is String && label is String
        ? (name: name, label: label)
        : null;
  }

  /// `chrome.identity.getRedirectURL('oauth')`. The server allows this
  /// address only for an extension ID on its list (GH53-AC19).
  @override
  String get redirectUri => _chrome
      .getProperty<JSObject>('identity'.toJS)
      .callMethod<JSString>('getRedirectURL'.toJS, 'oauth'.toJS)
      .toDart;

  @override
  String get deviceLabel =>
      browserLabel(_userAgentPlatform ?? '', _navigatorPlatform ?? '');

  /// `chrome.identity.launchWebAuthFlow` opens the page in a window of
  /// its own, and closes it when the page goes to [redirectUri]. A
  /// passkey prompt works in that window: the page is a normal page of
  /// the server (the spike of GH53-AC1).
  @override
  Future<String?> launchSignIn(String url) async {
    final details = JSObject()
      ..['url'] = url.toJS
      ..['interactive'] = true.toJS;
    final result = await _chrome
        .getProperty<JSObject>('identity'.toJS)
        .callMethod<JSPromise<JSString?>>('launchWebAuthFlow'.toJS, details)
        .toDart;
    return result?.toDart;
  }
}

@JS('navigator.userAgentData.platform')
external String? get _userAgentPlatformUnsafe;

@JS('navigator.userAgentData')
external JSObject? get _userAgentData;

String? get _userAgentPlatform =>
    _userAgentData == null ? null : _userAgentPlatformUnsafe;

@JS('navigator.platform')
external String? get _navigatorPlatform;
