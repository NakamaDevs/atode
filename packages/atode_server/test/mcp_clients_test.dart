import 'dart:io';

import 'package:atode_server/src/handoff/mcp_clients.dart';
import 'package:test/test.dart';

void main() {
  group('client_id URL', () {
    test('GH51-AC4 an https URL with a path is a metadata document', () {
      expect(
        readClientIdUrl('https://app.example/oauth/client.json'),
        Uri.parse('https://app.example/oauth/client.json'),
      );
      expect(readClientIdUrl('https://app.example:443/c'), isNotNull);
    });

    test('GH51-AC5 a URL that is not allowed is refused', () {
      for (final bad in [
        'http://app.example/client.json',
        'https://app.example',
        'https://app.example/',
        'https://app.example/c#part',
        'https://app.example/c?x=1',
        'https://user@app.example/c',
        'https://user:pw@app.example/c',
        'https://app.example:8443/c',
        'https:///c',
        'https://app.example/a/../c',
        'https://app.example/./c',
        'ftp://app.example/c',
        'atode-cli',
        '',
        'https://app.example/${'a' * 600}',
        'https://app.example/c d',
        'https://app.example/c\n',
      ]) {
        expect(readClientIdUrl(bad), isNull, reason: bad);
      }
    });
  });

  group('addresses', () {
    test('GH51-AC6 an address that is not public is refused', () {
      for (final bad in [
        '127.0.0.1',
        '127.255.255.254',
        '::1',
        '10.0.0.5',
        '172.16.0.1',
        '172.31.255.255',
        '192.168.1.1',
        '169.254.169.254',
        '100.64.0.1',
        '100.127.255.255',
        'fc00::1',
        'fd12:3456::1',
        'fe80::1',
        '::ffff:127.0.0.1',
        '::ffff:10.0.0.1',
        '0.0.0.0',
        '::',
        '192.0.2.1',
        '198.51.100.7',
        '203.0.113.9',
        '198.18.0.1',
        '224.0.0.1',
        '255.255.255.255',
        '240.0.0.1',
        '192.0.0.8',
        '2001:db8::1',
        '2002:7f00:1::1',
        '2001::1',
        '64:ff9b::7f00:1',
        'ff02::1',
        'fec0::1',
        '100::1',
      ]) {
        expect(isPublicAddress(InternetAddress(bad)), isFalse, reason: bad);
      }
    });

    test('GH51-AC6 a public address passes', () {
      for (final good in [
        '1.1.1.1',
        '8.8.8.8',
        '172.15.0.1',
        '172.32.0.1',
        '100.63.255.255',
        '100.128.0.1',
        '2606:4700:4700::1111',
        '2a00:1450:4001::64',
        '::ffff:8.8.8.8',
      ]) {
        expect(isPublicAddress(InternetAddress(good)), isTrue, reason: good);
      }
    });
  });

  group('redirect URIs', () {
    test('GH51-AC9 https and loopback URIs follow the rules', () {
      for (final good in [
        'https://app.example/cb',
        'https://app.example:8443/oauth/callback',
        'http://localhost/callback',
        'http://localhost:53000/callback',
        'http://127.0.0.1:1/cb',
        'http://[::1]:8080/callback',
      ]) {
        expect(isRedirectUri(good), isTrue, reason: good);
      }
    });

    test('GH51-AC9 any other URI breaks the rules', () {
      for (final bad in [
        'http://app.example/cb',
        'https://app.example/cb#x',
        'https://app.example/cb?x=1',
        'https://user@app.example/cb',
        'http://localhost/cb?x=1',
        'http://localhost.example/cb',
        'http://127.0.0.2/cb',
        'http://192.168.1.2/cb',
        'myapp://callback',
        'javascript:alert(1)',
        'data:text/html,x',
        'https://',
        '',
        '/callback',
        'https://app.example/${'a' * 600}',
        'https://app.example/c b',
        'http://localhost:0/cb',
        'http://localhost:70000/cb',
      ]) {
        expect(isRedirectUri(bad), isFalse, reason: bad);
      }
    });

    test('GH51-AC11 a loopback URI matches with any port', () {
      const registered = [
        'http://localhost/callback',
        'https://app.example/cb',
      ];
      expect(
        redirectAllowed(registered, 'http://localhost:61234/callback'),
        isTrue,
      );
      expect(redirectAllowed(registered, 'http://localhost/callback'), isTrue);
      expect(
        redirectAllowed([
          'http://localhost:53000/callback',
        ], 'http://localhost:61234/callback'),
        isTrue,
      );
      expect(redirectAllowed(registered, 'https://app.example/cb'), isTrue);
    });

    test('GH51-AC11 a URI that is not registered is refused', () {
      const registered = [
        'http://localhost/callback',
        'https://app.example/cb',
      ];
      for (final bad in [
        'http://localhost:61234/other',
        'http://localhost:61234/callback/',
        'http://127.0.0.1:61234/callback',
        'http://[::1]:61234/callback',
        'https://app.example:8443/cb',
        'https://app.example/cb/',
        'https://app.example/cb?x=1',
        'https://app.example/CB',
        'https://other.example/cb',
        'https://app.example.evil.example/cb',
        'http://localhost:61234/callback#x',
        'http://user@localhost:61234/callback',
        'http://localhost:61234/callback?x=1',
        'myapp://callback',
        '',
      ]) {
        expect(redirectAllowed(registered, bad), isFalse, reason: bad);
      }
    });
  });

  group('metadata document', () {
    final url = Uri.parse('https://app.example/client.json');
    Map<String, Object?> document([Map<String, Object?> change = const {}]) => {
      'client_id': url.toString(),
      'client_name': 'Example app',
      'redirect_uris': ['http://localhost/callback'],
      ...change,
    };

    test('GH51-AC4 a good document gives the name and the redirect URIs', () {
      final client = readClientDocument(url, document());
      expect(client!.name, 'Example app');
      expect(client.redirectUris, ['http://localhost/callback']);
      expect(
        readClientDocument(
          url,
          document({'token_endpoint_auth_method': 'none', 'logo_uri': 'x'}),
        ),
        isNotNull,
      );
    });

    test('GH51-AC4 a redirect URI that Atode does not support is left out', () {
      final client = readClientDocument(
        url,
        document({
          'redirect_uris': ['myapp://cb', 'https://app.example/cb'],
        }),
      );
      expect(client!.redirectUris, ['https://app.example/cb']);
    });

    test('GH51-AC7 a bad document is refused', () {
      for (final bad in <Object?>[
        null,
        'text',
        const <Object?>[],
        document({'client_id': 'https://other.example/client.json'}),
        document({'client_id': 'https://app.example/client.json/'}),
        document({'client_id': null}),
        document({'client_name': null}),
        document({'client_name': ''}),
        document({'client_name': '   '}),
        document({'client_name': 7}),
        document({'client_name': 'a' * 81}),
        document({'client_name': 'Evil\nAtode'}),
        document({'client_name': 'Evil\u202eedotA'}),
        document({'redirect_uris': null}),
        document({'redirect_uris': const <Object?>[]}),
        document({'redirect_uris': 'http://localhost/callback'}),
        document({
          'redirect_uris': ['myapp://cb'],
        }),
        document({
          'redirect_uris': [7],
        }),
        document({
          'redirect_uris': [
            for (var i = 0; i < 11; i++) 'https://app.example/cb$i',
          ],
        }),
        document({'token_endpoint_auth_method': 'client_secret_basic'}),
        document({'token_endpoint_auth_method': 'private_key_jwt'}),
        document({'client_secret': 's'}),
      ]) {
        expect(readClientDocument(url, bad), isNull, reason: '$bad');
      }
    });
  });

  group('registration', () {
    test('GH51-AC9 a good registration gives the name and the URIs', () {
      final client = readRegistration({
        'client_name': 'Example app',
        'redirect_uris': ['http://localhost:8080/callback'],
        'token_endpoint_auth_method': 'none',
        'grant_types': ['authorization_code', 'refresh_token'],
        'response_types': ['code'],
      });
      expect(client.name, 'Example app');
      expect(client.redirectUris, ['http://localhost:8080/callback']);
      expect(
        readRegistration({
          'redirect_uris': ['https://app.example/cb'],
        }).name,
        'MCP client',
      );
    });

    test('GH51-AC9 a bad registration names its error', () {
      String? errorOf(Object? body) {
        try {
          readRegistration(body);
          return null;
        } on RegistrationRefused catch (refused) {
          return refused.error;
        }
      }

      expect(errorOf(null), 'invalid_client_metadata');
      expect(errorOf({'client_name': 'x'}), 'invalid_redirect_uri');
      expect(
        errorOf({'redirect_uris': const <Object?>[]}),
        'invalid_redirect_uri',
      );
      expect(
        errorOf({
          'redirect_uris': ['myapp://cb'],
        }),
        'invalid_redirect_uri',
      );
      expect(
        errorOf({
          'redirect_uris': ['https://app.example/cb', 'http://app.example/cb'],
        }),
        'invalid_redirect_uri',
      );
      expect(
        errorOf({
          'redirect_uris': [
            for (var i = 0; i < 11; i++) 'https://app.example/cb$i',
          ],
        }),
        'invalid_redirect_uri',
      );
      const uris = ['https://app.example/cb'];
      expect(
        errorOf({'redirect_uris': uris, 'client_name': 'a' * 81}),
        'invalid_client_metadata',
      );
      expect(
        errorOf({'redirect_uris': uris, 'client_name': 'a\u0007b'}),
        'invalid_client_metadata',
      );
      expect(
        errorOf({'redirect_uris': uris, 'client_name': 7}),
        'invalid_client_metadata',
      );
      expect(
        errorOf({
          'redirect_uris': uris,
          'token_endpoint_auth_method': 'client_secret_post',
        }),
        'invalid_client_metadata',
      );
      expect(
        errorOf({
          'redirect_uris': uris,
          'grant_types': ['client_credentials'],
        }),
        'invalid_client_metadata',
      );
      expect(
        errorOf({
          'redirect_uris': uris,
          'response_types': ['token'],
        }),
        'invalid_client_metadata',
      );
    });
  });

  group('resource and scope', () {
    final origin = Uri.parse('https://atode.example');

    test('GH51-AC15 the resource is the /mcp URL of the public origin', () {
      expect(mcpResource(origin), 'https://atode.example/mcp');
      expect(
        mcpResource(Uri.parse('http://localhost:8080')),
        'http://localhost:8080/mcp',
      );
    });

    test('GH51-AC15 only the scope links passes', () {
      expect(scopeAllowed(null), isTrue);
      expect(scopeAllowed(''), isTrue);
      expect(scopeAllowed('links'), isTrue);
      expect(scopeAllowed('links links'), isTrue);
      expect(scopeAllowed('links admin'), isFalse);
      expect(scopeAllowed('openid'), isFalse);
    });
  });

  group('tokens', () {
    test('GH51-AC15 an MCP token has its own form', () {
      final access = generateMcpAccessToken();
      expect(access, matches(RegExp(r'^atode_mt_[A-Za-z0-9_-]{43}$')));
      expect(looksLikeMcpAccessToken(access), isTrue);
      expect(looksLikeMcpAccessToken('atode_at_${'a' * 43}'), isFalse);
      expect(looksLikeMcpAccessToken('atode_${'a' * 43}'), isFalse);
      const id = '01234567-89ab-cdef-0123-456789abcdef';
      final refresh = generateMcpRefreshToken(id);
      expect(refresh, startsWith('atode_mr_0123456789abcdef0123456789abcdef'));
      expect(mcpRefreshTokenSessionId(refresh), id);
      expect(
        mcpRefreshTokenSessionId('atode_rt_${refresh.substring(9)}'),
        isNull,
      );
      expect(isDcrClientId(newDcrClientId()), isTrue);
      expect(isDcrClientId('atode-cli'), isFalse);
      expect(isDcrClientId('atode-dcr-short'), isFalse);
    });
  });
}
