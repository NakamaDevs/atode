@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/web/web_files.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/server_address.dart';

/// GH84-AC8: the privacy policy at /privacy, with no sign-in and no web
/// app build.
void main() {
  late Serverpod pod;
  late HttpClient http;

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        // No web app: the page must not need its build.
        'ATODE_WEB_DIR': '/nonexistent-atode-web',
      },
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await pod.shutdown(exitProcess: false);
  });

  Future<({int status, HttpHeaders headers, String body})> send(
    String method,
    String path,
  ) async {
    final request = await http.openUrl(method, serverUri(pod, path));
    request.followRedirects = false;
    final response = await request.close();
    return (
      status: response.statusCode,
      headers: response.headers,
      body: await utf8.decoder.bind(response).join(),
    );
  }

  test('GET /privacy answers 200 HTML with no sign-in', () async {
    final reply = await send('GET', '/privacy');
    expect(reply.status, 200);
    expect(reply.headers.contentType?.mimeType, 'text/html');
    expect(
      reply.headers.value('content-security-policy'),
      webContentSecurityPolicy,
    );
    expect(reply.headers.value('x-content-type-options'), 'nosniff');
    expect(reply.headers.value('set-cookie'), isNull);
    expect(reply.body, contains('<h1 id="atode-privacy-policy">'));
    expect(
      reply.body.replaceAll(RegExp(r'\s+'), ' '),
      contains(
        'The use of information received from Google APIs will adhere to '
        'the Chrome Web Store User Data Policy, including the Limited Use '
        'requirements.',
      ),
    );
  });

  test('HEAD /privacy answers 200 with no body', () async {
    final reply = await send('HEAD', '/privacy');
    expect(reply.status, 200);
    expect(reply.headers.contentType?.mimeType, 'text/html');
    expect(reply.body, isEmpty);
  });

  test('GET /privacy.css answers the style sheet of the page', () async {
    final reply = await send('GET', '/privacy.css');
    expect(reply.status, 200);
    expect(reply.headers.contentType?.mimeType, 'text/css');
    expect(reply.body, contains('main'));
  });

  test('a POST to /privacy is not the page', () async {
    final reply = await send('POST', '/privacy');
    expect(reply.status, isNot(200));
  });
}
