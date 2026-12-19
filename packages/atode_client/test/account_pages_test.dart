import 'package:atode_client/atode_client.dart';
import 'package:test/test.dart';

void main() {
  group('accountDeletionPage: the web page that deletes an account', () {
    test('is /delete-account on the server of the app', () {
      for (final server in [
        'https://atode.example.test',
        'https://atode.example.test/',
      ]) {
        expect(
          '${accountDeletionPage(server)}',
          'https://atode.example.test/delete-account',
          reason: server,
        );
      }
    });

    test('keeps a self-hosted server with a port or a path', () {
      expect(
        '${accountDeletionPage('http://127.0.0.1:8190')}',
        'http://127.0.0.1:8190/delete-account',
      );
      expect(
        '${accountDeletionPage('https://example.test/atode/')}',
        'https://example.test/atode/delete-account',
      );
    });

    test('drops a query and a fragment of the server address', () {
      expect(
        '${accountDeletionPage('https://example.test/?x=1#y')}',
        'https://example.test/delete-account',
      );
    });

    test('refuses an address that is not http or https', () {
      for (final server in ['', 'ftp://example.test', 'javascript:alert(1)']) {
        expect(
          () => accountDeletionPage(server),
          throwsFormatException,
          reason: server,
        );
      }
    });
  });
}
