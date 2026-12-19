import 'package:atode_server/src/handoff/sign_in_pages.dart';
import 'package:atode_server/src/web/web_files.dart';
import 'package:test/test.dart';

void main() {
  test('GH65-AC6 a sign-in page links the theme before its own style', () {
    final page = signInPage(
      client: 'Chrome extension',
      label: 'Chrome on macOS',
      target: 'extension x',
    );
    final theme = page.indexOf('<link rel="stylesheet" href="/atode.css">');
    final own = page.indexOf('<link rel="stylesheet" href="/oauth/page.css">');
    expect(theme, isNonNegative);
    expect(own, greaterThan(theme));
    expect(errorPage('Gone', 'Try again.'), contains('href="/atode.css"'));
  });

  test('GH110-AC1 the passkey, GitHub, a closed section for an invite, '
      'then Deny, and no API token', () {
    final pages = [
      signInPage(client: 'Command line', label: 'x', target: 'y'),
      mcpSignInPage(name: 'x', source: 'y', target: 'z', loopback: false),
    ];
    for (final page in pages) {
      final places = [
        for (final part in [
          'id="passkey"',
          'id="github"',
          '<details id="sign-up">',
          'id="invite"',
          'id="name"',
          'id="make-passkey"',
          'id="deny"',
        ])
          page.indexOf(part),
      ];
      expect(places, everyElement(isNonNegative));
      expect(places, [...places]..sort());
      expect(page.toLowerCase(), isNot(contains('token')));
    }
  });

  test('GH65-AC6 the page style uses the theme variables', () {
    expect(signInStyle, contains('var(--primary, '));
    expect(signInStyle, isNot(contains('#1a5fb4')));
  });

  test('GH65-AC6 the buttons stay clear without the theme', () {
    // A server with no web app files serves no /atode.css.
    expect(signInStyle, contains('var(--border, currentColor)'));
    expect(signInStyle, contains('var(--primary, CanvasText)'));
    expect(signInStyle, contains('var(--primary-foreground, Canvas)'));
    expect(signInStyle, contains('text-decoration: none'));
  });

  test('GH65-AC4 the policy of the pages allows our own fonts only', () {
    expect(webContentSecurityPolicy, contains("font-src 'self';"));
    expect(webContentSecurityPolicy, contains("connect-src 'self';"));
    expect(webContentSecurityPolicy, contains("default-src 'none';"));
  });
}
