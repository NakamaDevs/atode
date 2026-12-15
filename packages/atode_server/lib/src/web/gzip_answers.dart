import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

/// The smallest body that [gzipAnswers] compresses (GH-79 decision 5).
const gzipMinBytes = 1024;

/// The middleware that compresses an answer with gzip when the request
/// asks for it and the answer gains from it (GH-79).
///
/// It compresses only a body that is in memory, of a type that
/// [isCompressible] names, of at least [minBytes]. A streamed body, such
/// as an MCP event stream, goes out as it is. Each answer that it could
/// compress gets `Vary: Accept-Encoding`, so a cache keeps the two forms
/// apart. A compressed answer with an `ETag` gets the weak form of it.
Middleware gzipAnswers({int minBytes = gzipMinBytes}) =>
    (next) => (request) async {
      final result = await next(request);
      if (result is! Response) return result;
      final body = result.body;
      final bytes = body.bytes;
      final status = result.statusCode;
      if (bytes == null ||
          bytes.length < minBytes ||
          status == 204 ||
          status == 304 ||
          request.method == Method.head ||
          result.headers['content-encoding'] != null ||
          !isCompressible(_mimeOf(body))) {
        return result;
      }
      final vary = _withVary(result.headers['vary']);
      if (!acceptsGzip(request.headers['accept-encoding'])) {
        return result.copyWith(
          headers: result.headers.transform((h) => h['vary'] = vary),
        );
      }
      final packed = Uint8List.fromList(gzip.encode(bytes));
      if (packed.length >= bytes.length) {
        return result.copyWith(
          headers: result.headers.transform((h) => h['vary'] = vary),
        );
      }
      return result.copyWith(
        body: Body(bytes: packed, bodyType: body.bodyType),
        headers: result.headers.transform((h) {
          h['content-encoding'] = ['gzip'];
          h['vary'] = vary;
          final etag = h['etag']?.firstOrNull;
          if (etag != null && !etag.startsWith('W/')) h['etag'] = ['W/$etag'];
        }),
      );
    };

/// The `Vary` values of an answer, with `Accept-Encoding` added once.
List<String> _withVary(Iterable<String>? values) {
  final all = [...?values];
  final named = all
      .expand((v) => v.split(','))
      .map((v) => v.trim().toLowerCase())
      .any((v) => v == 'accept-encoding' || v == '*');
  return named ? all : [...all, 'Accept-Encoding'];
}

/// The `type/subtype` of [body], in lower case, or null.
String? _mimeOf(Body body) {
  final type = body.bodyType?.mimeType;
  return type == null
      ? null
      : '${type.primaryType}/${type.subType}'.toLowerCase();
}

/// Whether the `Accept-Encoding` values [values] accept gzip (GH79-AC2):
/// `gzip`, `x-gzip`, or `*`, with a `q` above 0. A `gzip` entry wins over
/// `*`, so `gzip;q=0, *` refuses gzip. No header refuses it.
bool acceptsGzip(Iterable<String>? values) {
  if (values == null) return false;
  double? gzipQ;
  double? anyQ;
  for (final value in values) {
    for (final part in value.split(',')) {
      final fields = part.split(';');
      final name = fields.first.trim().toLowerCase();
      if (name.isEmpty) continue;
      var q = 1.0;
      for (final field in fields.skip(1)) {
        final pair = field.split('=');
        if (pair.length == 2 && pair[0].trim().toLowerCase() == 'q') {
          q = double.tryParse(pair[1].trim()) ?? 0;
        }
      }
      if (name == 'gzip' || name == 'x-gzip') {
        gzipQ = q;
      } else if (name == '*') {
        anyQ = q;
      }
    }
  }
  final q = gzipQ ?? anyQ;
  return q != null && q > 0;
}

/// Whether gzip makes a body of the media type [type] smaller: text, JSON,
/// JavaScript, XML, and SVG (GH-79 decision 4). An event stream is text,
/// but it goes out as it comes, so it is not compressed.
bool isCompressible(String? type) {
  if (type == null) return false;
  final mime = type.split(';').first.trim().toLowerCase();
  if (mime == 'text/event-stream') return false;
  if (mime.startsWith('text/')) return true;
  if (mime.endsWith('+json') || mime.endsWith('+xml')) return true;
  return const {
    'application/json',
    'application/javascript',
    'application/xml',
  }.contains(mime);
}
