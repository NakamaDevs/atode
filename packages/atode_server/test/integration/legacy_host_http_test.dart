@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH31-AC2 to AC4 and AC6: the old public name over HTTP.
void main() {
  const old = 'old.example.test';
  late Serverpod pod;
  late HttpClient http;
  late String token;

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_LEGACY_HOSTS': old,
        'ATODE_RATE_IP': '6/60',
      },
    );
    http = HttpClient();
    final session = await pod.createSession();
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 9101,
        githubLogin: 'user9101',
      );
      token = (await accounts.createClient(account.id!, 'GH31 test')).token;
    } finally {
      await session.close();
    }
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  /// The public origin that the server names in a redirect.
  String origin() => 'http://localhost:${pod.server.port}';

  Future<HttpClientResponse> send(
    String method,
    String path, {
    String host = old,
    String? forwardedFor,
    String? bearer,
    Object? json,
  }) async {
    final request = await http.openUrl(method, serverUri(pod, path));
    request.followRedirects = false;
    request.headers.host = host;
    request.headers.port = 80;
    if (forwardedFor != null) {
      request.headers.set('x-forwarded-for', forwardedFor);
    }
    if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(json));
    }
    final response = await request.close();
    await response.drain<void>();
    return response;
  }

  const list = {'method': 'list', 'cursor': null, 'limit': 1};

  test('GH31-AC2: sign-in start on the old name gets 308 to the public '
      'origin, with its path and query', () async {
    final response = await send('GET', '/auth/github/start?next=%2F');
    expect(response.statusCode, 308);
    expect(
      response.headers.value('location'),
      '${origin()}/auth/github/start?next=%2F',
    );
    expect(response.headers.value('cache-control'), 'no-store');
  });

  test('GH31-AC2: the web app root on the old name gets 308', () async {
    final response = await send('GET', '/');
    expect(response.statusCode, 308);
    expect(response.headers.value('location'), '${origin()}/');
  });

  test(
    'GH31-AC3: an endpoint call and /livez on the old name are answered',
    () async {
      final call = await send('POST', '/link', bearer: token, json: list);
      expect(call.statusCode, HttpStatus.ok);
      final livez = await send('GET', '/livez');
      expect(livez.statusCode, HttpStatus.ok);
    },
  );

  test('GH31-AC4: sign-out on the old name gets 308', () async {
    final response = await send('POST', '/auth/sign-out');
    expect(response.statusCode, 308);
    expect(response.headers.value('location'), '${origin()}/auth/sign-out');
  });

  test('GH31-AC5: the public host is not redirected', () async {
    final response = await send('GET', '/auth/github/start', host: 'localhost');
    expect(response.statusCode, isNot(308));
  });

  test('GH31-AC6: one client IP has one M9 budget on both names', () async {
    const ip = '192.0.2.31';
    final codes = <int>[];
    for (var i = 0; i < 7; i++) {
      final response = await send(
        'POST',
        '/link',
        host: i.isEven ? old : 'localhost',
        forwardedFor: ip,
        json: list,
      );
      codes.add(response.statusCode);
    }
    expect(codes.take(6), everyElement(HttpStatus.unauthorized));
    expect(codes.last, HttpStatus.tooManyRequests);
  });
}
