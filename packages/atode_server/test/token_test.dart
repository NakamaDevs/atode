@TestOn('vm')
library;

import 'dart:convert';
import 'dart:math';

import 'package:atode_server/src/auth/token.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  group('M8-AC2: tokens', () {
    test('a token is atode_ plus 43 base64url characters', () {
      final token = generateToken();
      expect(token, matches(RegExp(r'^atode_[A-Za-z0-9_-]{43}$')));
    });

    test('the 43 characters encode 32 bytes from the given generator', () {
      final token = generateToken(random: _CountingRandom());
      final body = base64Url.decode('${token.substring(6)}=');
      expect(body, [for (var i = 0; i < 32; i++) i]);
    });

    test('two tokens differ', () {
      final tokens = {for (var i = 0; i < 100; i++) generateToken()};
      expect(tokens, hasLength(100));
    });

    test('the stored value is the SHA-256 of the whole token', () {
      final token = generateToken();
      final hash = hashToken(token);
      expect(hash, sha256.convert(utf8.encode(token)).toString());
      expect(hash, isNot(contains(token.substring(6))));
      expect(hash, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('looksLikeToken accepts only the token format', () {
      expect(looksLikeToken(generateToken()), isTrue);
      expect(looksLikeToken('atode_short'), isFalse);
      expect(looksLikeToken('x' * 64), isFalse);
      expect(looksLikeToken('atode_${'!' * 43}'), isFalse);
    });
  });
}

/// Returns 0, 1, 2, ... so a test can check which bytes became the token.
final class _CountingRandom implements Random {
  var _next = 0;

  @override
  int nextInt(int max) => _next++ % max;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}
