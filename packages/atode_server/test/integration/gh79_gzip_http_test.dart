@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH-79: the server compresses an answer with gzip when the client asks
/// for it and the answer gains from it.
void main() {
  late Serverpod pod;
  late Client client;
  late HttpClient http;
  late Directory web;

  /// A web file of more than 1,024 bytes that gzip makes much smaller.
  final script = 'console.log("atode");\n' * 200;

  Future<void> clearLinks() async {
    final session = await pod.createSession();
    try {
      await server.LinkRow.db.deleteWhere(
        session,
        where: (t) => t.id.notEquals(null),
      );
    } finally {
      await session.close();
    }
  }

  setUpAll(() async {
    web = await Directory.systemTemp.createTemp('atode-gh79-');
    File('${web.path}/index.html').writeAsStringSync('<title>Atode</title>');
    File('${web.path}/main.dart.js').writeAsStringSync(script);
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment, 'ATODE_WEB_DIR': web.path},
    );
    client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(committedTestToken);
    // A client that shows the bytes as they come, without decoding them.
    http = HttpClient()..autoUncompress = false;
    await clearLinks();
    for (var start = 0; start < 200; start += 100) {
      await client.link.save([
        for (var i = start; i < start + 100; i++)
          Link.capture(
            url: 'https://example.com/gh79/$i',
            title: 'A saved article about compression, number $i',
            savedAt: DateTime.utc(2026, 12, 15),
            source: LinkSource.chromeExtension,
          ).toData(),
      ]);
    }
  });

  tearDownAll(() async {
    http.close(force: true);
    client.close();
    await clearLinks();
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await web.delete(recursive: true);
  });

  /// Sends [method] to [path] with [acceptEncoding], or with no
  /// `Accept-Encoding` header when it is null. Returns the answer and its
  /// bytes as they came on the wire.
  Future<(HttpClientResponse, List<int>)> send(
    String method,
    String path, {
    String? acceptEncoding,
    Object? json,
    String? ifNoneMatch,
  }) async {
    final request = await http.openUrl(method, serverUri(pod, path));
    request.followRedirects = false;
    // dart:io adds `Accept-Encoding: gzip` by default.
    request.headers.removeAll(HttpHeaders.acceptEncodingHeader);
    if (acceptEncoding != null) {
      request.headers.set(HttpHeaders.acceptEncodingHeader, acceptEncoding);
    }
    if (ifNoneMatch != null) {
      request.headers.set(HttpHeaders.ifNoneMatchHeader, ifNoneMatch);
    }
    if (json != null) {
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $committedTestToken')
        ..contentType = ContentType.json;
      request.write(jsonEncode(json));
    }
    final response = await request.close();
    final bytes = await response.fold<List<int>>(
      [],
      (all, b) => all..addAll(b),
    );
    return (response, bytes);
  }

  const changes = {'method': 'changes', 'cursor': null, 'limit': 500};

  test('GH79-AC1: a sync page goes out with gzip', () async {
    final (plain, plainBytes) = await send('POST', '/link', json: changes);
    final (packed, packedBytes) = await send(
      'POST',
      '/link',
      json: changes,
      acceptEncoding: 'gzip, deflate, br',
    );
    expect(plain.statusCode, HttpStatus.ok);
    expect(packed.statusCode, HttpStatus.ok);
    expect(packed.headers.value(HttpHeaders.contentEncodingHeader), 'gzip');
    expect(
      packed.headers[HttpHeaders.varyHeader]?.join(','),
      contains('Accept-Encoding'),
    );
    final decoded = utf8.decode(gzip.decode(packedBytes));
    expect(jsonDecode(decoded), jsonDecode(utf8.decode(plainBytes)));
    expect((jsonDecode(decoded) as Map)['states'], hasLength(200));
    expect(packedBytes.length, lessThan(plainBytes.length ~/ 2));
  });

  test('GH79-AC2: no gzip when the client does not ask for it', () async {
    for (final accept in [null, 'identity', 'gzip;q=0', 'br']) {
      final (response, bytes) = await send(
        'POST',
        '/link',
        json: changes,
        acceptEncoding: accept,
      );
      expect(response.statusCode, HttpStatus.ok, reason: '$accept');
      expect(
        response.headers.value(HttpHeaders.contentEncodingHeader),
        isNull,
        reason: '$accept',
      );
      expect((jsonDecode(utf8.decode(bytes)) as Map)['states'], hasLength(200));
    }
  });

  test('GH79-AC3: a small answer goes out as it is', () async {
    final (response, bytes) = await send(
      'POST',
      '/link',
      json: {'method': 'changes', 'cursor': null, 'limit': 1},
      acceptEncoding: 'gzip',
    );
    expect(response.statusCode, HttpStatus.ok);
    expect(bytes.length, lessThan(1024));
    expect(response.headers.value(HttpHeaders.contentEncodingHeader), isNull);
    final (page, _) = await send('GET', '/', acceptEncoding: 'gzip');
    expect(page.headers.value(HttpHeaders.contentEncodingHeader), isNull);
  });

  test('GH79-AC4: a web file goes out with gzip and keeps its 304', () async {
    final (response, bytes) = await send(
      'GET',
      '/main.dart.js',
      acceptEncoding: 'gzip',
    );
    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers.value(HttpHeaders.contentEncodingHeader), 'gzip');
    expect(utf8.decode(gzip.decode(bytes)), script);
    final etag = response.headers.value(HttpHeaders.etagHeader)!;
    expect(etag, startsWith('W/"'));

    final (again, _) = await send(
      'GET',
      '/main.dart.js',
      acceptEncoding: 'gzip',
      ifNoneMatch: etag,
    );
    expect(again.statusCode, HttpStatus.notModified);

    // Without gzip, the file keeps its strong ETag.
    final (plain, plainBytes) = await send('GET', '/main.dart.js');
    expect(plain.headers.value(HttpHeaders.contentEncodingHeader), isNull);
    expect(utf8.decode(plainBytes), script);
    expect(plain.headers.value(HttpHeaders.etagHeader), etag.substring(2));
  });

  test('GH79-AC5: the Serverpod client reads gzip answers', () async {
    final pulled = await pullAllChanges(ServerpodSyncBackend(client.link));
    expect(pulled.states, hasLength(200));
  });
}
