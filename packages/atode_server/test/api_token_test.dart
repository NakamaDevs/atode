@TestOn('vm')
library;

import 'package:atode_server/src/auth/api_token.dart';
import 'package:test/test.dart';

void main() {
  group('M4-AC13: the server refuses a missing or short token', () {
    test('no token', () {
      expect(
        () => requireApiToken((_) => null),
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
        () => requireApiToken((_) => short),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', contains('32')),
        ),
      );
      final enough = 'x' * 32;
      expect(
        requireApiToken((name) => name == apiTokenPassword ? enough : null),
        enough,
      );
    });
  });
}
