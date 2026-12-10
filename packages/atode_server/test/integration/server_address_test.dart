@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/server_address.dart';

void main() {
  late Serverpod pod;
  late HttpServer other;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    // Another process takes 127.0.0.1 on the same port, as the stubs and
    // the E2E stubs of other runs can (#45). It answers 404, like the
    // failures of #45.
    other = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      pod.server.port,
    );
    other.listen((request) {
      request.response
        ..statusCode = HttpStatus.notFound
        ..write('not the test server')
        ..close();
    });
  });

  tearDownAll(() async {
    await other.close(force: true);
    await pod.shutdown(exitProcess: false);
  });

  test('GH45: a server on 127.0.0.1 with the same port does not get the '
      'calls of the tests', () async {
    final client = HttpClient();
    try {
      for (var i = 0; i < 20; i++) {
        final request = await client.getUrl(serverUri(pod, '/livez'));
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        expect(response.statusCode, HttpStatus.ok, reason: body);
      }
    } finally {
      client.close(force: true);
    }
  });
}
