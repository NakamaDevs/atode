/// GH110-AC11: the header of the popup. The E2E checks it in Chrome.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/popup_header.dart';
import 'package:jaspr/server.dart';
import 'package:test/test.dart';

import 'popup_controller_test.dart' show FakeBackend;

void main() {
  setUpAll(Jaspr.initializeApp);

  Future<String> render(PopupAccount who) async {
    final controller = PopupController(FakeBackend()..who = who);
    await controller.start();
    final response = await renderComponent(
      PopupHeader(controller),
      standalone: true,
    );
    return utf8.decode(response.body);
  }

  test('GH110-AC11: a signed-in popup has the name, "Options", and '
      '"Sign out"', () async {
    final html = await render((signedIn: true, name: 'Ada'));
    final name = html.indexOf('Ada');
    expect(name, isNonNegative);
    expect(html.indexOf('data-action="open-options"'), greaterThan(name));
    expect(html.indexOf('data-action="sign-out"'), greaterThan(name));
  });

  test('GH110-AC11: a pasted token has "Sign out" too', () async {
    final html = await render((signedIn: true, name: null));
    expect(html, contains('Signed in with an API token'));
    expect(html, contains('data-action="sign-out"'));
  });

  test('GH110-AC11: without a sign-in there is "Options" and no '
      '"Sign out"', () async {
    final html = await render((signedIn: false, name: null));
    expect(html, contains('Not signed in'));
    expect(html, contains('data-action="open-options"'));
    expect(html, isNot(contains('data-action="sign-out"')));
  });
}
