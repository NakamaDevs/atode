import 'package:atode_server/src/web/gzip_answers.dart';
import 'package:test/test.dart';

void main() {
  group('GH79-AC2: Accept-Encoding asks for gzip', () {
    test('gzip, x-gzip, and * ask for it', () {
      for (final value in [
        'gzip',
        'GZIP',
        'gzip, deflate, br',
        'br;q=1.0, gzip;q=0.8',
        'x-gzip',
        '*',
        'br, *;q=0.1',
      ]) {
        expect(acceptsGzip([value]), isTrue, reason: value);
      }
      expect(acceptsGzip(['deflate', 'gzip']), isTrue);
    });

    test('no header, identity, other codings, and q=0 do not', () {
      for (final value in <String>[
        '',
        'identity',
        'br',
        'deflate, br',
        'gzip;q=0',
        'gzip; q=0.000',
        'gzip;q=0, *',
        '*;q=0',
      ]) {
        expect(acceptsGzip([value]), isFalse, reason: value);
      }
      expect(acceptsGzip(null), isFalse);
    });
  });

  group('GH-79 decision 4: the compressible types', () {
    test('text types are compressed', () {
      for (final type in [
        'text/html',
        'text/css',
        'text/plain',
        'application/json',
        'application/javascript',
        'application/xml',
        'image/svg+xml',
        'application/manifest+json',
        'application/problem+json',
      ]) {
        expect(isCompressible(type), isTrue, reason: type);
      }
    });

    test('fonts, images, and other binaries are not', () {
      for (final type in [
        'font/ttf',
        'font/woff2',
        'image/png',
        'application/octet-stream',
        'application/zip',
        'text/event-stream',
        null,
      ]) {
        expect(isCompressible(type), isFalse, reason: '$type');
      }
    });
  });
}
