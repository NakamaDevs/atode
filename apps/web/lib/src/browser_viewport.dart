/// The [ListViewport] of a real browser. Only web/main.dart imports this
/// file: it needs `dart:js_interop`.
library;

import 'dart:js_interop';

import 'list_viewport.dart';

@JS('window')
external _Window get _window;

@JS('document.querySelector')
external _Element? _querySelector(String selector);

extension type _Window(JSObject _) implements JSObject {
  external double get innerHeight;
  external void addEventListener(String type, JSFunction listener);
  external int requestAnimationFrame(JSFunction body);
  external void scrollBy(double x, double y);
  external _Storage get sessionStorage;
}

extension type _Element(JSObject _) implements JSObject {
  external _Rect getBoundingClientRect();
}

extension type _Rect(JSObject _) implements JSObject {
  external double get top;
  external double get height;
}

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

final class BrowserViewport implements ListViewport {
  BrowserViewport();

  static const storageKey = 'atode.list.v1';

  var _waits = false;

  @override
  void listen(void Function() onMove) {
    void moved() {
      if (_waits) return;
      _waits = true;
      afterFrame(() {
        _waits = false;
        onMove();
      });
    }

    final listener = ((JSAny? _) => moved()).toJS;
    _window
      ..addEventListener('scroll', listener)
      ..addEventListener('resize', listener);
  }

  @override
  ({double top, double height, double row})? measure() {
    final list = _querySelector('[data-window="links"]');
    final row = _querySelector('[data-window="links"] li');
    if (list == null || row == null) return null;
    return (
      top: -list.getBoundingClientRect().top,
      height: _window.innerHeight,
      row: row.getBoundingClientRect().height,
    );
  }

  @override
  void scrollBy(double pixels) => _window.scrollBy(0, pixels);

  @override
  void afterFrame(void Function() body) =>
      _window.requestAnimationFrame(((JSAny? _) => body()).toJS);

  // A browser can refuse the storage. The list then starts at its top.
  @override
  String? stored() {
    try {
      return _window.sessionStorage.getItem(storageKey);
    } catch (_) {
      return null;
    }
  }

  @override
  void store(String? value) {
    try {
      value == null
          ? _window.sessionStorage.removeItem(storageKey)
          : _window.sessionStorage.setItem(storageKey, value);
    } catch (_) {
      // Full or refused.
    }
  }
}
