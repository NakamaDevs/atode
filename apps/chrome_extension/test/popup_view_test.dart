/// The popup as HTML: the header (GH110-AC11) and "Save this page"
/// (GH-101). The E2E checks them in Chrome.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/popup_header.dart';
import 'package:atode_chrome_extension/src/popup_view.dart';
import 'package:atode_chrome_extension/src/save_page_button.dart';
import 'package:atode_chrome_extension/src/search_form.dart';
import 'package:atode_chrome_extension/src/sessions_view.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:jaspr/server.dart';
import 'package:test/test.dart';

import 'popup_controller_test.dart' show FakeBackend;
import 'support.dart';

const release = ExtensionIdentity(name: 'Atode', title: 'Atode');
const dev = ExtensionIdentity(name: 'Atode Dev', title: 'Atode Dev');

/// The opening tag that has [attribute].
String tagOf(String html, String attribute) {
  final at = html.indexOf(attribute);
  expect(at, isNonNegative, reason: attribute);
  return html.substring(html.lastIndexOf('<', at), html.indexOf('>', at) + 1);
}

void main() {
  setUpAll(Jaspr.initializeApp);

  Future<String> render(PopupAccount who) async {
    final controller = PopupController(FakeBackend()..who = who);
    await controller.start();
    final response = await renderComponent(
      PopupHeader(
        controller,
        SessionsController(FakeBackend()),
        identity: release,
      ),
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

  /// The whole popup, with the state that [controller] has now.
  Future<String> popup(
    PopupController controller, {
    ExtensionIdentity identity = release,
  }) async => utf8.decode(
    (await renderComponent(
      PopupView(controller, identity: identity),
      standalone: true,
    )).body,
  );

  group('GH134-AC1: the destinations', () {
    const actions = ['links', 'sessions', 'open-options'];

    test('are Saved links, Sessions, and Settings, in this order', () async {
      final controller = PopupController(FakeBackend(tab: page));
      await controller.start();
      final html = await popup(controller);
      final nav = html.substring(html.indexOf('<nav'), html.indexOf('</nav>'));
      expect(tagOf(html, '<nav'), contains('aria-label="Main"'));
      final places = [
        for (final action in actions) nav.indexOf('data-action="$action"'),
      ];
      expect(places, everyElement(isNonNegative));
      expect(places, [...places]..sort());
      expect(
        RegExp('Saved links|Sessions|Settings')
            .allMatches(nav)
            .map((match) => match[0]),
        ['Saved links', 'Sessions', 'Settings'],
      );
      expect('<svg'.allMatches(nav), hasLength(3));
    });

    for (final (shown, current) in [
      (PopupPage.links, 'links'),
      (PopupPage.sessions, 'sessions'),
    ]) {
      test('${shown.name}: one is current, and the save actions and the '
          'search stay', () async {
        final controller = PopupController(FakeBackend(tab: page));
        await controller.start();
        controller.show(shown);
        final html = await popup(controller);
        expect('aria-current'.allMatches(html), hasLength(1));
        expect(
          tagOf(html, 'data-action="$current"'),
          contains('aria-current="page"'),
        );
        for (final action in [
          'save-page',
          'save-tabs',
          'search',
          'open-atode',
        ]) {
          expect(html, contains('data-action="$action"'), reason: action);
        }
        expect(html, contains('data-test="session-name"'));
        expect(html, matches(RegExp('<h2[^>]*>\\s*${shown.label}')));
      });
    }

    test('the save part has no account control', () async {
      final controller = PopupController(FakeBackend(tab: page));
      await controller.start();
      final html = await popup(controller);
      final content = html.substring(html.indexOf('<main'));
      expect(content, contains('data-action="save-page"'));
      expect(content, isNot(contains('sign-out')));
      expect(content, isNot(contains('data-test="account"')));
    });
  });

  test('GH131-AC6: the popup has "Dev" in a local build only', () async {
    final controller = PopupController(FakeBackend());
    await controller.start();
    expect(await popup(controller, identity: dev), contains('data-test="dev"'));
    expect(await popup(controller), isNot(contains('data-test="dev"')));
  });

  test('a row has a site marker, the state, and the first session', () async {
    final link = state('a').link
        .copyWith(tags: const ['keep', 'session:Field notes', 'session:Work']);
    final backend = FakeBackend()
      ..states = [
        LinkState.created(link),
        LinkState.created(state('b').link.markRead(later)),
      ];
    final controller = PopupController(backend);
    await controller.start();
    final html = await popup(controller);
    final rows = html.split('data-test="link-row"').skip(1).toList();
    expect(rows, hasLength(2));
    expect(rows.first, contains('site-mark'));
    expect(rows.first, contains('Unread'));
    expect(rows.first, contains('Field notes'));
    expect(rows.first, contains('+1'));
    expect(rows.first, isNot(contains('keep')));
    expect(tagOf(rows.first, 'data-action="read"'), contains('Mark read'));
    expect(tagOf(rows.first, 'data-action="archive"'), contains('Archive'));
    expect(rows.last, contains('Read'));
    expect(rows.last, isNot(contains('membership')));
    expect(tagOf(rows.last, 'data-action="unread"'), contains('Mark unread'));
  });

  test('GH134-AC3: Sessions lists each session, and a failed read has "Try '
      'again"', () async {
    Future<String> list(SessionsController controller) async => utf8.decode(
      (await renderComponent(SessionsView(controller), standalone: true)).body,
    );
    final backend = _SessionsBackend();
    final controller = SessionsController(backend);
    await controller.load();
    final html = await list(controller);
    expect(html, contains('Field notes'));
    expect(html, contains('Open 1 tab'));
    expect(html, contains('Open 4 tabs'));
    expect(html, isNot(contains('retry-sessions')));

    backend.listError = 'gone';
    final failed = SessionsController(backend);
    await failed.load();
    expect(await list(failed), contains('data-action="retry-sessions"'));
  });

  test('GH134-AC4: a control that waits keeps the focus: it has no '
      '"disabled"', () async {
    final controller = PopupController(FakeBackend(tab: page));
    await controller.start();
    final saved = controller.savePage();
    final tag = tagOf(await saveButton(controller), 'data-action="save-page"');
    expect(tag, contains('aria-disabled="true"'));
    expect(tag, isNot(contains(' disabled')));
    await saved;
  });
}

final class _SessionsBackend extends FakeBackend {
  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async => {
    'sessions': [
      {'tag': 'session:Field notes', 'count': 4},
      {'tag': 'session:Work', 'count': 1},
    ],
    'complete': true,
    'error': listError,
  };
}
