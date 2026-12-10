@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/server_address.dart';

/// The errno of "address already in use": 98 on Linux, 48 on macOS.
const _addressInUse = {48, 98};

void main() {
  late Serverpod pod;
  // Null when this OS refused the bind (see below).
  HttpServer? other;
  SocketException? refused;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    // Another process takes 127.0.0.1 on the same port, as the stubs and
    // the E2E stubs of other runs can (#45). It answers 404, like the
    // failures of #45. On macOS the bind works next to the dual-stack
    // [::] socket of the test server. On Linux the dual-stack socket holds
    // the IPv4 port too, so the bind is refused and no clash can happen.
    try {
      final server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        pod.server.port,
      );
      server.listen((request) {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('not the test server')
          ..close();
      });
      other = server;
    } on SocketException catch (e) {
      refused = e;
    }
  });

  tearDownAll(() async {
    await other?.close(force: true);
    await pod.shutdown(exitProcess: false);
  });

  test('GH45: a server on 127.0.0.1 with the same port does not get the '
      'calls of the tests', () async {
    if (other == null) {
      // The OS refused the second bind, which proves that it cannot clash.
      expect(
        refused?.osError?.errorCode,
        isIn(_addressInUse),
        reason:
            'only "address already in use" proves that no clash can '
            'happen: $refused',
      );
    }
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
