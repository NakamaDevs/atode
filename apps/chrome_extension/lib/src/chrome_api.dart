/// The few `chrome.*` calls the worker needs, as `dart:js_interop` bindings.
///
/// The `chrome_extension` package wraps `runtime.onMessage` as a stream whose
/// listener returns undefined, so Chrome closes the reply channel before an
/// async reply. These bindings return true from the listener instead.
///
/// This library works only in a browser. Do not import it from VM tests.
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:atode_local/atode_local.dart';

import 'session_service.dart';
import 'tab_saver.dart';

@JS('chrome')
external JSObject get _chrome;

JSObject _api(String path) {
  var object = _chrome;
  for (final part in path.split('.')) {
    object = object.getProperty<JSObject>(part.toJS);
  }
  return object;
}

/// One area of `chrome.storage` as a [StorageArea].
///
/// Values cross the boundary as JSON text, so Dart sees plain maps and lists.
base class ChromeStorage implements KeyedStorageArea {
  ChromeStorage(this.area);

  /// `local` or `session`.
  final String area;

  @override
  Future<Object?> get(String key) async {
    final result = await _api('storage.$area')
        .callMethod<JSPromise<JSObject>>('get'.toJS, key.toJS)
        .toDart;
    final value = result.getProperty<JSAny?>(key.toJS);
    if (value == null) return null;
    return jsonDecode(_stringify(value));
  }

  @override
  Future<void> set(String key, Object? value) async {
    final items = JSObject()..setProperty(key.toJS, _parse(jsonEncode(value)));
    await _api('storage.$area')
        .callMethod<JSPromise<JSAny?>>('set'.toJS, items)
        .toDart;
  }

  @override
  Future<void> remove(String key) async {
    await _api('storage.$area')
        .callMethod<JSPromise<JSAny?>>('remove'.toJS, key.toJS)
        .toDart;
  }

  /// One `get` with an array of keys (GH-76).
  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isEmpty) return {};
    final result = await _api('storage.$area')
        .callMethod<JSPromise<JSObject>>('get'.toJS, _parse(jsonEncode(list)))
        .toDart;
    return _decodeItems(result);
  }

  /// `getKeys` and one `get` of the matching keys. Chrome before 130 has no
  /// `getKeys`: then one `get(null)` (GH-76).
  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async {
    final storage = _api('storage.$area');
    if (storage.has('getKeys')) {
      final keys = await storage
          .callMethod<JSPromise<JSArray<JSString>>>('getKeys'.toJS)
          .toDart;
      return getMany([
        for (final key in keys.toDart)
          if (key.toDart.startsWith(prefix)) key.toDart,
      ]);
    }
    final all = await storage
        .callMethod<JSPromise<JSObject>>('get'.toJS, null)
        .toDart;
    return {
      for (final entry in _decodeItems(all).entries)
        if (entry.key.startsWith(prefix)) entry.key: entry.value,
    };
  }

  /// One `set` with every item (GH-76).
  @override
  Future<void> setMany(Map<String, Object?> items) async {
    if (items.isEmpty) return;
    await _api('storage.$area')
        .callMethod<JSPromise<JSAny?>>('set'.toJS, _parse(jsonEncode(items)))
        .toDart;
  }

  /// One `remove` with an array of keys (GH-76).
  @override
  Future<void> removeMany(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isEmpty) return;
    await _api('storage.$area')
        .callMethod<JSPromise<JSAny?>>('remove'.toJS, _parse(jsonEncode(list)))
        .toDart;
  }

  /// The items of a `get` result as Dart values.
  static Map<String, Object?> _decodeItems(JSObject result) {
    final decoded = jsonDecode(_stringify(result));
    return decoded is Map
        ? {for (final entry in decoded.entries) '${entry.key}': entry.value}
        : {};
  }
}

/// `chrome.storage.local`: it stays on this computer and lasts.
final class ChromeLocalStorage extends ChromeStorage {
  ChromeLocalStorage() : super('local');
}

/// `chrome.storage.session`: in the memory of the browser, gone when
/// Chrome closes. It holds the access token (GH54-AC38).
final class ChromeSessionStorage extends ChromeStorage {
  ChromeSessionStorage() : super('session');
}

/// The toolbar badge, through `chrome.action.setBadgeText`.
final class ChromeBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {
    final details = JSObject()
      ..setProperty('tabId'.toJS, tabId.toJS)
      ..setProperty('text'.toJS, text.toJS);
    await _api('action')
        .callMethod<JSPromise<JSAny?>>('setBadgeText'.toJS, details)
        .toDart;
  }
}

/// The tabs of a window, through `chrome.tabs` and `chrome.windows`
/// (GH-109). The `tabs` permission gives the address of each tab.
final class ChromeTabs implements BrowserTabs {
  static Future<JSAny?> _call(String api, String method, Object? argument) =>
      _api(api)
          .callMethod<JSPromise<JSAny?>>(method.toJS, dartToJs(argument))
          .toDart;

