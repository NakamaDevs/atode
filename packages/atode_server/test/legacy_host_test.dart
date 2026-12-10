import 'package:atode_server/src/web/legacy_host.dart';
import 'package:test/test.dart';

void main() {
  final origin = Uri.parse('https://atode.nakamadevs.com');
  const legacy = {'atode-hdd.exe.xyz'};

  Uri? redirect(
    String method,
    String path, {
    String query = '',
    String? host = 'atode-hdd.exe.xyz',
    Set<String> hosts = legacy,
  }) => legacyRedirect(
    method: method,
    path: path,
    query: query,
    host: host,
    legacyHosts: hosts,
    origin: origin,
  );

  group('GH53-AC18: passkey paths on the old name', () {
    test('the app files and the passkey calls do not redirect', () {
      expect(
        redirect('GET', '/.well-known/apple-app-site-association'),
        isNull,
      );
      expect(redirect('GET', '/.well-known/assetlinks.json'), isNull);
      expect(redirect('POST', '/auth/passkey/options'), isNull);
      expect(redirect('POST', '/auth/passkey/sign-in'), isNull);
    });

    test('the hand-off page and the invite page go to the new name', () {
      expect(
        redirect('GET', '/oauth/authorize', query: 'client_id=atode-cli'),
        Uri.parse(
          'https://atode.nakamadevs.com/oauth/authorize?client_id=atode-cli',
        ),
      );
      expect(
        redirect('GET', '/invite'),
        Uri.parse('https://atode.nakamadevs.com/invite'),
      );
    });
  });

  group('GH31-AC2: browser paths on the old name', () {
    test('sign-in start keeps its path and query', () {
      expect(
        redirect('GET', '/auth/github/start', query: 'next=%2F'),
        Uri.parse('https://atode.nakamadevs.com/auth/github/start?next=%2F'),
      );
    });

    test('the web app root and its files', () {
      expect(redirect('GET', '/'), Uri.parse('https://atode.nakamadevs.com/'));
      expect(
        redirect('HEAD', '/main.dart.js'),
        Uri.parse('https://atode.nakamadevs.com/main.dart.js'),
      );
    });

    test('the host is compared without case and without a port', () {
      expect(redirect('GET', '/', host: 'ATODE-HDD.exe.xyz:443'), isNotNull);
    });
  });

  group('GH31-AC3: API calls on the old name stay', () {
    test('an endpoint call', () {
      expect(redirect('POST', '/link'), isNull);
      expect(redirect('POST', '/account'), isNull);
    });

    test('/livez and the websocket paths', () {
      expect(redirect('GET', '/livez'), isNull);
      expect(redirect('GET', '/websocket'), isNull);
      expect(redirect('GET', '/v1/websocket'), isNull);
    });

    test('an OPTIONS preflight', () {
      expect(redirect('OPTIONS', '/link'), isNull);
    });
  });

  test('GH31-AC4: sign-out on the old name redirects, so the POST repeats on '
      'the new name', () {
    expect(
      redirect('POST', '/auth/sign-out'),
      Uri.parse('https://atode.nakamadevs.com/auth/sign-out'),
    );
  });

  group('GH31-AC5: no redirect', () {
    test('with no legacy hosts', () {
      expect(redirect('GET', '/', hosts: const {}), isNull);
    });

    test('for the public host or another host', () {
      expect(redirect('GET', '/', host: 'atode.nakamadevs.com'), isNull);
      expect(redirect('GET', '/', host: 'localhost:8080'), isNull);
      expect(redirect('GET', '/', host: null), isNull);
    });
  });

  group('parseLegacyHosts', () {
    test('reads a comma list, lower case, with no ports or blanks', () {
      expect(parseLegacyHosts(' Atode-HDD.exe.xyz , ,old.example.test:443'), {
        'atode-hdd.exe.xyz',
        'old.example.test',
      });
      expect(parseLegacyHosts(null), isEmpty);
    });
  });
}
