import 'dart:io';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

/// The environment variable that names the directory of the built web app
/// (M10-AC16). A relative path is read from the working directory.
const webDirVariable = 'ATODE_WEB_DIR';

/// The Content-Security-Policy of every static answer (M10-AC4).
const webContentSecurityPolicy =
    "default-src 'none'; script-src 'self'; style-src 'self'; "
    "img-src 'self'; connect-src 'self'; form-action 'self'; "
    "base-uri 'none'; frame-ancestors 'none'";

const _mimeTypes = {
  'html': MimeType.html,
  'js': MimeType.javascript,
  'css': MimeType.css,
  'json': MimeType.json,
  'svg': MimeType('image', 'svg+xml'),
  'png': MimeType('image', 'png'),
  'ico': MimeType('image', 'x-icon'),
  'txt': MimeType.plainText,
};

/// One file of the web app, held in memory.
class WebFile {
  WebFile._(this.bytes, this.mimeType);

  final Uint8List bytes;
  final MimeType mimeType;

  /// The Content-Type header: text types are UTF-8.
  String get contentType =>
      '${mimeType.primaryType}/${mimeType.subType}'
      '${mimeType.isText ? '; charset=utf-8' : ''}';

  /// The app's file names hold no hash, so the browser checks each file
  /// again before it uses its copy.
  String get cacheControl => 'no-cache';
}

/// The files of the built web app, read once at start (M10-AC1 to AC3).
///
/// Only regular files with a known extension are read. Links are skipped,
/// and the set never changes after [load], so a request can never open a
/// path outside the directory.
class WebFiles {
  WebFiles._(this._files);

  final Map<String, WebFile> _files;

  /// Reads [directory], or returns null when it does not exist or has no
  /// `index.html` (M10-AC5).
  static WebFiles? load(String directory) {
    final root = Directory(directory);
    if (!root.existsSync()) return null;
    final files = <String, WebFile>{};
    final base = root.absolute.path;
    for (final entity in root.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative = entity.absolute.path
          .substring(base.length)
          .replaceAll(Platform.pathSeparator, '/');
      final name = relative.startsWith('/') ? relative : '/$relative';
      final dot = name.lastIndexOf('.');
      final type = dot < 0 ? null : _mimeTypes[name.substring(dot + 1)];
      if (type == null) continue;
      files[name] = WebFile._(entity.readAsBytesSync(), type);
    }
    final index = files['/index.html'];
    if (index == null) return null;
    files['/'] = index;
    return WebFiles._(files);
  }

  /// The file for the request path [path], or null.
  WebFile? lookup(String path) => _files[path];
}

/// The middleware that answers `GET` and `HEAD` for the files of [files]
/// (M10-AC1 to AC5). Every other request goes on to the next handler.
/// dart:io sends no body for `HEAD`.
Middleware webApp(WebFiles? files) =>
    (next) => (request) async {
      if (files == null) return next(request);
      final method = request.method;
      if (method != Method.get && method != Method.head) return next(request);
      final file = files.lookup(request.url.path);
      if (file == null) return next(request);
      return Response.ok(
        body: Body.fromData(file.bytes, mimeType: file.mimeType),
        headers: Headers.build((h) {
          h['cache-control'] = [file.cacheControl];
          h['content-security-policy'] = [webContentSecurityPolicy];
          h['x-content-type-options'] = ['nosniff'];
          h['referrer-policy'] = ['no-referrer'];
        }),
      );
    };
