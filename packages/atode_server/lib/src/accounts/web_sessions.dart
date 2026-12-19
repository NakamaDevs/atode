import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import 'device_sessions.dart' show idleLimit, isIdle;

/// How long an admin session lasts after sign-in (#13). A use does not
/// move it (GH54-AC23).
const sessionLifetime = Duration(days: 7);

/// How long a web app session lasts after its last use (GH54-AC20), and
/// the `Max-Age` of its cookie.
const sessionIdleLimit = idleLimit;

/// How far `lastUsedAt` of a web session may lag behind the real last use
/// (GH54-AC19). The cookie goes out again as often.
const sessionTouchInterval = Duration(days: 1);

/// How long after a sign-in a session can delete its account (GH105-AC6).
/// A use of the session does not move it.
const freshSignInLimit = Duration(minutes: 10);

/// Whether [row] began at most [freshSignInLimit] before [now].
bool isFreshSignIn(WebSessionRow row, {DateTime? now}) =>
    (now ?? DateTime.now().toUtc()).difference(row.createdAt) <=
    freshSignInLimit;

const _renewalKey = #atodeSessionRenewal;

/// Notes, for one request, that the web session's last use moved, so the
/// answer must set the cookie again (GH54-AC21).
final class SessionRenewal {
  /// True after the session of this request moved its last use.
  bool renewed = false;
}

/// Runs [body] with a [SessionRenewal] that [WebSessions.find] marks.
Future<T> trackSessionRenewal<T>(
  SessionRenewal renewal,
  Future<T> Function() body,
) => runZoned(body, zoneValues: {_renewalKey: renewal});

/// Web app sessions. Only the SHA-256 of the cookie value is stored (M8).
///
/// A [scope] keeps two kinds of session apart in one table. The admin site
/// (#13) uses `admin`: its rows hold the hash of `admin:<value>`, so a
/// public session value never opens the admin site, and the reverse
/// (GH13-AC6). The public web app has the empty scope, whose hash is the
/// plain value's, as before.
///
/// A row has no expiry time (GH-54). A public session is valid while its
/// last use is inside [sessionIdleLimit]. An admin session is valid for
/// [sessionLifetime] after its creation.
class WebSessions {
  WebSessions(this._session, {Random? random, this.scope = ''})
    : _random = random ?? Random.secure();

  final Session _session;
  final Random _random;
  final String scope;

  /// Whether a use moves the end of the session. Only the public web app's
  /// sessions slide.
  bool get slides => scope.isEmpty;

  String _hash(String value) =>
      hashToken(scope.isEmpty ? value : '$scope:$value');

  /// Starts a session for [accountId] and returns the cookie value: 32
  /// random bytes as 43 base64url characters.
  Future<String> create(UuidValue accountId, {DateTime? now}) async {
    final value = base64Url
        .encode([for (var i = 0; i < 32; i++) _random.nextInt(256)])
        .replaceAll('=', '');
    await WebSessionRow.db.insertRow(
      _session,
      WebSessionRow(
        sessionHash: _hash(value),
        accountId: accountId,
        createdAt: now ?? DateTime.now().toUtc(),
      ),
    );
    return value;
  }

  /// Returns the session of the cookie [value], or null when it is unknown
  /// or ended.
  ///
  /// A public session records the use, at most once each
  /// [sessionTouchInterval], and then marks the [SessionRenewal] of the
  /// request.
  Future<WebSessionRow?> find(String value, {DateTime? now}) async {
    final row = await WebSessionRow.db.findFirstRow(
      _session,
      where: (t) => t.sessionHash.equals(_hash(value)),
    );
    if (row == null) return null;
    final time = now ?? DateTime.now().toUtc();
    if (!slides) {
      return time.difference(row.createdAt) >= sessionLifetime ? null : row;
    }
    final last = row.lastUsedAt ?? row.createdAt;
    if (isIdle(last, time)) return null;
    if (time.difference(last) < sessionTouchInterval) return row;
    final moved = await WebSessionRow.db.updateRow(
      _session,
      row.copyWith(lastUsedAt: time),
      columns: (t) => [t.lastUsedAt],
    );
    (Zone.current[_renewalKey] as SessionRenewal?)?.renewed = true;
    return moved;
  }

  /// Ends the session of the cookie [value].
  Future<void> delete(String value) async {
    await WebSessionRow.db.deleteWhere(
      _session,
      where: (t) => t.sessionHash.equals(_hash(value)),
    );
  }
}
