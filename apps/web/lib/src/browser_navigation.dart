/// Browser history for the signed-in web app. Account actions and drafts
/// never enter the history state or the presentation preference.
library;

import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'app_controller.dart';
import 'browser_viewport.dart';

const _entriesStorage = 'atode.navigation.entries.v1';
const _layoutStorage = 'atode.navigation.v1';

void afterPaint(void Function() work) =>
    web.window.requestAnimationFrame(((num _) => work()).toJS);

web.HTMLElement? element(String id) =>
    web.document.getElementById(id) as web.HTMLElement?;

void focusElement(String id, {bool stay = true}) {
  var node = element(id);
  if (node == null || node.getClientRects().length == 0) {
    node = element('heading');
  }
  node?.focus(web.FocusOptions(preventScroll: stay));
}

/// A browser can refuse access to both storage areas. Keep the current
/// layout and Back/Forward positions in memory in that case.
final class BrowserNavigation {
  late final AppController _app;
  final _window = web.window;
  final _history = web.window.history;
  late final _media = _window.matchMedia(
    '(width < ${_window.getComputedStyle(web.document.documentElement!).getPropertyValue('--nav-wide').trim()})',
  );
  bool get narrow => _media.matches;
  String wide = 'tabs';
  String get layout => narrow ? 'drawer' : wide;
  String get _address => _window.location.href;
  String _last = '';
  String _owner = '';
  String _id = '';
  int _revision = 0;
  bool _restore = false;
  bool _leaving = false;
  final _places = <String, dynamic>{};

  /// Called before an internal move, a traversal or a change of account.
  void Function()? beforeMove;
  void Function()? resized;

  void listen(AppController controller) {
    _app = controller;
    _last = _address;
    _history.scrollRestoration = 'manual';
    try {
      if (_window.localStorage.getItem(_layoutStorage) == 'sidebar') {
        wide = 'sidebar';
      }
    } catch (_) {
      // The default is always usable.
    }
    _media.addEventListener('change', ((web.Event _) => resized?.call()).toJS);
    final traversal = ((web.Event _) => _traverse()).toJS;
    _window
      ..addEventListener('popstate', traversal)
      ..addEventListener('hashchange', traversal)
      ..addEventListener(
        'pagehide',
        ((web.PageTransitionEvent event) {
          if (!_leaving) _capture(save: true);
          // A cached page must recheck the session before showing its contents.
          if (event.persisted) element('app')?.setAttribute('hidden', '');
        }).toJS,
      )
      ..addEventListener(
        'pageshow',
        ((web.PageTransitionEvent event) {
          if (event.persisted) _window.location.reload();
        }).toJS,
      );
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        if (web.document.visibilityState == 'visible' &&
            !_app.busy &&
            _app.phase == Phase.signedIn &&
            element('app')?.hasAttribute('hidden') != true) {
          _app.sessions.refresh();
        }
      }).toJS,
    );
  }

  void choose(String value) {
    if (value != 'tabs' && value != 'sidebar') return;
    wide = value;
    try {
      _window.localStorage.setItem(_layoutStorage, value);
    } catch (_) {
      // A disabled storage area must not prevent changing the layout.
    }
  }

  static void clearPrivateState() {
    BrowserViewport().store(null);
    try {
      web.window.sessionStorage.removeItem(_entriesStorage);
    } catch (_) {
      // Private browsing.
    }
  }

  void forget() {
    _leaving = true;
    _revision++;
    _places.clear();
    _id = _owner = '';
    clearPrivateState();
  }

  // The History API sees only an opaque identifier. The small, bounded map
  // is per tab and uses the same account check as atode.list.v1.
  String? returnSearch(String owner) {
    if (owner != _owner) {
      _leaving = false;
      _places.clear();
      _owner = owner;
      try {
        final value = jsonDecode(
          _window.sessionStorage.getItem(_entriesStorage) ?? 'null',
        );
        if (value
            case {
              'login': final String login,
              'places': final Map<String, dynamic> places,
            }
            when login == owner) {
          _places.addAll(places);
        } else if (value != null) {
          clearPrivateState();
        }
      } catch (_) {
        // No saved page to restore.
      }
    }
    final state = _history.state;
    _id = state != null && state.isA<JSString>()
        ? (state as JSString).toDart
        : '';
    if (!_places.containsKey(_id)) _newEntry();
    _restore = _places.containsKey(_id);
    return switch (_places[_id]) {
      {'query': final String query} => query,
      _ => null,
    };
  }

  void _newEntry({String? push}) {
    _id = 'atode-${DateTime.now().microsecondsSinceEpoch}-${++_revision}';
    if (push == null) {
      _history.replaceState(_id.toJS, '');
    } else {
      _history.pushState(_id.toJS, '', push);
    }
  }

  void _capture({bool save = false}) {
    if (_id.isEmpty || _app.phase != Phase.signedIn || _leaving) return;
    _app.keepPlace();
    final focused = web.document.activeElement;
    final inDrawer = focused?.closest('#drawer') != null;
    _places.remove(_id);
    _places[_id] = {
      'query': _app.linksAddress.substring(1),
      'focus': inDrawer ? 'menu-trigger' : focused?.id ?? '',
      'y': _window.scrollY,
    };
    if (_places.length > 40) _places.remove(_places.keys.first);
    // In-document navigation needs no writes to browser storage.
    // A real page departure is the only time another document needs the map.
    if (!save) return;
    try {
      _window.sessionStorage.setItem(
        _entriesStorage,
        jsonEncode({'login': _owner, 'places': _places}),
      );
    } catch (_) {
      // Full or unavailable.
    }
  }

  void push(String address) {
    if (_window.location.pathname +
            _window.location.search +
            _window.location.hash !=
        address) {
      _capture();
      _newEntry(push: address);
    }
    beforeMove?.call();
    _last = _address;
    _restore = true;
  }

  void replace(String address) {
    // Invite codes, recovery fragments and sign-in callbacks are consumed
    // before an entry is assigned. Session repairs retain the same entry.
    _history.replaceState(_id.isEmpty ? null : _id.toJS, '', address);
    _last = _address;
    if (_app.phase == Phase.signedIn) {
      _places.remove(_id);
      _restore = true;
    }
  }

  void _traverse() {
    if (_last == _address || _window.location.pathname != '/') return;
    _last = _address;
    _revision++;
    _capture();
    beforeMove?.call();
    if (_app.phase == Phase.signedIn) returnSearch(_app.login);
    _restore = true;
    _app.showAddress(_window.location.search, _window.location.hash);
  }

  /// The controller schedules its virtual list measurement after this frame.
  void rendered() {
    if (_app.phase == Phase.signedOut) {
      forget();
      return;
    }
    if (_app.phase != Phase.signedIn || _app.busy || !_restore) return;
    _restore = false;
    final ticket = ++_revision;
    final place = _places[_id];
    final y = switch (place) {
      {'y': final num y} => y,
      _ => 0,
    };
    var focus = switch (place) {
      {'focus': final String id} when id.isNotEmpty => id,
      _ => 'heading',
    };
    afterPaint(() {
      if (ticket != _revision) return;
      _window.scrollTo(0.toJS, y);
      if (narrow && focus.startsWith('nav-')) focus = 'menu-trigger';
      if (!narrow && focus == 'menu-trigger') {
        focus = 'nav-${_app.destination.name}';
      }
      focusElement(focus);
    });
  }
}
