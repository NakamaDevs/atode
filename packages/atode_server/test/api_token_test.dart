@TestOn('vm')
library;

import 'package:atode_server/src/accounts/bootstrap.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:test/test.dart';

void main() {
  group('M8-AC18: the legacy token is optional', () {
    test('no token reads as null', () {
      expect(readLegacyToken((_) => null, runMode: 'production'), isNull);
      expect(readLegacyToken((_) => '', runMode: 'production'), isNull);
    });

    test('no token needs no owner', () {
      expect(
        readOwner(const {}, legacyToken: null, runMode: 'production'),
        isNull,
      );
    });

    test('a token without a valid owner is refused', () {
      for (final environment in [
        const <String, String>{},
        const {'ATODE_OWNER_GITHUB_ID': '303818'},
        const {'ATODE_OWNER_GITHUB_LOGIN': 'owner'},
        const {
          'ATODE_OWNER_GITHUB_ID': 'owner',
          'ATODE_OWNER_GITHUB_LOGIN': 'owner',
        },
        const {
          'ATODE_OWNER_GITHUB_ID': '0',
          'ATODE_OWNER_GITHUB_LOGIN': 'owner',
        },
      ]) {
        expect(
          () => readOwner(
            environment,
            legacyToken: 'x' * 64,
            runMode: 'production',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('ATODE_OWNER_GITHUB_ID'),
            ),
          ),
          reason: '$environment',
        );
      }
    });

    test('a token with the owner reads the owner', () {
      final owner = readOwner(
        const {
          'ATODE_OWNER_GITHUB_ID': '303818',
          'ATODE_OWNER_GITHUB_LOGIN': 'owner',
        },
        legacyToken: 'x' * 64,
        runMode: 'production',
      );
      expect(owner?.githubUserId, 303818);
      expect(owner?.githubLogin, 'owner');
    });

    test('only the test run mode falls back on the test owner', () {
      expect(
        readOwner(const {}, legacyToken: committedTestToken, runMode: 'test'),
        same(testOwner),
      );
    });
  });

  group('M4-AC13: a legacy token must be usable', () {
    test('a token shorter than 32 characters', () {
      final short = 'x' * 31;
      expect(
        () => readLegacyToken((_) => short, runMode: 'test'),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', contains('32')),
        ),
      );
      final enough = 'x' * 32;
      expect(
        readLegacyToken(
          (name) => name == apiTokenPassword ? enough : null,
          runMode: 'production',
        ),
        enough,
      );
    });

    test('the committed test token works only in test mode', () {
      expect(
        readLegacyToken((_) => committedTestToken, runMode: 'test'),
        committedTestToken,
      );
      for (final mode in ['development', 'staging', 'production']) {
        expect(
          () => readLegacyToken((_) => committedTestToken, runMode: mode),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('test token'),
            ),
          ),
          reason: mode,
        );
      }
    });
  });
}
