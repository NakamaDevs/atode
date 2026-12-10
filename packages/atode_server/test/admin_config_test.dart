@TestOn('vm')
library;

import 'package:atode_server/src/admin/admin_config.dart';
import 'package:test/test.dart';

void main() {
  final adminOrigin = Uri.parse('https://atode-hdd.exe.xyz:8090');

  group('GH13-AC5: the admin list', () {
    test('reads ids separated by commas', () {
      expect(readAdminIds({adminIdsVariable: '1, 22 ,333'}), {1, 22, 333});
    });

    test('no value means no admin', () {
      expect(readAdminIds(const {}), isEmpty);
      expect(readAdminIds({adminIdsVariable: '  '}), isEmpty);
    });

    for (final value in ['octocat', '0', '-1', '1;2', '1,,2', '1.5']) {
      test('"$value" stops the server and names the variable', () {
        expect(
          () => readAdminIds({adminIdsVariable: value}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(adminIdsVariable),
            ),
          ),
        );
      });
    }
  });

  group('GH13-AC20: the admin sign-in settings', () {
    test('read the Atode Admin OAuth App, not the public one', () {
      final config = readAdminSignInConfig(
        (name) => {
          'githubClientId': 'public-id',
          'githubClientSecret': 'public-secret',
          'githubAdminClientId': 'admin-id',
          'githubAdminClientSecret': 'admin-secret',
        }[name],
        {adminIdsVariable: '42'},
        runMode: 'production',
        adminOrigin: adminOrigin,
      );
      expect(config.configured, isTrue);
      expect(config.clientId, 'admin-id');
      expect(config.clientSecret, 'admin-secret');
      expect(config.allowedIds, {42});
      expect(
        config.redirectUri,
        Uri.parse('https://atode-hdd.exe.xyz:8090/auth/github/callback'),
      );
      expect(config.webBase, Uri.parse('https://github.com'));
    });

    test('are not configured before the owner writes the admin app', () {
      final config = readAdminSignInConfig(
        (name) => {
          'githubClientId': 'public-id',
          'githubClientSecret': 'public-secret',
        }[name],
        const {},
        runMode: 'production',
        adminOrigin: adminOrigin,
      );
      expect(config.configured, isFalse);
    });

    test('take the stub GitHub only in test and development', () {
      const stub = {'ATODE_GITHUB_WEB_URL': 'http://127.0.0.1:9'};
      String? none(String _) => null;
      expect(
        () => readAdminSignInConfig(
          none,
          stub,
          runMode: 'production',
          adminOrigin: adminOrigin,
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        readAdminSignInConfig(
          none,
          stub,
          runMode: 'test',
          adminOrigin: adminOrigin,
        ).webBase,
        Uri.parse('http://127.0.0.1:9'),
      );
    });
  });
}
