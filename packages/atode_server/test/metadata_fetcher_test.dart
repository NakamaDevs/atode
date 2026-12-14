import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/handoff/metadata_fetcher.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer origin;
  late List<String> opened;
  late List<String> paths;
  var addresses = <String, List<String>>{};
  var now = DateTime.utc(2026, 12, 14, 12);

  setUp(() async {
    opened = [];
    paths = [];
    now = DateTime.utc(2026, 12, 14, 12);
    addresses = {
      'app.example': ['93.184.216.34'],
    };
    origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin.listen((request) async {
      paths.add(request.uri.path);
      final response = request.response;
      switch (request.uri.path) {
        case '/client.json':
          response.headers.contentType = ContentType.json;
          response.write(
            jsonEncode({'client_id': 'x', 'host': request.headers.host}),
          );
        case '/redirect':
          response.statusCode = HttpStatus.found;
          response.headers.set('location', '/client.json');
        case '/missing':
          response.statusCode = HttpStatus.notFound;
          response.headers.contentType = ContentType.json;
          response.write('{}');
        case '/big':
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode({'pad': 'a' * 6000}));
        case '/endless':
          response.headers.contentType = ContentType.json;
          response.bufferOutput = false;
          for (var i = 0; i < 200; i++) {
            response.write('{"a":"${'b' * 1000}"}');
            await response.flush();
          }
        case '/text':
          response.headers.contentType = ContentType.html;
          response.write('{"client_id":"x"}');
        case '/broken':
          response.headers.contentType = ContentType.json;
          response.write('{"client_id":');
        case '/slow':
          await Future<void>.delayed(const Duration(seconds: 2));
          response.headers.contentType = ContentType.json;
          response.write('{}');
      }
      await response.close();
    });
  });

  tearDown(() => origin.close(force: true));

  MetadataFetcher fetcher({Duration timeout = const Duration(seconds: 5)}) =>
      MetadataFetcher(
        lookup: (host) async => [
          for (final a in addresses[host] ?? const <String>[])
            InternetAddress(a),
        ],
        open: (address, port, host) {
          opened.add('${address.address}:$port:$host');
          return Socket.connect(InternetAddress.loopbackIPv4, origin.port);
        },
        timeout: timeout,
        clock: () => now,
      );

  Uri at(String path) => Uri.parse('https://app.example$path');

  test('GH51-AC4 a document comes from the address that was checked', () async {
    final result = await fetcher().fetch(at('/client.json'), from: 'a');
    expect(result.limited, isFalse);
    expect(result.json, {'client_id': 'x', 'host': 'app.example'});
    expect(opened, ['93.184.216.34:443:app.example']);
  });

  test('GH51-AC6 no connection opens for an address that is not '
      'public', () async {
    for (final bad in ['127.0.0.1', '10.0.0.5', '169.254.169.254', '::1']) {
      addresses['app.example'] = [bad];
      final result = await fetcher().fetch(at('/client.json'), from: 'a');
      expect(result.json, isNull, reason: bad);
    }
    addresses['app.example'] = ['93.184.216.34', '10.0.0.5'];
    expect((await fetcher().fetch(at('/client.json'), from: 'a')).json, isNull);
    addresses['app.example'] = [];
    expect((await fetcher().fetch(at('/client.json'), from: 'a')).json, isNull);
    expect(opened, isEmpty);
    expect(paths, isEmpty);
  });

  test('GH51-AC6 a failed name lookup opens no connection', () async {
    final failing = MetadataFetcher(
      lookup: (host) => throw const SocketException('no such host'),
      open: (address, port, host) => fail('no connection'),
    );
    expect((await failing.fetch(at('/client.json'), from: 'a')).json, isNull);
  });

  test('GH51-AC7 a redirect, another status, a large body, a body that is '
      'not JSON, and a slow answer are refused', () async {
    final quick = fetcher(timeout: const Duration(milliseconds: 500));
    for (final path in [
      '/redirect',
      '/missing',
      '/big',
      '/endless',
      '/text',
      '/broken',
      '/slow',
    ]) {
      final result = await quick.fetch(at(path), from: path);
      expect(result.json, isNull, reason: path);
      expect(result.limited, isFalse, reason: path);
    }
    // The redirect was not followed.
    expect(paths.where((p) => p == '/client.json'), isEmpty);
  });

  test('GH51-AC8 one address starts 10 fetches in 10 minutes', () async {
    final limited = fetcher();
    for (var i = 0; i < 10; i++) {
      expect((await limited.fetch(at('/missing'), from: 'a')).limited, isFalse);
    }
    final over = await limited.fetch(at('/client.json'), from: 'a');
    expect(over.limited, isTrue);
    expect(over.json, isNull);
    expect(paths, hasLength(10));
    // Another address is not limited.
    expect(
      (await limited.fetch(at('/client.json'), from: 'b')).json,
      isNotNull,
    );
    now = now.add(const Duration(minutes: 10, seconds: 1));
    expect(
      (await limited.fetch(at('/client.json'), from: 'a')).json,
      isNotNull,
    );
  });
}
