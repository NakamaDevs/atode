/// The few `chrome.*` calls the worker needs, as `dart:js_interop` bindings.
///
/// The `chrome_extension` package wraps `runtime.onMessage` as a stream whose
/// listener returns undefined, so Chrome closes the reply channel before an
/// async reply. These bindings return true from the listener instead.
///
/// Each binding has the full name of its function, such as
/// `chrome.tabs.query`. dart2js writes that name in the output, and the
/// review of the Chrome Web Store looks for it there (GH-123). Do not make a
/// name at run time. Compute an argument before the call: dart2js splits
/// `chrome.tabs.query(...)` into two statements when it converts an argument
/// inside the call.
///
/// This library works only in a browser. Do not import it from VM tests.
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:atode_local/atode_local.dart';

import 'extension_identity.dart';
import 'session_service.dart';
import 'tab_saver.dart';

@JS('chrome.storage.local.get')
external JSPromise<JSObject> _localGet(JSAny? keys);

@JS('chrome.storage.local.set')
external JSPromise<JSAny?> _localSet(JSAny? items);

@JS('chrome.storage.local.remove')
external JSPromise<JSAny?> _localRemove(JSAny? keys);

@JS('chrome.storage.local.getKeys')
external JSAny? get _localGetKeysOrNull;

@JS('chrome.storage.local.getKeys')
external JSPromise<JSArray<JSString>> _localGetKeys();

@JS('chrome.storage.session.get')
external JSPromise<JSObject> _sessionGet(JSAny? keys);

@JS('chrome.storage.session.set')
external JSPromise<JSAny?> _sessionSet(JSAny? items);

@JS('chrome.storage.session.remove')
external JSPromise<JSAny?> _sessionRemove(JSAny? keys);

@JS('chrome.storage.session.getKeys')
external JSAny? get _sessionGetKeysOrNull;

@JS('chrome.storage.session.getKeys')
external JSPromise<JSArray<JSString>> _sessionGetKeys();

@JS('chrome.action.setBadgeText')
external JSPromise<JSAny?> _setBadgeText(JSAny? details);

@JS('chrome.action.setTitle')
external JSPromise<JSAny?> _setTitle(JSAny? details);

@JS('chrome.action.setPopup')
external JSPromise<JSAny?> _setPopup(JSAny? details);

@JS('chrome.runtime.getManifest')
external JSObject _getManifest();

@JS('chrome.tabs.query')
external JSPromise<JSAny?> _tabsQuery(JSAny? query);

@JS('chrome.tabs.get')
external JSPromise<JSAny?> _tabsGet(int id);

@JS('chrome.tabs.create')
external JSPromise<JSAny?> _tabsCreate(JSAny? properties);

@JS('chrome.tabs.update')
external JSPromise<JSObject> _tabsUpdate(int id, JSAny? properties);

@JS('chrome.tabs.reload')
external JSPromise<JSAny?> _tabsReload(int id);

@JS('chrome.tabs.remove')
external JSPromise<JSAny?> _tabsRemove(JSAny? ids);

@JS('chrome.windows.create')
external JSPromise<JSAny?> _windowsCreate(JSAny? data);

@JS('chrome.windows.update')
external JSPromise<JSAny?> _windowsUpdate(JSNumber id, JSAny? info);

@JS('chrome.alarms.create')
external JSAny? _alarmsCreate(String name, JSAny? info);

@JS('chrome.contextMenus.create')
external JSAny? _contextMenusCreate(JSAny? item);

@JS('chrome.runtime.onMessage.addListener')
external void _onMessage(JSFunction listener);

@JS('chrome.runtime.onStartup.addListener')
external void _onStartup(JSFunction listener);

@JS('chrome.runtime.onInstalled.addListener')
external void _onInstalled(JSFunction listener);

@JS('chrome.contextMenus.onClicked.addListener')
external void _onMenuClicked(JSFunction listener);

@JS('chrome.alarms.onAlarm.addListener')
external void _onAlarm(JSFunction listener);

@JS('chrome.action.onClicked.addListener')
external void _onActionClicked(JSFunction listener);

@JS('chrome.commands.onCommand.addListener')
external void _onCommand(JSFunction listener);

