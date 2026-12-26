import 'dart:io';

import 'package:path/path.dart' as p;

/// A static server for the built demo of the web app (GH-147), under the
/// base path of the Genkan site. It answers only for files of the bundle.
final class DemoSite {
  DemoSite._(this._server, this._folder) {
    _server.listen(_answer);
  }

  static const base = '/projects/atode/demo/';

  final HttpServer _server;
  final String _folder;

  /// The paths that had no file.
  final missing = <String>[];

  String get origin => 'http://127.0.0.1:${_server.port}';
  String get url => '$origin$base';

  /// Serves `build/web-demo/site` of the repository at [root].
  static Future<DemoSite> start(String root) async {
    final folder = p.join(root, 'build', 'web-demo', 'site');
    if (!File(p.join(folder, 'main.dart.js')).existsSync()) {
      throw StateError('Run `mise run web:demo` first: $folder has no build.');
    }
    return DemoSite._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      folder,
    );
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final path = request.uri.path;
    final name = path == base
        ? 'index.html'
        : path.startsWith(base)
        ? path.substring(base.length)
        : '';
    final file = File(p.join(_folder, name));
    final response = request.response;
    if (name.isEmpty || name.contains('..') || !file.existsSync()) {
      missing.add(path);
      response.statusCode = HttpStatus.notFound;
    } else {
      response.headers.contentType = switch (p.extension(name)) {
        '.html' => ContentType.html,
        '.js' => ContentType('text', 'javascript', charset: 'utf-8'),
        '.css' => ContentType('text', 'css', charset: 'utf-8'),
        '.ttf' => ContentType('font', 'ttf'),
        _ => ContentType.text,
      };
      await response.addStream(file.openRead());
    }
    await response.close();
  }
}
