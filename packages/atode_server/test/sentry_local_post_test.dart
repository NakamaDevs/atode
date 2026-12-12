/// GH36-AC4: `postEnvelope` against a loopback receiver.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/telemetry/sentry_local.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer receiver;
  late Uri uri;

  setUp(() async {
    receiver = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    uri = Uri.parse('http://127.0.0.1:${receiver.port}/api/0/envelope/');
  });

  tearDown(() => receiver.close(force: true));

  test('the body goes as UTF-8, so non-ASCII text survives', () async {
    final bodies = <List<int>>[];
    receiver.listen((request) async {
      bodies.add(await request.fold<List<int>>([], (a, b) => a..addAll(b)));
      request.response.statusCode = 200;
      await request.response.close();
    });
    const body = 'café 日本\n';
    await postEnvelope(uri, body);
    expect(bodies.single, utf8.encode(body));
  });

  test('a receiver that never ends its answer times out', () async {
    receiver.listen((request) async {
      await request.drain<void>();
      request.response
        ..statusCode = 200
        ..bufferOutput = false
        ..write('partial');
      await request.response.flush();
      // Never closes the response.
    });
    await expectLater(
      postEnvelope(uri, 'x', timeout: const Duration(milliseconds: 300)),
      throwsA(isA<TimeoutException>()),
    );
  });
}