/// One area of `chrome.storage` as a [StorageArea].
///
/// Values cross the boundary as JSON text, so Dart sees plain maps and lists.
abstract base class ChromeStorage implements KeyedStorageArea {
  JSPromise<JSObject> _get(JSAny? keys);
  JSPromise<JSAny?> _set(JSAny? items);
  JSPromise<JSAny?> _remove(JSAny? keys);

  /// All keys, or null when this Chrome has no `getKeys`.
  JSPromise<JSArray<JSString>>? _getKeys();

  @override
  Future<Object?> get(String key) async {
    final result = await _get(key.toJS).toDart;
    final value = result.getProperty<JSAny?>(key.toJS);
    if (value == null) return null;
    return jsonDecode(_stringify(value));
  }

  @override
  Future<void> set(String key, Object? value) async {
    final items = JSObject()..setProperty(key.toJS, _parse(jsonEncode(value)));
    await _set(items).toDart;
  }

  @override
  Future<void> remove(String key) async {
    await _remove(key.toJS).toDart;
  }

  /// One `get` with an array of keys (GH-76).
  @override
  Future<Map<String, Object?>> getMany(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isEmpty) return {};
    final result = await _get(_parse(jsonEncode(list))).toDart;
    return _decodeItems(result);
  }

  /// `getKeys` and one `get` of the matching keys. Chrome before 130 has no
  /// `getKeys`: then one `get(null)` (GH-76).
  @override
  Future<Map<String, Object?>> getPrefixed(String prefix) async {
    final keys = await _getKeys()?.toDart;
    if (keys != null) {
      return getMany([
        for (final key in keys.toDart)
          if (key.toDart.startsWith(prefix)) key.toDart,
      ]);
    }
    final all = await _get(null).toDart;
    return {
      for (final entry in _decodeItems(all).entries)
        if (entry.key.startsWith(prefix)) entry.key: entry.value,
    };
  }

  /// One `set` with every item (GH-76).
  @override
  Future<void> setMany(Map<String, Object?> items) async {
    if (items.isEmpty) return;
    await _set(_parse(jsonEncode(items))).toDart;
  }

  /// One `remove` with an array of keys (GH-76).
  @override
  Future<void> removeMany(Iterable<String> keys) async {
    final list = keys.toList();
    if (list.isEmpty) return;
    await _remove(_parse(jsonEncode(list))).toDart;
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
  @override
  JSPromise<JSObject> _get(JSAny? keys) => _localGet(keys);

  @override
  JSPromise<JSAny?> _set(JSAny? items) => _localSet(items);

  @override
  JSPromise<JSAny?> _remove(JSAny? keys) => _localRemove(keys);

  @override
  JSPromise<JSArray<JSString>>? _getKeys() =>
      _localGetKeysOrNull == null ? null : _localGetKeys();
}

/// `chrome.storage.session`: in the memory of the browser, gone when
/// Chrome closes. It holds the access token (GH54-AC38).
final class ChromeSessionStorage extends ChromeStorage {
  @override
  JSPromise<JSObject> _get(JSAny? keys) => _sessionGet(keys);

  @override
  JSPromise<JSAny?> _set(JSAny? items) => _sessionSet(items);

  @override
  JSPromise<JSAny?> _remove(JSAny? keys) => _sessionRemove(keys);

  @override
  JSPromise<JSArray<JSString>>? _getKeys() =>
      _sessionGetKeysOrNull == null ? null : _sessionGetKeys();
}

/// The toolbar badge, through `chrome.action.setBadgeText`.
final class ChromeBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {
    final details = JSObject()
      ..setProperty('tabId'.toJS, tabId.toJS)
      ..setProperty('text'.toJS, text.toJS);
    await _setBadgeText(details).toDart;
  }
}

/// The tabs of a window, through `chrome.tabs` and `chrome.windows`
/// (GH-109). The `tabs` permission gives the address of each tab.
final class ChromeTabs implements BrowserTabs {
  @override
  Future<List<BrowserTab>> inWindow(int windowId) =>
      _query({'windowId': windowId});

  static Future<List<BrowserTab>> _query(Map<String, Object?> filter) async {
    final query = dartToJs(filter);
    return _tabs(await _tabsQuery(query).toDart);
  }

  static List<BrowserTab> _tabs(JSAny? tabs) => [
    for (final tab in jsToDart(tabs)! as List)
      ?browserTabFromJson((tab as Map).cast<String, Object?>()),
  ];

  @override
  Future<void> close(List<int> ids) async {
    final list = dartToJs(ids);
    await _tabsRemove(list).toDart;
  }

  @override
  Future<void> openWindow(List<String> urls) async {
    final data = dartToJs({'url': urls});
    await _windowsCreate(data).toDart;
  }

  @override
  Future<List<BrowserTab>> under(String root) =>
      // Chrome gives only the tabs of the server, not each tab.
      _query({'url': '$root*'});

