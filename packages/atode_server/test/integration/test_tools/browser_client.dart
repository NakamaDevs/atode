import 'dart:io';

import 'package:atode_client/atode_client.dart';

/// A local proxy that adds what a browser on the web app sends to each
/// request: the `atode_session` cookie and an `Origin` header. The
/// generated client talks to the proxy, so the test uses the real client
/// and the real protocol.
class BrowserProxy {
  BrowserProxy._(this._server, this._target) {
    _server.listen(_forward);
  }

  static Future<BrowserProxy> start(Uri target) async => BrowserProxy._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    target,
  );

  final HttpServer _server;
  final Uri _target;
  // The answer goes on as it came: a gzip body stays gzip, with its
  // Content-Encoding header (GH-79).
  final _http = HttpClient()..autoUncompress = false;

  /// The `atode_session` cookie value to send, or null for none.
  String? session;

  /// Every `Set-Cookie` header of the answers so far.
  final setCookies = <String>[];

  /// The `Origin` header to send, or null for none.
  String? origin;

  /// A generated client that goes through this proxy.
  Client client() => Client('http://127.0.0.1:${_server.port}/');

  Future<void> close() async {
    _http.close(force: true);
    await _server.close(force: true);
  }

  Future<void> _forward(HttpRequest request) async {
    final upstream = await _http.openUrl(
      request.method,
      _target.replace(path: request.uri.path, query: request.uri.query),
    );
    request.headers.forEach((name, values) {
      if (name == 'host' || name == 'cookie' || name == 'origin') return;
      for (final value in values) {
        upstream.headers.add(name, value);
      }
    });
    if (origin != null) upstream.headers.set('origin', origin!);
    if (session != null) {
      upstream.cookies.add(Cookie('atode_session', session!));
    }
    await upstream.addStream(request);
    final response = await upstream.close();
    request.response.statusCode = response.statusCode;
    setCookies.addAll(response.headers['set-cookie'] ?? const []);
    response.headers.forEach((name, values) {
      if (name == 'transfer-encoding' || name == 'content-length') return;
      for (final value in values) {
        request.response.headers.add(name, value);
      }
    });
    await request.response.addStream(response);
    await request.response.close();
  }
}
