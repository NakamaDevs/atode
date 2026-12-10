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

    test('a token never starts like an access or a refresh token', () {
      // The bytes 0x6a 0xdf 0xff encode "at__", and 0xae 0xdf 0xff "rt__".
      for (final first in [0x6a, 0xae]) {
        final random = _ListRandom([first, 0xdf, 0xff]);
        final token = generateToken(random: random);
        expect(token, isNot(startsWith('atode_at_')));
        expect(token, isNot(startsWith('atode_rt_')));
        expect(looksLikeToken(token), isTrue);
        expect(random.calls, 64);
      }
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

/// Returns [first], then zeros for the rest of the first token, then 1s.
final class _ListRandom implements Random {
  _ListRandom(this.first);

  final List<int> first;
  var calls = 0;

  @override
  int nextInt(int max) {
    final n = calls++;
    if (n < first.length) return first[n];
    return n < 32 ? 0 : 1;
  }

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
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
