@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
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
  }) async {
    final request = await http.postUrl(serverUri(pod, path));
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
