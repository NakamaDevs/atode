import 'dart:convert';
import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';

/// How long a web app session lasts.
const sessionLifetime = Duration(days: 7);

/// Web app sessions. Only the SHA-256 of the cookie value is stored (M8).
///
/// A [scope] keeps two kinds of session apart in one table. The admin site
/// (#13) uses `admin`: its rows hold the hash of `admin:<value>`, so a
/// public session value never opens the admin site, and the reverse
/// (GH13-AC6). The public web app has the empty scope, whose hash is the
/// plain value's, as before.
class WebSessions {
  WebSessions(this._session, {Random? random, this.scope = ''})
    : _random = random ?? Random.secure();

  final Session _session;
  final Random _random;
  final String scope;

  String _hash(String value) =>
      hashToken(scope.isEmpty ? value : '$scope:$value');

  /// Starts a session for [accountId] and returns the cookie value: 32
  /// random bytes as 43 base64url characters.
  Future<String> create(UuidValue accountId, {DateTime? now}) async {
    final value = base64Url
        .encode([for (var i = 0; i < 32; i++) _random.nextInt(256)])
        .replaceAll('=', '');
    final start = now ?? DateTime.now().toUtc();
    // Expired sessions are never used again. Remove them here, so the
    // table does not grow with each sign-in.
    await WebSessionRow.db.deleteWhere(
      _session,
      where: (t) => t.expiresAt <= start,
    );
    await WebSessionRow.db.insertRow(
      _session,
      WebSessionRow(
        sessionHash: _hash(value),
        accountId: accountId,
        createdAt: start,
        expiresAt: start.add(sessionLifetime),
      ),
    );
    return value;
  }

  /// Returns the session of the cookie [value], or null when it is unknown
  /// or expired.
  Future<WebSessionRow?> find(String value, {DateTime? now}) async {
    final row = await WebSessionRow.db.findFirstRow(
      _session,
      where: (t) => t.sessionHash.equals(_hash(value)),
    );
    if (row == null) return null;
    if (!row.expiresAt.isAfter(now ?? DateTime.now().toUtc())) return null;
    return row;
  }

  /// Ends the session of the cookie [value].
  Future<void> delete(String value) async {
    await WebSessionRow.db.deleteWhere(
      _session,
      where: (t) => t.sessionHash.equals(_hash(value)),
    );
  }
}
