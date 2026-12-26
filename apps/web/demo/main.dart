/// The offline demo of the web app (GH-147): the real views on sample data
/// in this browser. `mise run web:demo` compiles it. It has no client for a
/// server, no sign-in and no account actions.
library;

import 'package:atode_web/src/address.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/app_view.dart';
import 'package:atode_web/src/browser_navigation.dart';
import 'package:atode_web/src/browser_viewport.dart';
import 'package:atode_web/src/demo/demo_parts.dart';
import 'package:atode_web/src/demo/demo_store.dart';
import 'package:jaspr/client.dart';
import 'package:web/web.dart' as web;

final class _BrowserStorage implements DemoStorage {
  static const _key = 'atode.demo.v1';

  @override
  String? read() => web.window.localStorage.getItem(_key);

  @override
  void write(String text) => web.window.localStorage.setItem(_key, text);
}

void main() {
  final location = web.window.location;
  final base = baseOf(location.pathname);
  // One address for the page, also when a link names index.html.
  if (location.pathname != base) {
    web.window.history.replaceState(
      null,
      '',
      '$base${location.search}${location.hash}',
    );
  }
  final api = DemoAccountApi(_BrowserStorage());
  final navigation = BrowserNavigation();
  final controller = AppController(
    api,
    viewport: BrowserViewport(),
    go: navigation.replace,
    push: navigation.push,
    returnSearch: navigation.returnSearch,
    base: base,
  );
  navigation.listen(controller);
  runApp(
    AppView(
      controller,
      navigation,
      fragment: location.hash,
      search: location.search,
      demo: demoParts(controller, api),
    ),
    attachTo: '#app',
  );
}
