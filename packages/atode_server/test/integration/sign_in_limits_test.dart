@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/handoff/sign_in_routes.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH53-AC29: wrong codes and wrong passkey answers count in the M9
/// failure limit of the client address.
void main() {
  late Serverpod pod;
  late HttpClient http;
  const limit = 3;

  setUp(() async {
    // A new server for each test: the failure counts are in memory.
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_AUTH_FAILURES': '$limit/600',
      },
      signInWarning: (_) {},
      guardLog: (_) {},
    );
    http = HttpClient();
  });

  tearDown(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  Future<HttpClientResponse> post(
    String path, {
    Object? json,
    Map<String, String>? form,
    Cookie? cookie,
  }) async {
    final request = await http.postUrl(serverUri(pod, path));
    if (cookie != null) request.cookies.add(cookie);
    if (json != null) {
      request.headers
        ..contentType = ContentType.json
        ..set('origin', 'http://localhost:${pod.server.port}');
      request.add(utf8.encode(jsonEncode(json)));
    } else {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.add(utf8.encode(Uri(queryParameters: form).query));
    }
    final response = await request.close();
    await response.drain<void>();
    return response;
  }

  Future<void> expectLimit(
    Future<HttpClientResponse> Function() attempt,
    int refusedStatus,
  ) async {
    for (var i = 0; i < limit; i++) {
      expect((await attempt()).statusCode, refusedStatus, reason: 'try $i');
    }
    final over = await attempt();
    expect(over.statusCode, HttpStatus.tooManyRequests);
    expect(over.headers.value('retry-after'), isNotNull);
  }

  test('wrong invite codes', () async {
    await expectLimit(
      () => post(
        '/auth/passkey/options',
        json: {'purpose': 'register', 'invite': 'A' * 43, 'displayName': 'Eve'},
      ),
      HttpStatus.forbidden,
    );
  });

  test('GH110-AC4 wrong invite codes in a hand-off', () async {
    final page = await http.getUrl(
      serverUri(pod, '/oauth/authorize').replace(
        queryParameters: {
          'client_id': 'atode-cli',
          'redirect_uri': 'http://127.0.0.1:49152/callback',
          'state': 's',
          'response_type': 'code',
          'code_challenge': 'A' * 43,
          'code_challenge_method': 'S256',
        },
      ),
    );
    final shown = await page.close();
    await shown.drain<void>();
    final flow = shown.cookies.singleWhere((c) => c.name == handoffCookie);
    await expectLimit(
      () => post(
        '/auth/passkey/options',
        json: {
          'purpose': 'register',
          'invite': 'A' * 43,
          'displayName': 'Eve',
          'handoff': true,
        },
        cookie: Cookie(flow.name, flow.value),
      ),
      HttpStatus.forbidden,
    );
  });

  test('wrong recovery codes', () async {
    await expectLimit(
      () => post(
        '/auth/passkey/options',
        json: {
          'purpose': 'register',
          'recoveryCode': 'AAAAA-AAAAA-AAAAA-AAAAA',
        },
      ),
      HttpStatus.forbidden,
    );
  });

  test('wrong passkey answers', () async {
    await expectLimit(
      () => post(
        '/auth/passkey/sign-in',
        json: {
          'id': 'AAAA',
          'clientDataJSON': 'AAAA',
          'authenticatorData': 'AAAA',
          'signature': 'AAAA',
        },
      ),
      HttpStatus.forbidden,
    );
  });

  test('GH22-AC6 wrong passkey answers of the Android app block the address '
      'with the production score', () async {
    // This server has no ATODE_BOT_BLOCK_SCORE, so the score is 50.
    expect(Platform.environment, isNot(contains('ATODE_BOT_BLOCK_SCORE')));
    final statuses = <int>[];
    // A failure is 1 point and an answer over the limit is 2 points.
    while (statuses.length < 40) {
      final request = await http.postUrl(
        serverUri(pod, '/auth/passkey/sign-in'),
      );
      request.headers.contentType = ContentType.json;
      request.add(
        utf8.encode(
          jsonEncode({
            'id': 'AAAA',
            'clientDataJSON': 'AAAA',
            'authenticatorData': 'AAAA',
            'signature': 'AAAA',
            'client_id': 'atode-android',
          }),
        ),
      );
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      statuses.add(response.statusCode);
      if (body.contains('Blocked')) break;
    }
    expect(statuses.take(limit), everyElement(HttpStatus.forbidden));
    expect(
      statuses.sublist(limit, statuses.length - 1),
      everyElement(HttpStatus.tooManyRequests),
    );
    expect(statuses.last, HttpStatus.forbidden);
    expect(statuses, hasLength(limit + (50 - limit + 1) ~/ 2 + 1));
    // The block is for each route, also for a good request.
    final next = await post(
      '/auth/passkey/options',
      json: {'purpose': 'sign-in'},
    );
    expect(next.statusCode, HttpStatus.forbidden);
  });

  test('wrong codes at the token route', () async {
    await expectLimit(
      () => post(
        '/oauth/token',
        form: {
          'grant_type': 'authorization_code',
          'code': 'A' * 43,
          'code_verifier': 'v' * 43,
          'redirect_uri': 'http://127.0.0.1:49152/callback',
          'client_id': 'atode-cli',
        },
      ),
      HttpStatus.badRequest,
    );
  });

  test('a request that is not an attempt does not count', () async {
    for (var i = 0; i < limit + 2; i++) {
      final reply = await post(
        '/auth/passkey/options',
        json: {'purpose': 'sign-in'},
      );
      expect(reply.statusCode, HttpStatus.ok);
    }
  });
}
