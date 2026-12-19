import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

/// The environment variable that names the directory of the built web app
/// (M10-AC16). A relative path is read from the working directory.
const webDirVariable = 'ATODE_WEB_DIR';

/// The Content-Security-Policy of every static answer (M10-AC4). The pages
/// load Inter from their own origin, so `font-src` allows `'self'`
/// (GH65-AC4).
const webContentSecurityPolicy =
    "default-src 'none'; script-src 'self'; style-src 'self'; "
    "img-src 'self'; font-src 'self'; connect-src 'self'; "
    "form-action 'self'; base-uri 'none'; frame-ancestors 'none'";

const _mimeTypes = {
  'html': MimeType.html,
  'js': MimeType.javascript,
  'css': MimeType.css,
  'json': MimeType.json,
  'svg': MimeType('image', 'svg+xml'),
  'png': MimeType('image', 'png'),
  'ico': MimeType('image', 'x-icon'),
  'txt': MimeType.plainText,
  // Inter, from packages/atode_theme/fonts (GH65-AC4).
  'ttf': MimeType('font', 'ttf'),
};

/// The paths, other than `/`, that answer with the web app (GH-53).
/// `/delete-account` is the page to delete an account, with a sign-in
/// first when needed. A store listing can link to it.
const appPages = [
  '/invite',
  '/recover',
  '/verify-email',
  '/recover-email',
  '/delete-account',
];

/// One file of the web app, held in memory.
class WebFile {
  WebFile._(this.bytes, this.mimeType) : etag = '"${sha256.convert(bytes)}"';

  final Uint8List bytes;
  final MimeType mimeType;

  /// A strong validator: the SHA-256 of [bytes] (GH65-AC5). The browser
  /// sends it back in `If-None-Match`, and gets `304` while the file is
  /// the same.
  final String etag;

  /// The app's file names hold no hash, so the browser must not use an
  /// old copy without asking. It asks with the [etag], and a file that
  /// did not change answers `304` with no body (GH65-AC5).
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
    // The pages of an invite link and of the recovery code are the app
    // too (GH-53). The code of an invite is in the URL fragment.
    for (final page in appPages) {
      files[page] = index;
    }
    return WebFiles._(files);
  }

  /// The file for the request path [path], or null.
  WebFile? lookup(String path) => _files[path];

  /// The number of files, with `/`, `/index.html`, and [appPages] counted
  /// once.
  int get length => _files.length - 1 - appPages.length;
}

/// The line the server writes at start about the web app of [directory]
/// (M10-AC5). A missing app is a warning: deploy health checks call only
/// the API, so this line is the first sign of a bad image.
String describeWebApp(
  String directory,
  WebFiles? files, {
  String name = 'Web app',
}) => files == null
    ? 'WARNING $name: no index.html in $directory, so GET / goes on to '
          'Serverpod.'
    : '$name: ${files.length} files from $directory.';

/// The middleware that answers `GET` and `HEAD` for the files of [files]
/// (M10-AC1 to AC5). Every other request goes on to the next handler.
/// dart:io sends no body for `HEAD`. [policy] is the CSP of each answer,
/// by default [webContentSecurityPolicy] (GH36-AC10).
Middleware webApp(
  WebFiles? files, {
  String policy = webContentSecurityPolicy,
}) =>
    (next) => (request) async {
      if (files == null) return next(request);
      final method = request.method;
      if (method != Method.get && method != Method.head) return next(request);
      final file = files.lookup(request.url.path);
      if (file == null) return next(request);
      final headers = Headers.build((h) {
        h['cache-control'] = [file.cacheControl];
        h['etag'] = [file.etag];
        h['content-security-policy'] = [policy];
        h['x-content-type-options'] = ['nosniff'];
        h['referrer-policy'] = ['same-origin'];
      });
      if (_matches(request.headers['if-none-match'], file.etag)) {
        return Response.notModified(headers: headers);
      }
      return Response.ok(
        body: Body.fromData(file.bytes, mimeType: file.mimeType),
        headers: headers,
      );
    };

/// Whether the `If-None-Match` values [values] name [etag] or `*`
/// (RFC 9110 section 13.1.2). A weak `W/` value of the same tag matches
/// too: the comparison for `If-None-Match` is the weak one.
bool _matches(Iterable<String>? values, String etag) {
  if (values == null) return false;
  for (final value in values) {
    for (final part in value.split(',')) {
      final tag = part.trim();
      if (tag == '*' || tag == etag || tag == 'W/$etag') return true;
    }
  }
  return false;
}
