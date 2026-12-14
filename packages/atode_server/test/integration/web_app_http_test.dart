@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

const csp =
    "default-src 'none'; script-src 'self'; style-src 'self'; "
    "img-src 'self'; font-src 'self'; connect-src 'self'; form-action 'self'; "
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
    File('${web.path}/atode.css').writeAsStringSync(':root {}');
    Directory('${web.path}/fonts').createSync();
    File('${web.path}/fonts/Inter-Regular.ttf').writeAsBytesSync([0, 1, 0, 0]);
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

  Future<(HttpClientResponse, String)> send(
    String method,
    String path, {
    String? ifNoneMatch,
  }) async {
    final request = await http.openUrl(method, serverUri(pod, path));
    request.followRedirects = false;
    if (ifNoneMatch != null) {
      request.headers.set(HttpHeaders.ifNoneMatchHeader, ifNoneMatch);
    }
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

  test('GH65-AC4: the policy allows our own fonts and keeps connect-src '
      'self', () async {
    final (font, _) = await send('GET', '/fonts/Inter-Regular.ttf');
    expect(font.statusCode, HttpStatus.ok);
    expect(font.headers.value('content-type'), 'font/ttf');
    final policy = font.headers.value('content-security-policy')!;
    expect(policy, csp);
    expect(policy, contains("font-src 'self';"));
    expect(policy, contains("connect-src 'self';"));
  });

  test('GH65-AC6: a sign-in page links the theme, and the server serves '
      'it', () async {
    final (page, pageBody) = await send(
      'GET',
      '/oauth/authorize?client_id=unknown',
    );
    expect(page.statusCode, HttpStatus.badRequest);
    final theme = pageBody.indexOf('href="/atode.css"');
    expect(theme, isNonNegative, reason: pageBody);
    expect(pageBody.indexOf('href="/oauth/page.css"'), greaterThan(theme));
    final (style, styleBody) = await send('GET', '/atode.css');
    expect(style.statusCode, HttpStatus.ok);
    expect(styleBody, ':root {}');
    expect(style.headers.value('content-security-policy'), csp);
  });

  test('GH65-AC5: a file answers 304 to its own ETag', () async {
    final (first, firstBody) = await send('GET', '/styles.css');
    expect(firstBody, 'body {}');
    final etag = first.headers.value(HttpHeaders.etagHeader);
    expect(etag, '"${sha256.convert(utf8.encode('body {}'))}"');
    final (again, againBody) = await send(
      'GET',
      '/styles.css',
      ifNoneMatch: etag,
    );
    expect(again.statusCode, HttpStatus.notModified);
    expect(againBody, isEmpty);
    expect(again.headers.value(HttpHeaders.etagHeader), etag);
    expect(again.headers.value('content-security-policy'), csp);
    final (other, otherBody) = await send(
      'GET',
      '/styles.css',
      ifNoneMatch: '"something-else"',
    );
    expect(other.statusCode, HttpStatus.ok);
    expect(otherBody, 'body {}');
    // The weak form, a list, and `*` match too (RFC 9110 section 13.1.2).
    for (final header in ['W/$etag', '"x", $etag', '*']) {
      final (matched, matchedBody) = await send(
        'GET',
        '/styles.css',
        ifNoneMatch: header,
      );
      expect(matched.statusCode, HttpStatus.notModified, reason: header);
      expect(matchedBody, isEmpty, reason: header);
    }
  });
}
