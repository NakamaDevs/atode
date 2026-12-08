@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';

const csp =
    "default-src 'none'; script-src 'self'; style-src 'self'; "
    "img-src 'self'; connect-src 'self'; form-action 'self'; "
    "base-uri 'none'; frame-ancestors 'none'";

void main() {
  late Serverpod pod;
  late HttpClient http;
  late Directory web;

  setUpAll(() async {
    web = await Directory.systemTemp.createTemp('atode-web-');
    File('${web.path}/index.html').writeAsStringSync('<title>Atode</title>');
    File('${web.path}/main.dart.js').writeAsStringSync('main();');
    File('${web.path}/styles.css').writeAsStringSync('body {}');
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment, 'ATODE_WEB_DIR': web.path},
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    // The start of the server made the test owner's account. Later test
    // files expect an empty database.
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await web.delete(recursive: true);
  });

  Future<(HttpClientResponse, String)> send(String method, String path) async {
    final request = await http.openUrl(
      method,
      Uri.parse('http://localhost:${pod.server.port}$path'),
    );
    request.followRedirects = false;
    final response = await request.close();
    return (response, await utf8.decoder.bind(response).join());
  }

  test('M10-AC1: GET / answers index.html', () async {
    for (final path in ['/', '/index.html']) {
      final (response, body) = await send('GET', path);
      expect(response.statusCode, HttpStatus.ok, reason: path);
      expect(body, '<title>Atode</title>');
      expect(
        response.headers.value('content-type'),
        'text/html; charset=utf-8',
        reason: path,
      );
      expect(response.headers.value('cache-control'), 'no-cache');
    }
  });

  test('M10-AC2: a file of the app, and HEAD', () async {
    final (js, jsBody) = await send('GET', '/main.dart.js');
    expect(js.statusCode, HttpStatus.ok);
    expect(jsBody, 'main();');
    expect(js.headers.value('content-type'), 'text/javascript; charset=utf-8');
    final (css, _) = await send('GET', '/styles.css');
    expect(css.headers.value('content-type'), 'text/css; charset=utf-8');
    final (head, headBody) = await send('HEAD', '/main.dart.js');
    expect(head.statusCode, HttpStatus.ok);
    expect(head.headers.contentType?.mimeType, 'text/javascript');
    expect(headBody, isEmpty);
  });

  test('M10-AC3: other paths and methods go on to Serverpod', () async {
    final (missing, missingBody) = await send('GET', '/missing.js');
    expect(missing.statusCode, isNot(HttpStatus.ok));
    expect(missingBody, isNot(contains('main();')));
    expect(missing.headers.value('content-security-policy'), isNull);
    final (post, postBody) = await send('POST', '/');
    expect(post.statusCode, isNot(HttpStatus.ok));
    expect(postBody, isNot(contains('<title>Atode</title>')));
    expect(post.headers.value('content-security-policy'), isNull);
  });

  test('M10-AC4: every static answer has the security headers', () async {
    for (final path in ['/', '/main.dart.js', '/styles.css']) {
      final (response, _) = await send('GET', path);
      expect(response.headers.value('content-security-policy'), csp);
      expect(response.headers.value('x-content-type-options'), 'nosniff');
      expect(response.headers.value('referrer-policy'), 'same-origin');
    }
  });
}