  @override
  Future<List<BrowserTab>> inWindow(int windowId) async =>
      _tabs(await _call('tabs', 'query', {'windowId': windowId}));

  static List<BrowserTab> _tabs(JSAny? tabs) => [
    for (final tab in jsToDart(tabs)! as List)
      ?browserTabFromJson((tab as Map).cast<String, Object?>()),
  ];

  @override
  Future<void> close(List<int> ids) => _call('tabs', 'remove', ids);

  @override
  Future<void> openWindow(List<String> urls) =>
      _call('windows', 'create', {'url': urls});

  @override
  Future<List<BrowserTab>> under(String root) async => _tabs(
    // Chrome gives only the tabs of the server, not each tab.
    await _call('tabs', 'query', {'url': '$root*'}),
  );

  @override
  Future<void> show(int id, String url) async {
    final before = await _address(id);
    final tab = await _api('tabs')
        .callMethod<JSPromise<JSObject>>(
          'update'.toJS,
          id.toJS,
          dartToJs({'url': url, 'active': true}),
        )
        .toDart;
    await _api('windows')
        .callMethod<JSPromise<JSAny?>>(
          'update'.toJS,
          tab.getProperty<JSNumber>('windowId'.toJS),
          dartToJs({'focused': true}),
        )
        .toDart;
    // Chrome loads no page when only the fragment changes, or nothing.
    if (before?.split('#').first != url.split('#').first) return;
    for (var i = 0; i < 20 && await _address(id) != url; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await _api('tabs')
        .callMethod<JSPromise<JSAny?>>('reload'.toJS, id.toJS)
        .toDart;
  }

  /// The address of the tab [id].
  static Future<String?> _address(int id) async {
    final tab = await _api('tabs')
        .callMethod<JSPromise<JSAny?>>('get'.toJS, id.toJS)
        .toDart;
    return _browserTab(tab)?.url;
  }

  @override
  Future<int> openTab(String url, {int? windowId}) async {
    final tab = await _call('tabs', 'create', {
      'url': url,
      'windowId': ?windowId,
    });
    return ((jsToDart(tab)! as Map)['id'] as num).toInt();
  }

  @override
  Future<bool> loadsApp(int id, String url) async {
    final limit = DateTime.now().add(const Duration(seconds: 15));
    var other = 0;
    while (DateTime.now().isBefore(limit)) {
      final tab = await _api('tabs')
          .callMethod<JSPromise<JSAny?>>('get'.toJS, id.toJS)
          .toDart;
      final json = (jsToDart(tab)! as Map).cast<String, Object?>();
      switch (webAppLoaded(json, url)) {
        case true:
          return true;
        // The old page can show for a moment before the new one starts.
        case false when ++other == 20:
          return false;
        case false || null:
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return false;
  }

  @override
  Future<void> warn(String? message) async {
    await _call('action', 'setBadgeText', {'text': message == null ? '' : '!'});
    await _call('action', 'setTitle', {
      'title': message == null ? 'Save to Atode' : 'Atode: $message',
    });
  }
}

@JS('JSON.stringify')
external String _stringify(JSAny? value);

@JS('JSON.parse')
external JSAny? _parse(String text);

/// Converts a JS value to Dart through JSON.
Object? jsToDart(JSAny? value) =>
    value == null ? null : jsonDecode(_stringify(value));

/// Converts a JSON-like Dart value to JS.
JSAny? dartToJs(Object? value) => _parse(jsonEncode(value));

void _addListener(String event, JSFunction listener) =>
    _api(event).callMethod<JSAny?>('addListener'.toJS, listener);

/// Calls [onMessage] for each `runtime.onMessage` message and sends its
/// reply. The listener returns true, which keeps the reply channel open.
void addMessageListener(Future<Object?> Function(Object? message) onMessage) {
  _addListener(
    'runtime.onMessage',
    ((JSAny? message, JSAny? sender, JSFunction sendResponse) {
      onMessage(jsToDart(message))
          .then((reply) => sendResponse.callAsFunction(null, dartToJs(reply)));
      return true.toJS;
    }).toJS,
  );
}

/// A `contextMenus.onClicked` click: the tab (may be absent), the page url,
/// and the link url when the click was on a link.
typedef MenuClick = ({
  int? tabId,
  String? tabTitle,
  String? pageUrl,
  String? linkUrl,
});

/// Calls [onClick] for each click on the menu item [menuId].
void addMenuClickListener(String menuId, void Function(MenuClick) onClick) {
  _addListener(
    'contextMenus.onClicked',
    ((JSObject info, JSObject? tab) {
      final data = jsToDart(info)! as Map<String, Object?>;
      if (data['menuItemId'] != menuId) return;
      final tabData = tab == null
          ? null
          : jsToDart(tab) as Map<String, Object?>?;
      onClick((
        tabId: (tabData?['id'] as num?)?.toInt(),
        tabTitle: tabData?['title'] as String?,
        pageUrl: data['pageUrl'] as String?,
        linkUrl: data['linkUrl'] as String?,
      ));
    }).toJS,
  );
}

@JS('fetch')
external JSPromise<JSObject> _fetch(String url, JSObject init);

/// Sends [form] as `application/x-www-form-urlencoded` to [url] with
/// `fetch`, for the token and revoke routes of the server (GH-53). It
/// sends no cookie.
Future<({int status, String body})> postForm(
  Uri url,
  Map<String, String> form,
) async {
  final init = JSObject()
    ..setProperty('method'.toJS, 'POST'.toJS)
    ..setProperty('credentials'.toJS, 'omit'.toJS)
    ..setProperty('cache'.toJS, 'no-store'.toJS)
    ..setProperty(
      'headers'.toJS,
      dartToJs({'content-type': 'application/x-www-form-urlencoded'}),
    )
    ..setProperty('body'.toJS, Uri(queryParameters: form).query.toJS);
  final response = await _fetch('$url', init).toDart;
  final text = await response
      .callMethod<JSPromise<JSString>>('text'.toJS)
      .toDart;
  return (
    status: response.getProperty<JSNumber>('status'.toJS).toDartInt,
    body: text.toDart,
  );
}

/// Sets the alarm [name] to fire once, [after] from now. An alarm with the
/// same name replaces the earlier one. Chrome keeps it while the worker is
/// stopped, and starts the worker for it (GH38-AC8).
void createAlarm(String name, Duration after) {
  final info = dartToJs({
    'when': DateTime.now().add(after).millisecondsSinceEpoch,
  });
  _api('alarms').callMethod<JSAny?>('create'.toJS, name.toJS, info);
}

/// Calls [onAlarm] each time the alarm [name] fires.
void addAlarmListener(String name, void Function() onAlarm) {
  _addListener(
    'alarms.onAlarm',
    ((JSObject alarm) {
      final data = jsToDart(alarm)! as Map<String, Object?>;
      if (data['name'] == name) onAlarm();
    }).toJS,
  );
}

/// Sets if a click on the toolbar button opens the popup (GH-109).
Future<void> showActionPopup(bool on) async {
  await _api('action')
      .callMethod<JSPromise<JSAny?>>(
        'setPopup'.toJS,
        dartToJs({'popup': on ? 'index.html' : ''}),
      )
      .toDart;
}

BrowserTab? _browserTab(JSAny? tab) {
  final json = jsToDart(tab);
  return json is Map ? browserTabFromJson(json.cast<String, Object?>()) : null;
}

/// Calls [onClick] for each click on the toolbar button that opens no
/// popup.
void addActionListener(void Function(BrowserTab? tab) onClick) => _addListener(
  'action.onClicked',
  ((JSAny? tab) => onClick(_browserTab(tab))).toJS,
);

/// Calls [onRun] with the ID of each clicked item of the toolbar menu.
void addActionMenuListener(
  Set<String> ids,
  void Function(String id, BrowserTab? tab) onRun,
) => _addListener(
  'contextMenus.onClicked',
  ((JSObject info, JSAny? tab) {
    final id = (jsToDart(info)! as Map)['menuItemId'];
    if (ids.contains(id)) onRun(id as String, _browserTab(tab));
  }).toJS,
);

/// Calls [onRun] with the name of each keyboard shortcut of the manifest.
void addCommandListener(void Function(String name, BrowserTab? tab) onRun) =>
    _addListener(
      'commands.onCommand',
      ((JSString name, JSAny? tab) => onRun(
        name.toDart,
        _browserTab(tab),
      )).toJS,
    );

/// Starts the worker with the browser, so a click has the action that the
/// person chose.
void startWithBrowser() => _addListener('runtime.onStartup', (() {}).toJS);

/// Creates the menu item [menuId] on install and on update, on pages and
/// links or on [contexts].
void createMenuOnInstall(
  String menuId,
  String title, {
  List<String> contexts = const ['page', 'link'],
}) {
  _addListener(
    'runtime.onInstalled',
    ((JSAny? details) {
      final item = dartToJs({
        'id': menuId,
        'title': title,
        'contexts': contexts,
      });
      _api('contextMenus').callMethod<JSAny?>('create'.toJS, item);
    }).toJS,
  );
}

/// Sets `globalThis[name]` to a function that takes a tab-like object and
/// returns a promise of [handler]'s reply.
void exposeOnGlobal(
  String name,
  Future<Object?> Function(Object? argument) handler,
) {
  globalContext.setProperty(
    name.toJS,
    ((JSAny? argument) => handler(jsToDart(argument)).then(dartToJs).toJS).toJS,
  );
}
