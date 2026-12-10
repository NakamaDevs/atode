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
///
/// It never starts with [accessTokenPrefix] or [refreshTokenPrefix]
/// (GH-54): about 1 of 131072 random tokens would.
String generateToken({Random? random}) {
  while (true) {
    final token = '$tokenPrefix${_secret(random)}';
    if (token.startsWith(accessTokenPrefix) ||
        token.startsWith(refreshTokenPrefix)) {
      continue;
    }
    return token;
  }
}

/// The value the server stores for [token]: the hex SHA-256 of the whole
/// token.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

/// Whether [value] has the token format. It says nothing about whether the
/// token is valid.
bool looksLikeToken(String value) => _tokenFormat.hasMatch(value);

/// The prefix of an access token of a device session (GH-54).
const accessTokenPrefix = 'atode_at_';

/// The prefix of a refresh token of a device session (GH-54).
const refreshTokenPrefix = 'atode_rt_';

final _accessFormat = RegExp(r'^atode_at_[A-Za-z0-9_-]{43}$');
final _refreshFormat = RegExp(r'^atode_rt_([0-9a-f]{32})[A-Za-z0-9_-]{43}$');

String _secret(Random? random) {
  final source = random ?? Random.secure();
  final bytes = [for (var i = 0; i < tokenBytes; i++) source.nextInt(256)];
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Returns a new access token: [accessTokenPrefix] plus 43 base64url
/// characters from [random], a secure generator by default.
String generateAccessToken({Random? random}) =>
    '$accessTokenPrefix${_secret(random)}';

/// Returns a new refresh token of the device session [sessionId], a UUID:
/// [refreshTokenPrefix], the 32 hexadecimal characters of the id, and 43
/// base64url characters from [random], a secure generator by default.
///
/// The id lets the server find the session of a refresh token that is no
/// longer the current one (reuse detection).
String generateRefreshToken(String sessionId, {Random? random}) =>
    '$refreshTokenPrefix${sessionId.replaceAll('-', '')}${_secret(random)}';

/// Whether [value] has the format of an access token.
bool looksLikeAccessToken(String value) => _accessFormat.hasMatch(value);

/// The device session id in the refresh token [value], as a UUID with
/// hyphens, or null when [value] does not have the format of a refresh
/// token.
String? refreshTokenSessionId(String value) {
  final hex = _refreshFormat.firstMatch(value)?.group(1);
  if (hex == null) return null;
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
