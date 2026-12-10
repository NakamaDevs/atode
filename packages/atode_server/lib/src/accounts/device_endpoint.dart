import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';
import '../guard/guard_middleware.dart';
import 'device_sessions.dart';

/// The calls that give a device its token pair (GH-54).
///
/// The token is a parameter in the body of the POST, never in the URL, and
/// not in the `Authorization` header: a refresh token is not a bearer
/// token. So each call passes the M9 failure limit here (GH54-AC9).
class DeviceEndpoint extends Endpoint {
  /// The token in the call decides.
  @override
  bool get requireLogin => false;

  /// Trades the `atode_` token [token] of a client for its first pair, one
  /// time. The `atode_` token stops working.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it, and
  /// [TokenNotTraded] for the server's own token, which the client keeps.
  Future<DeviceTokens> start(Session session, String token) =>
      _guarded(token, () async {
        final result = await DeviceSessions(session).start(token);
        if (result.keep) {
          throw TokenNotTraded(
            message: 'This token is not traded. Send it as it is.',
          );
        }
        return result.tokens;
      });

  /// Trades the refresh token [token] for the next pair. The pair before
  /// stops working. A refresh token works one time: a second use signs the
  /// device out.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it.
  Future<DeviceTokens> refresh(Session session, String token) =>
      _guarded(token, () => DeviceSessions(session).refresh(token));
}

Future<DeviceTokens> _guarded(
  String token,
  Future<IssuedTokens?> Function() trade,
) async {
  final guard = currentGuard();
  final request = currentGuardRequest();
  final ticket = guard == null || request == null
      ? null
      : guard.beginAuth(request, token);
  if (guard != null && request != null && ticket == null) throw _refused();
  final IssuedTokens? tokens;
  try {
    tokens = await trade();
  } on TokenNotTraded {
    // A good token: not a failure of the client IP.
    if (ticket != null) guard!.endAuth(ticket, authenticated: true);
    rethrow;
  } catch (_) {
    if (ticket != null) guard!.abortAuth(ticket);
    rethrow;
  }
  if (ticket != null) guard!.endAuth(ticket, authenticated: tokens != null);
  if (tokens == null) throw _refused();
  return DeviceTokens(
    accessToken: tokens.accessToken,
    refreshToken: tokens.refreshToken,
    accessSeconds: accessLifetime.inSeconds,
  );
}

NotAuthorizedException _refused() =>
    NotAuthorizedException(reason: AuthenticationFailureReason.unauthenticated);
