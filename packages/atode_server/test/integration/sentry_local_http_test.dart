@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/telemetry/sentry_local.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH36-AC4 and AC10: a real server posts an envelope to a fake
/// `sentry local` receiver when an endpoint method throws.
void main() {
  late Serverpod pod;
  late HttpServer receiver;
  late HttpClient http;
  late String token;
  late Directory web;
  final envelopes = StreamController<(HttpHeaders, String)>.broadcast();

  setUpAll(() async {
    receiver = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    receiver.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      if (request.uri.path == '/api/0/envelope/') {
        envelopes.add((request.headers, body));
      }
      request.response.statusCode = 200;
      await request.response.close();
    });
    web = await Directory.systemTemp.createTemp('gh36-web-');
    await File('${web.path}/index.html').writeAsString('<!doctype html>');
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment, 'ATODE_WEB_DIR': web.path},
      sentryLocal: SentryLocalConfig(port: receiver.port),
    );
    http = HttpClient();
    final session = await pod.createSession();
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 3601,
        githubLogin: 'user3601',
      );
      token = (await accounts.createClient(account.id!, 'GH36 test')).token;
    } finally {
      await session.close();
    }
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await receiver.close(force: true);
    await envelopes.close();
    await web.delete(recursive: true);
  });

  Future<int> post(String path, Object json, {String? query}) async {
    final request = await http.postUrl(
      serverUri(pod, query == null ? path : '$path?$query'),
    );
    request.headers.set('authorization', 'Bearer $token');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(json));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  test(
    'GH36-AC4: an endpoint error arrives as one envelope with no secret',
    () async {
      final next = envelopes.stream.first.timeout(const Duration(seconds: 10));
      final status = await post('/link', {
        'cursor': null,
        'limit': 0,
        'method': 'list',
      }, query: 'auth=query-secret-0123456789');
      expect(status, 400);
      final (headers, body) = await next;
      expect(headers.contentType?.mimeType, 'application/x-sentry-envelope');
      final lines = const LineSplitter().convert(body);
      expect(lines, hasLength(3));
      final event = jsonDecode(lines[2]) as Map<String, Object?>;
      expect(event['logger'], 'atode_server');
      expect(event['tags'], containsPair('endpoint', 'link'));
      expect(event['tags'], containsPair('method', 'list'));
      final exception =
          ((event['exception']! as Map<String, Object?>)['values']!
                      as List<Object?>)
                  .single!
              as Map<String, Object?>;
      expect(exception['type'], 'InvalidListRequest');
      expect(exception['value'], contains('The limit must be between'));
      for (final secret in [token, 'query-secret', 'Bearer']) {
        expect(body, isNot(contains(secret)), reason: secret);
      }
    },
  );

  test('GH36-AC10: the web app CSP names the receiver', () async {
    final request = await http.getUrl(serverUri(pod, '/'));
    final response = await request.close();
    await response.drain<void>();
    expect(response.statusCode, 200);
    final policy = response.headers.value('content-security-policy');
    expect(
      policy,
      contains("connect-src 'self' http://127.0.0.1:${receiver.port};"),
    );
  });
}
