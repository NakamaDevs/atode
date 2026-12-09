/// A test proxy that answers `429` like the exe.dev proxy (GH-38).
library;

import 'dart:io';

/// A proxy in front of an Atode server. While [refusing] is true it answers
/// each POST with `429`, the body `Too Many Requests`, and no `Retry-After`,
/// as the exe.dev proxy does. Otherwise it forwards the request.
///
/// Its `429` allows any origin, as the M9 guard's `429` does through
/// Serverpod's header middleware. Without that header Chrome hides the
/// status from the extension, which then sees a network error. Whether the
/// exe.dev proxy's own `429` allows the origin is not measured yet (see the
/// GH-38 spec, Risks).
final class TooManyProxy {
  late final HttpServer _http;
  final _client = HttpClient()..autoUncompress = false;
  late final Uri _target;

  var refusing = false;

  /// The POSTs it answered with `429`, and the POSTs it forwarded.
  var refused = 0;
  var forwarded = 0;

  /// Every request it got, as `METHOD path status`, for a failure message.
  final seen = <String>[];

  String get url => 'http://127.0.0.1:${_http.port}/';

  Future<void> start(String target) async {
    _target = Uri.parse(target);
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen(_handle);
  }

  Future<void> _handle(HttpRequest request) async {
    final body = await request.fold<List<int>>([], (all, b) => all..addAll(b));
    seen.add(
      '${DateTime.now().toIso8601String().substring(11, 23)} '
      '${request.method} ${request.uri.path} refusing=$refusing',
    );
    if (refusing && request.method == 'POST') {
      refused++;
      request.response
        ..statusCode = HttpStatus.tooManyRequests
        ..headers.contentType = ContentType.text
        ..headers.set('access-control-allow-origin', '*')
        ..write('Too Many Requests');
      await request.response.close();
      return;
    }
    if (request.method == 'POST') forwarded++;
    final out = await _client.openUrl(
      request.method,
      _target.resolve(request.uri.toString().substring(1)),
    );
    request.headers.forEach((name, values) {
      if (name != HttpHeaders.hostHeader) out.headers.set(name, values);
    });
    out.add(body);
    final answer = await out.close();
    request.response.statusCode = answer.statusCode;
    answer.headers.forEach((name, values) {
      if (name != HttpHeaders.transferEncodingHeader) {
        request.response.headers.set(name, values);
      }
    });
    await request.response.addStream(answer);
    await request.response.close();
  }

  Future<void> stop() async {
    await _http.close(force: true);
    _client.close(force: true);
  }
}
