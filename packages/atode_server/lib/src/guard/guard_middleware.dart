import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'client_address.dart';
import 'request_guard.dart';

/// The M9 middleware: it asks [guard] about each request before Serverpod
/// sees it, and tells [guard] how the request ended.
///
/// Serverpod's own middleware sits outside this one and turns a failed
/// authentication into a 401 and an unknown endpoint into a 404. Here both
/// still arrive as exceptions, so the middleware records them and throws
/// them on.
Middleware requestGuard(RequestGuard guard) =>
    (next) => (request) async {
      final headers = request.headers;
      final guarded = GuardRequest(
        client: resolveClient(
          _peer(request),
          headers['x-forwarded-for'],
          guard.config.trustedProxies,
        ),
        authorization: headers['authorization']?.firstOrNull,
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
        final result = await next(request);
        if (result is Response) guard.finish(guarded, result.statusCode);
        return result;
      } on NotAuthorizedException catch (e) {
        guard.finish(
          guarded,
          e.reason == AuthenticationFailureReason.unauthenticated
              ? HttpStatus.unauthorized
              : HttpStatus.forbidden,
        );
        rethrow;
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
