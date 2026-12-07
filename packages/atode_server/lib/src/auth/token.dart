import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// The prefix of every Atode API token. A gitleaks rule matches it.
const tokenPrefix = 'atode_';

/// The number of random bytes in a token.
const tokenBytes = 32;

final _tokenFormat = RegExp(r'^atode_[A-Za-z0-9_-]{43}$');

/// Returns a new token: [tokenPrefix] plus 43 base64url characters that
/// encode [tokenBytes] bytes from [random], a secure generator by default.
///
/// Show the token once and store only [hashToken] of it.
String generateToken({Random? random}) {
  final source = random ?? Random.secure();
  final bytes = [for (var i = 0; i < tokenBytes; i++) source.nextInt(256)];
  return '$tokenPrefix${base64Url.encode(bytes).replaceAll('=', '')}';
}

/// The value the server stores for [token]: the hex SHA-256 of the whole
/// token.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

/// Whether [value] has the token format. It says nothing about whether the
/// token is valid.
bool looksLikeToken(String value) => _tokenFormat.hasMatch(value);
