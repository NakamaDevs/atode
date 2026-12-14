// The tests use a local dart:io server.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http/testing.dart';
import 'package:serverpod_client/serverpod_client.dart'
    show ClientAuthKeyProvider, RefresherClientAuthKeyProvider;
import 'package:test/test.dart';

/// A key provider with a fixed header value.
final class _FixedKey implements ClientAuthKeyProvider {
  @override
  Future<String?> get authHeaderValue async => 'Bearer synthetic-key';
}

/// A key provider that counts its refreshes.
final class _RefreshingKey implements RefresherClientAuthKeyProvider {
  int refreshes = 0;

  @override
  Future<String?> get authHeaderValue async => 'Bearer key-$refreshes';

  @override
  Future<RefreshAuthKeyResult> refreshAuthKey({bool force = false}) async {
    refreshes += 1;
    return RefreshAuthKeyResult.success;
  }
}

/// What the server saw of one request.
typedef _Seen = ({
  String method,
  String path,
  String? contentType,
  String? authorization,
  String body,
});

/// A local server that records each request and answers an empty list.
Future<({HttpServer server, List<_Seen> seen})> _recorder() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final seen = <_Seen>[];
  server.listen((request) async {
    final body = await utf8.decodeStream(request);
    seen.add((
      method: request.method,
      path: request.uri.path,
      contentType: request.headers.value(HttpHeaders.contentTypeHeader),
      authorization: request.headers.value(HttpHeaders.authorizationHeader),
      body: body,
    ));
    request.response
      ..headers.contentType = ContentType.json
      ..write('[]');
    await request.response.close();
  });
  return (server: server, seen: seen);
}

void main() {
  test(
    'GH21-AC13: the request is the request of the Serverpod client',
    () async {
      final (:server, :seen) = await _recorder();
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}/';

      final stock = Client(url)..authKeyProvider = _FixedKey();
      addTearDown(stock.close);
      await stock.account.recentLinks(7);

      final ours = TransportClient(url, transport: IOClient())
        ..authKeyProvider = _FixedKey();
      addTearDown(ours.close);
      await ours.account.recentLinks(7);

      expect(seen, hasLength(2));
      expect(seen[1].method, seen[0].method);
      expect(seen[1].path, seen[0].path);
      expect(seen[1].contentType, seen[0].contentType);
      expect(seen[1].authorization, seen[0].authorization);
      expect(jsonDecode(seen[1].body), jsonDecode(seen[0].body));
      expect(seen[0].method, 'POST');
      expect(seen[0].path, '/account');
      expect(seen[0].authorization, 'Bearer synthetic-key');
    },
  );

  test('GH21-AC13: a call with no key sends no Authorization header', () async {
    http.Request? sent;
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async {
        sent = request;
        return http.Response('[]', 200);
      }),
    );
    addTearDown(client.close);
    await client.account.recentLinks(1);
    expect(sent!.headers.containsKey('authorization'), isFalse);
    expect(jsonDecode(sent!.body), containsPair('method', 'recentLinks'));
  });

  test('GH21-AC13: a call with no result reads no body', () async {
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async => http.Response('', 200)),
    );
    addTearDown(client.close);
    await client.account.signOut();
  });

  test('GH21-AC14: a 401 gives one refresh and one more call', () async {
    final keys = <String?>[];
    final provider = _RefreshingKey();
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async {
        keys.add(request.headers['authorization']);
        return keys.length == 1
            ? http.Response('', 401)
            : http.Response('[]', 200);
      }),
    )..authKeyProvider = provider;
    addTearDown(client.close);
    await client.account.recentLinks(1);
    expect(provider.refreshes, 1);
    expect(keys, ['Bearer key-0', 'Bearer key-1']);
  });

  test('GH21-AC14: a second 401 gives ServerpodClientUnauthorized', () async {
    var calls = 0;
    final provider = _RefreshingKey();
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async {
        calls += 1;
        return http.Response('', 401);
      }),
    )..authKeyProvider = provider;
    addTearDown(client.close);
    await expectLater(
      client.account.recentLinks(1),
      throwsA(isA<ServerpodClientUnauthorized>()),
    );
    expect(calls, 2);
    expect(provider.refreshes, 1);
  });

  test('GH21-AC14: a 401 with a fixed key gives no second call', () async {
    var calls = 0;
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async {
        calls += 1;
        return http.Response('', 401);
      }),
    )..authKeyProvider = _FixedKey();
    addTearDown(client.close);
    await expectLater(
      client.account.recentLinks(1),
      throwsA(
        isA<ServerpodClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
    expect(calls, 1);
  });

  test('GH21-AC14: another status keeps its number', () async {
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient((request) async => http.Response('no', 500)),
    );
    addTearDown(client.close);
    await expectLater(
      client.account.recentLinks(1),
      throwsA(
        isA<ServerpodClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          500,
        ),
      ),
    );
  });

  test('GH21-AC14: no connection gives the status -1', () async {
    final client = TransportClient(
      'http://atode.test/',
      transport: MockClient(
        (request) async => throw http.ClientException('refused', request.url),
      ),
    );
    addTearDown(client.close);
    await expectLater(
      client.account.recentLinks(1),
      throwsA(
        isA<ServerpodClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          -1,
        ),
      ),
    );
  });

  test('GH21-AC14: the stock client gives the same errors', () async {
    // The contract: what `serverpod_client` does with 401, 500, and no
    // connection. When this test fails after an upgrade, change
    // TransportClient to match.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var status = 401;
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = status;
      await request.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/';
    final stock = Client(url);
    addTearDown(stock.close);
    await expectLater(
      stock.account.recentLinks(1),
      throwsA(isA<ServerpodClientUnauthorized>()),
    );
    status = 500;
    await expectLater(
      stock.account.recentLinks(1),
      throwsA(
        isA<ServerpodClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          500,
        ),
      ),
    );
    await server.close(force: true);
    // A new client, so no open connection of the old one is in use: the
    // port has no listener now.
    final late = Client(url);
    addTearDown(late.close);
    await expectLater(
      late.account.recentLinks(1),
      throwsA(
        isA<ServerpodClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          -1,
        ),
      ),
    );
  });

  test('GH21-AC15: close closes the HTTP client', () async {
    var closed = 0;
    final transport = _CountingClient(() => closed += 1);
    TransportClient('http://atode.test/', transport: transport).close();
    expect(closed, 1);
  });

  test('GH21-AC13: openDeviceCalls uses the HTTP client it gets', () async {
    final paths = <String>[];
    final calls = openDeviceCalls(
      'http://atode.test/',
      transport: () => MockClient((request) async {
        paths.add(request.url.path);
        return http.Response('', 401);
      }),
    );
    addTearDown(calls.close);
    await expectLater(calls.start('atode_synthetic'), throwsA(anything));
    expect(paths, ['/device']);
  });
}

final class _CountingClient extends http.BaseClient {
  _CountingClient(this._onClose);

  final void Function() _onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => _onClose();
}
