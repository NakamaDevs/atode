/// GH-131: a local build and a release ZIP look different.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/options_view.dart';
import 'package:atode_chrome_extension/src/popup_view.dart';
import 'package:atode_local/atode_local.dart';
import 'package:jaspr/server.dart';
import 'package:test/test.dart';

import 'popup_controller_test.dart' show FakeBackend;

/// Never answers: the server rendering cannot show a later change.
final class _Popup extends FakeBackend {
  @override
  Future<PopupAccount> account() => Completer<PopupAccount>().future;

  @override
  Future<ToolbarTab?> toolbarTab() => Completer<ToolbarTab?>().future;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) =>
      Completer<Map<String, Object?>>().future;
}

final class _Options implements OptionsBackend {
  @override
  Future<SyncSettings?> settings() async => null;

  @override
  Future<({String name, String label})?> account() async => null;

  @override
  String get redirectUri => 'https://x.chromiumapp.org/oauth';

  @override
  String get deviceLabel => 'Chrome on macOS';

  @override
  Future<String?> launchSignIn(String url) async => null;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async =>
      const {};
}

ExtensionIdentity identity(String name, String title) =>
    ExtensionIdentity.fromManifest({
      'name': name,
      'action': {'default_title': title},
    });

void main() {
  setUpAll(Jaspr.initializeApp);

  final store = identity('Atode', 'Atode');
  final dev = identity('Atode Dev', 'Atode Dev');

  Future<String> render(Component view) async =>
      utf8.decode((await renderComponent(view, standalone: true)).body);

  final pages = <String, Component Function(ExtensionIdentity)>{
    'popup': (identity) =>
        PopupView(PopupController(_Popup()), identity: identity),
    'options page': (identity) =>
        OptionsView(OptionsController(_Options()), identity: identity),
  };
  for (final MapEntry(key: name, value: page) in pages.entries) {
    test('GH131-AC6: the $name of a dev build has "Dev" in the '
        'heading', () async {
      final html = await render(page(dev));
      final heading = RegExp('<h1>.*?</h1>', dotAll: true).stringMatch(html);
      expect(heading, contains('Atode'));
      expect(heading, matches(RegExp(r'data-test="dev"[^>]*>\s*Dev\s*<')));
    });

    test('GH131-AC6: the $name of a Store build has no "Dev"', () async {
      final html = await render(page(store));
      expect(html, contains('Atode'));
      expect(html, isNot(contains('Dev')));
      expect(html, isNot(contains('data-test="dev"')));
    });
  }

  test('GH131-AC3, AC4: the tooltip is the title of the manifest, also after '
      'a warning', () {
    expect(store.tooltip(null), 'Atode');
    expect(dev.tooltip(null), 'Atode Dev');
    expect(store.tooltip('No network.'), 'Atode: No network.');
    expect(dev.tooltip('No network.'), 'Atode Dev: No network.');
  });
}
