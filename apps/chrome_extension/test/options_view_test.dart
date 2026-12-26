/// GH110-AC8: the order of the options page. The E2E checks the page in
/// Chrome.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_chrome_extension/src/options_view.dart';
import 'package:atode_local/atode_local.dart';
import 'package:jaspr/server.dart';
import 'package:test/test.dart';

final class _Backend implements OptionsBackend {
  _Backend({this.stored, this.name});

  SyncSettings? stored;
  final String? name;

  /// Answers one time. [render] loads the state before the page, and the
  /// server rendering cannot show a later change.
  @override
  Future<SyncSettings?> settings() async {
    final answer = stored;
    stored = null;
    return answer;
  }

  @override
  Future<({String name, String label})?> account() async =>
      name == null ? null : (name: name!, label: 'Chrome on macOS');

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

void main() {
  setUpAll(Jaspr.initializeApp);

  final stored = SyncSettings.parse(
    serverUrl: 'https://atode.example/',
    token: 'a-token-that-has-thirty-two-char',
  );

  Future<String> render(OptionsBackend backend) async {
    final controller = OptionsController(backend);
    await controller.start();
    final response = await renderComponent(
      OptionsView(
        controller,
        identity: const ExtensionIdentity(name: 'Atode', title: 'Atode'),
      ),
      standalone: true,
    );
    return utf8.decode(response.body);
  }

  test('GH110-AC8: "Sign in" is the first action, and the token is in a '
      'closed section below it', () async {
    final html = await render(_Backend());
    final section = html.indexOf('<details');
    expect(section, isNonNegative);
    expect(html.indexOf('data-action="sign-in"'), lessThan(section));
    expect(html.indexOf('data-test="token"'), greaterThan(section));
    expect(html.indexOf('data-action="save"'), greaterThan(section));
    expect(
      html.substring(section, html.indexOf('>', section)),
      isNot(contains(' open')),
    );
    expect(html, contains('Use an API token instead'));
    expect(html, isNot(contains('sign-out')));
  });

  test('GH110-AC8: the page does not say that links stay in this '
      'browser', () async {
    expect(await render(_Backend()), isNot(contains('links stay')));
  });

  test('GH110-AC8: a browser with a pasted token has "Sign out" '
      'outside the closed section', () async {
    final html = await render(_Backend(stored: stored));
    final signOut = html.indexOf('data-action="sign-out"');
    expect(signOut, isNonNegative);
    expect(signOut, lessThan(html.indexOf('<details')));
    expect(html, isNot(contains('Turn off sync')));
  });

  test('GH110-AC8: a signed-in browser has "Sign out" one time', () async {
    final html = await render(_Backend(stored: stored, name: 'Ada'));
    expect('data-action="sign-out"'.allMatches(html), hasLength(1));
  });

  test('GH134-AC1: the page has the name of its destination', () async {
    final html = await render(_Backend());
    expect(html, matches(RegExp(r'<h1>\s*Atode settings')));
    for (final title in ['Sync', 'Tabs']) {
      expect(html, matches(RegExp('</svg>\\s*$title\\s*</h2>')));
    }
  });
}
