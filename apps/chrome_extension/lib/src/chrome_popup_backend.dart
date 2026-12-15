/// The popup's [PopupBackend] over `chrome.*`. Browser only.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';

import 'chrome_api.dart';
import 'popup_controller.dart';

@JS('chrome')
external JSObject get _chrome;

JSObject _api(String name) => _chrome.getProperty<JSObject>(name.toJS);

Future<JSAny?> _call(String api, String method, [JSAny? argument]) =>
    (argument == null
            ? _api(api).callMethod<JSPromise<JSAny?>>(method.toJS)
            : _api(api).callMethod<JSPromise<JSAny?>>(method.toJS, argument))
        .toDart;

final class ChromePopupBackend implements PopupBackend {
  // The popup only reads, so it never moves the old value: the worker
  // does (GH-76).
  final _store = KeyedLinkStore(ChromeLocalStorage(), moveOldValue: false);

  @override
  Future<ToolbarTab?> toolbarTab() async {
    // tabs.getCurrent gives a tab only when the popup runs as a page.
    if (await _call('tabs', 'getCurrent') != null) return null;
    final tabs = jsToDart(
      await _call(
        'tabs',
        'query',
        dartToJs({'active': true, 'currentWindow': true}),
      ),
    );
    if (tabs is! List || tabs.isEmpty) return null;
    final tab = tabs.first as Map<String, Object?>;
    final id = tab['id'];
    if (id is! num) return null;
    return (
      id: id.toInt(),
      url: (tab['url'] as String?) ?? '',
      title: (tab['title'] as String?) ?? '',
    );
  }

  @override
  Future<List<Link>> recentLinks() => _store.list();

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    final reply = jsToDart(
      await _call('runtime', 'sendMessage', dartToJs(message)),
    );
    return reply is Map ? reply.cast<String, Object?>() : {};
  }

  @override
  Future<void> openTab(String url) async {
    await _call('tabs', 'create', dartToJs({'url': url}));
  }

  @override
  Future<void> sync() => send({'type': 'sync'});

  @override
  Future<SyncView> syncView() => readSyncView(
    StorageAreaSyncSettings(ChromeLocalStorage()),
    SyncStateStore(ChromeLocalStorage()),
  );
}