  @override
  Future<void> show(int id, String url) async {
    final before = await _address(id);
    final page = dartToJs({'url': url, 'active': true});
    final tab = await _tabsUpdate(id, page).toDart;
    final windowId = tab.getProperty<JSNumber>('windowId'.toJS);
    final focus = dartToJs({'focused': true});
    await _windowsUpdate(windowId, focus).toDart;
    // Chrome loads no page when only the fragment changes, or nothing.
    if (before?.split('#').first != url.split('#').first) return;
    for (var i = 0; i < 20 && await _address(id) != url; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await _tabsReload(id).toDart;
  }

  /// The address of the tab [id].
  static Future<String?> _address(int id) async {
    final tab = await _tabsGet(id).toDart;
    return _browserTab(tab)?.url;
  }

  @override
  Future<int> openTab(String url, {int? windowId}) async {
    final properties = dartToJs({'url': url, 'windowId': ?windowId});
    final tab = await _tabsCreate(properties).toDart;
    return ((jsToDart(tab)! as Map)['id'] as num).toInt();
  }

  @override
  Future<bool> loadsApp(int id, String url) async {
    final limit = DateTime.now().add(const Duration(seconds: 15));
    var other = 0;
    while (DateTime.now().isBefore(limit)) {
      final tab = await _tabsGet(id).toDart;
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
    final badge = dartToJs({'text': message == null ? '' : '!'});
    await _setBadgeText(badge).toDart;
    final title = dartToJs({'title': chromeIdentity().tooltip(message)});
    await _setTitle(title).toDart;
  }
}

/// The name and the tooltip of this build, from its manifest (GH-131).
ExtensionIdentity chromeIdentity() => ExtensionIdentity.fromManifest(
  (jsToDart(_getManifest())! as Map).cast<String, Object?>(),
);

@JS('JSON.stringify')
external String _stringify(JSAny? value);

@JS('JSON.parse')
external JSAny? _parse(String text);

/// Converts a JS value to Dart through JSON.
Object? jsToDart(JSAny? value) =>
    value == null ? null : jsonDecode(_stringify(value));

/// Converts a JSON-like Dart value to JS.
JSAny? dartToJs(Object? value) => _parse(jsonEncode(value));

/// Calls [onMessage] for each `runtime.onMessage` message and sends its
/// reply. The listener returns true, which keeps the reply channel open.
void addMessageListener(Future<Object?> Function(Object? message) onMessage) {
  _onMessage(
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
  _onMenuClicked(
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
  _alarmsCreate(name, info);
}

/// Calls [onAlarm] each time the alarm [name] fires.
void addAlarmListener(String name, void Function() onAlarm) {
  _onAlarm(
    ((JSObject alarm) {
      final data = jsToDart(alarm)! as Map<String, Object?>;
      if (data['name'] == name) onAlarm();
    }).toJS,
  );
}

/// Sets if a click on the toolbar button opens the popup (GH-109).
Future<void> showActionPopup(bool on) async {
  final details = dartToJs({'popup': on ? 'index.html' : ''});
  await _setPopup(details).toDart;
}

BrowserTab? _browserTab(JSAny? tab) {
  final json = jsToDart(tab);
  return json is Map ? browserTabFromJson(json.cast<String, Object?>()) : null;
}

/// Calls [onClick] for each click on the toolbar button that opens no
/// popup.
void addActionListener(void Function(BrowserTab? tab) onClick) =>
    _onActionClicked(((JSAny? tab) => onClick(_browserTab(tab))).toJS);

/// Calls [onRun] with the ID of each clicked item of the toolbar menu.
void addActionMenuListener(
  Set<String> ids,
  void Function(String id, BrowserTab? tab) onRun,
) => _onMenuClicked(
  ((JSObject info, JSAny? tab) {
    final id = (jsToDart(info)! as Map)['menuItemId'];
    if (ids.contains(id)) onRun(id as String, _browserTab(tab));
  }).toJS,
);

/// Calls [onRun] with the name of each keyboard shortcut of the manifest.
void addCommandListener(void Function(String name, BrowserTab? tab) onRun) =>
    _onCommand(
      ((JSString name, JSAny? tab) => onRun(
        name.toDart,
        _browserTab(tab),
      )).toJS,
    );

/// Starts the worker with the browser, so a click has the action that the
/// person chose.
void startWithBrowser() {
  final listener = (() {}).toJS;
  _onStartup(listener);
}

/// Creates the menu item [menuId] on install and on update, on pages and
/// links or on [contexts].
void createMenuOnInstall(
  String menuId,
  String title, {
  List<String> contexts = const ['page', 'link'],
}) {
  _onInstalled(
    ((JSAny? details) {
      final item = dartToJs({
        'id': menuId,
        'title': title,
        'contexts': contexts,
      });
      _contextMenusCreate(item);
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
