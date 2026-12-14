import 'dart:async';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'client_address.dart';
import 'request_guard.dart';

const _zoneKey = #atodeGuardRequest;
const _guardKey = #atodeGuard;

/// The guard of the request that the M9 middleware is guarding now, or null
/// outside it. The `device` endpoint counts its token lookups with it
/// (GH54-AC9).
RequestGuard? currentGuard() => Zone.current[_guardKey] as RequestGuard?;

/// The request that the M9 middleware is guarding now, or null outside it.
/// The authentication handler reads it to count token lookups for the
/// client IP.
GuardRequest? currentGuardRequest() => Zone.current[_zoneKey] as GuardRequest?;

/// The token of a request as Serverpod reads it: the unwrapped
/// `Authorization` header. A header that does not unwrap counts as the
/// token itself. Serverpod 4 reads no token from the `auth` parameter of
/// the query or the body (#63), so that parameter is not a token here.
String? requestCredential(String? authorization) {
  if (authorization == null) return null;
  try {
    return unwrapAuthHeaderValue(authorization);
  } on Exception {
    return authorization;
  }
}

/// The M9 middleware: it asks [guard] about each request before Serverpod
/// sees it, and tells [guard] how the request ended.
///
/// Serverpod runs inside a zone that holds the request, so the
/// authentication handler can count its token lookup (M9-AC10). Atode has no
/// streaming endpoints, so the websocket paths answer 404: a token in a
/// websocket message would skip that count. Serverpod 4 looks up a token
/// only from the `Authorization` header of an endpoint call (#63).
///
/// Serverpod's own middleware sits outside this one and turns an unknown
/// endpoint into a 404. Here it still arrives as an exception, so the
/// middleware records it and throws it on.
Middleware requestGuard(RequestGuard guard) =>
    (next) => (request) async {
      final path = request.url.path;
      if (path == '/websocket' || path == '/v1/websocket') {
        return Response.notFound(body: Body.fromString('Not found.'));
      }
      final headers = request.headers;
      final guarded = GuardRequest(
        client: resolveClient(
          _peer(request),
          headers['x-forwarded-for'],
          guard.config.trustedProxies,
        ),
        credential: requestCredential(headers['authorization']?.firstOrNull),
        hasUserAgent: headers['user-agent']?.any((v) => v.isNotEmpty) ?? false,
      );
      final verdict = guard.check(guarded);
      if (verdict is Reject) {
        return Response(
          verdict.status,
          headers: Headers.build((h) {
            h['retry-after'] = ['${verdict.retryAfter}'];
            h['cache-control'] = ['no-store'];
          }),
          body: Body.fromString(
            verdict.status == HttpStatus.tooManyRequests
                ? 'Too many requests. Try again later.'
                : 'Blocked. Try again later.',
          ),
        );
      }
      try {
        final result = await runZoned(
          () async => await next(request),
          zoneValues: {_zoneKey: guarded, _guardKey: guard},
        );
        if (result is Response) guard.finish(guarded, result.statusCode);
        return result;
      } on EndpointNotFoundException {
        guard.finish(guarded, HttpStatus.notFound);
        rethrow;
      }
    };

/// The TCP peer. An address that does not parse is `::`, which is in no
/// trusted range.
InternetAddress _peer(Request request) =>
    InternetAddress.tryParse(
      request.connectionInfo.remote.address.toString(),
    ) ??
    InternetAddress.anyIPv6;
