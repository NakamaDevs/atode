/// The popup's [PopupBackend] over `chrome.*`. Browser only.
library;

import 'dart:js_interop';

import 'chrome_api.dart';
import 'popup_controller.dart';

// Full names, so the built JavaScript shows each call (GH-123).
@JS('chrome.tabs.getCurrent')
external JSPromise<JSAny?> _tabsGetCurrent();

@JS('chrome.tabs.query')
external JSPromise<JSAny?> _tabsQuery(JSAny? query);

@JS('chrome.tabs.create')
external JSPromise<JSAny?> _tabsCreate(JSAny? properties);

@JS('chrome.windows.getCurrent')
external JSPromise<JSAny?> _windowsGetCurrent();

@JS('chrome.runtime.sendMessage')
external JSPromise<JSAny?> _sendMessage(JSAny? message);

@JS('chrome.runtime.openOptionsPage')
external JSPromise<JSAny?> _openOptionsPage();

final class ChromePopupBackend implements PopupBackend {
  @override
  Future<ToolbarTab?> toolbarTab() async {
    // tabs.getCurrent gives a tab only when the popup runs as a page.
    if (await _tabsGetCurrent().toDart != null) return null;
    final query = dartToJs({'active': true, 'currentWindow': true});
    final tabs = jsToDart(await _tabsQuery(query).toDart);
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
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    final reply = jsToDart(await _sendMessage(dartToJs(message)).toDart);
    return reply is Map ? reply.cast<String, Object?>() : {};
  }

  @override
  Future<int> windowId() async {
    final window = jsToDart(await _windowsGetCurrent().toDart);
    return ((window! as Map)['id'] as num).toInt();
  }

  @override
  Future<PopupAccount> account() async {
    final reply = await send({'type': 'account'});
    final name = reply['name'];
    return (
      signedIn: name is String || reply['signedIn'] == true,
      name: name is String ? name : null,
    );
  }

  @override
  Future<void> openOptions() => _openOptionsPage().toDart;

  @override
  Future<void> openTab(String url) async {
    final properties = dartToJs({'url': url});
    await _tabsCreate(properties).toDart;
  }
}
