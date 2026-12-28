import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:test/test.dart';

void main() {
  group('GH132-AC2: parseNewServerUrl', () {
    test('accepts https, and http on this computer', () {
      for (final (raw, url) in [
        ('https://atode.example', 'https://atode.example/'),
        ('HTTPS://atode.example/', 'https://atode.example/'),
        ('http://localhost:8080', 'http://localhost:8080/'),
        ('http://LOCALHOST:8080/', 'http://localhost:8080/'),
        ('http://127.0.0.1:8080/', 'http://127.0.0.1:8080/'),
        ('http://[::1]:8080/', 'http://[::1]:8080/'),
        ('http://localhost:8080/atode', 'http://localhost:8080/atode/'),
        ('https://home.example:8443/a/b', 'https://home.example:8443/a/b/'),
        ('https://192.0.2.10:8443', 'https://192.0.2.10:8443/'),
        // Dart and Chrome read a backslash as a slash: the host stays
        // localhost.
        (r'http://localhost\@evil.example/', 'http://localhost/@evil.example/'),
      ]) {
        expect(parseNewServerUrl(raw), url, reason: raw);
      }
    });

    test('refuses http to another computer, also with a name that looks '
        'local', () {
      for (final raw in [
        'http://atode.example/',
        'http://192.0.2.10:8190',
        'http://localhost.atode.example/',
        'http://127.0.0.1.atode.example/',
        'http://localhost%2eatode.example/',
        'http://localhost./',
        'http://atode.example:443/localhost/',
        'http://0.0.0.0:8080/',
        'http://[::ffff:192.0.2.10]/',
      ]) {
        expect(
          () => parseNewServerUrl(raw),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('Use https'),
            ),
          ),
          reason: raw,
        );
      }
    });

    test('keeps the other rules of a server URL', () {
      for (final raw in [
        '',
        'ftp://x',
        'https://a@b.example/',
        'https://b/?q',
        'http://localhost@evil.example/',
        'http://localhost#@evil.example/',
      ]) {
        expect(() => parseNewServerUrl(raw), throwsFormatException);
      }
    });
  });
}
