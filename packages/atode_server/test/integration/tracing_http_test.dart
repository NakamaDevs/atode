@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/telemetry/tracing.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';

/// GH35-AC6: one span for each request of a real server, with no secret.
void main() {
  late Serverpod pod;
  late HttpClient http;
  late String token;
  final exported = <Span>[];
  late Tracer tracer;

  setUpAll(() async {
    tracer = Tracer((spans) async => exported.addAll(spans));
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment},
      tracer: tracer,
    );
    http = HttpClient();
    final session = await pod.createSession();
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 3501,
        githubLogin: 'user3501',
      );
      token = (await accounts.createClient(account.id!, 'GH35 test')).token;
    } finally {
      await session.close();
    }
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(exported.clear);

  Future<int> send(
    String method,
    String path, {
    String? bearer,
    String? cookie,
    Object? json,
  }) async {
    final request = await http.openUrl(
      method,
      Uri.parse('http://localhost:${pod.server.port}$path'),
    );
    request.followRedirects = false;
    if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
    if (cookie != null) request.headers.set('cookie', cookie);
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(json));
    }
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  const list = {'cursor': null, 'limit': 5, 'method': 'list'};

  test('GH35-AC6: link.list is a span with the endpoint and method', () async {
    expect(await send('POST', '/link', bearer: token, json: list), 200);
    await tracer.flush();
    final span = exported.single;
    expect(span.name, 'link.list');
    expect(span.attributes, {
      'http.request.method': 'POST',
      'url.path': '/link',
      'rpc.system': 'serverpod',
      'rpc.service': 'link',
      'rpc.method': 'list',
      'http.response.status_code': 200,
    });
    expect(span.failed, isFalse);
    expect(span.end!.isBefore(span.start), isFalse);
  });

  test('GH35-AC6: a span holds no token, cookie, or query', () async {
    const cookie = 'atode_session=cookie-secret-value-0123456789';
    expect(
      await send(
        'POST',
        '/link?auth=query-secret-0123456789&code=oauth-code-secret',
        bearer: token,
        cookie: cookie,
        json: list,
      ),
      200,
    );
    expect(
      await send('GET', '/?state=state-secret-0123456789'),
      anyOf(200, 404),
    );
    await tracer.flush();
    expect(exported, hasLength(2));
    final document = jsonEncode(
      otlpTraces(exported, {'service.name': 'server'}),
    );
    for (final secret in [
      token,
      'cookie-secret',
      'query-secret',
      'oauth-code-secret',
      'state-secret',
      'Bearer',
      'atode_session',
    ]) {
      expect(document, isNot(contains(secret)));
    }
    expect(
      [for (final span in exported) span.attributes['url.path']],
      ['/link', '/'],
    );
  });

  test('GH35-AC6: text from the caller never names a span', () async {
    const text = 'stranger-text-0123456789';
    // No good token: the method value is not read.
    expect(
      await send(
        'POST',
        '/link?method=$text',
        bearer: 'not-a-token-but-long-enough-0123456789',
        json: list,
      ),
      401,
    );
    // A good token, but no such method: in the query, then in the body.
    expect(
      await send('POST', '/link?method=$text', bearer: token, json: list),
      400,
    );
    expect(
      await send(
        'POST',
        '/link',
        bearer: token,
        json: {...list, 'method': text},
      ),
      400,
    );
    await tracer.flush();
    expect(exported, hasLength(3));
    for (final span in exported) {
      expect(span.name, 'POST /link');
      expect(span.attributes.containsKey('rpc.method'), isFalse);
    }
    final document = jsonEncode(otlpTraces(exported, {'service.name': 's'}));
    expect(document, isNot(contains(text)));
  });

  test(
    'GH35-AC6: a refused call keeps the plain name and the status',
    () async {
      expect(await send('POST', '/link', json: list), 401);
      await tracer.flush();
      final span = exported.single;
      expect(span.name, 'POST /link');
      expect(span.attributes['http.response.status_code'], 401);
      expect(span.attributes.containsKey('rpc.method'), isFalse);
      expect(span.failed, isFalse);
    },
  );
}
