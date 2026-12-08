@TestOn('vm')
library;

import 'package:atode_server/src/auth/github_sign_in.dart';
import 'package:test/test.dart';

void main() {
  final origin = Uri.parse('https://atode.nakamadevs.com');
  String? noPasswords(String _) => null;

  group('M8-AC12: sign-in configuration', () {
    test('no client id or secret means not configured', () {
      final config = readSignInConfig(
        noPasswords,
        const {},
        runMode: 'production',
        publicOrigin: origin,
      );
      expect(config.configured, isFalse);
    });

    test('production reads the passwords and talks to github.com', () {
      final config = readSignInConfig(
        (name) =>
            {'githubClientId': 'id', 'githubClientSecret': 'secret'}[name],
        const {'ATODE_ALLOWED_GITHUB_IDS': '303818'},
        runMode: 'production',
        publicOrigin: origin,
      );
      expect(config.configured, isTrue);
      expect(config.webBase, Uri.parse('https://github.com'));
      expect(config.apiBase, Uri.parse('https://api.github.com'));
      expect(config.allowedIds, {303818});
      expect(
        config.redirectUri,
        Uri.parse('https://atode.nakamadevs.com/auth/github/callback'),
      );
    });

    test('production refuses other GitHub URLs', () {
      expect(
        () => readSignInConfig(
          noPasswords,
          const {'ATODE_GITHUB_WEB_URL': 'http://127.0.0.1:9'},
          runMode: 'production',
          publicOrigin: origin,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('development may point at a stub GitHub', () {
      final config = readSignInConfig(
        noPasswords,
        const {
          'ATODE_GITHUB_WEB_URL': 'http://127.0.0.1:9',
          'ATODE_GITHUB_API_URL': 'http://127.0.0.1:9',
        },
        runMode: 'development',
        publicOrigin: origin,
      );
      expect(config.webBase, Uri.parse('http://127.0.0.1:9'));
      expect(config.apiBase, Uri.parse('http://127.0.0.1:9'));
    });
  });
}
