@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:test/test.dart';

void main() {
  group('M4-AC13: the server refuses a missing or short token', () {
    test('no token', () {
      expect(
        () => requireApiToken((_) => null, runMode: 'test'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('atodeApiToken'), contains('SERVERPOD_PASSWORD_')),
          ),
        ),
      );
    });

    test('a token shorter than 32 characters', () {
      final short = 'x' * 31;
      expect(
        () => requireApiToken((_) => short, runMode: 'test'),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', contains('32')),
        ),
      );
      final enough = 'x' * 32;
      expect(
        requireApiToken(
          (name) => name == apiTokenPassword ? enough : null,
          runMode: 'production',
        ),
        enough,
      );
    });
  });

  group('M4-AC13: no public token outside the test run mode', () {
    test('the committed test token works only in test mode', () {
      expect(
        requireApiToken((_) => committedTestToken, runMode: 'test'),
        committedTestToken,
      );
      for (final mode in ['development', 'staging', 'production']) {
        expect(
          () => requireApiToken((_) => committedTestToken, runMode: mode),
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

    test(
      'the development run mode has no committed token',
      () {
        expect(
          () => buildServer(['--mode', 'development']),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('SERVERPOD_PASSWORD_atodeApiToken'),
            ),
          ),
        );
      },
      skip: Platform.environment.containsKey('SERVERPOD_PASSWORD_atodeApiToken')
          ? 'SERVERPOD_PASSWORD_atodeApiToken is set in this shell'
          : null,
    );
  });
}
