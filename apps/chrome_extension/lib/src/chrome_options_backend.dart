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
}
