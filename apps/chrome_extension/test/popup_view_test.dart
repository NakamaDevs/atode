/// The popup as HTML: the header (GH110-AC11) and "Save this page"
/// (GH-101). The E2E checks them in Chrome.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/popup_header.dart';
import 'package:atode_chrome_extension/src/save_page_button.dart';
import 'package:atode_chrome_extension/src/search_form.dart';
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

  Future<String> saveButton(PopupController controller) async => utf8.decode(
    (await renderComponent(SavePageButton(controller), standalone: true)).body,
  );

  const ToolbarTab page = (id: 1, url: 'https://example.com/', title: 'A');

  test('GH101-AC1, AC4: "Save this page" shows only with a tab', () async {
    final withTab = PopupController(FakeBackend(tab: page));
    await withTab.start();
    final html = await saveButton(withTab);
    expect(html, contains('data-action="save-page"'));
    expect(html, contains('Save this page'));
    expect(html, isNot(contains('disabled')));

    final asPage = PopupController(FakeBackend());
    await asPage.start();
    expect(await saveButton(asPage), isNot(contains('save-page')));
  });

  test('GH101-AC3: the button is disabled during a save', () async {
    final controller = PopupController(FakeBackend(tab: page));
    await controller.start();
    final saved = controller.savePage();
    expect(await saveButton(controller), contains('disabled'));
    await saved;
    expect(await saveButton(controller), isNot(contains('disabled')));
  });

  test('GH103-AC1: the search form has a field and a "Search" button that '
      'submits it', () async {
    final response = await renderComponent(
      SearchForm(PopupController(FakeBackend())),
      standalone: true,
    );
    final html = utf8.decode(response.body);
    expect(html, contains('data-test="search-form"'));
    expect(html, contains('aria-label="Search your links"'));
    expect(
      html,
      matches(RegExp('<button[^>]*type="submit"[^>]*>\\s*Search\\s*</button>')),
    );
  });
}
