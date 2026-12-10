import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

void main() {
  test('GH53-AC25 a redirect with a query that is not valid text is not '
      'an answer', () {
    final request = HandoffRequest.create(
      serverUrl: 'https://atode.example/',
      clientId: HandoffClients.cli,
      redirectUri: 'http://127.0.0.1:49152/callback',
      label: 'x',
    );
    expect(
      () => request.readRedirect(
        Uri.parse('http://127.0.0.1:49152/callback?state=%ff'),
      ),
      throwsA(
        isA<HandoffException>().having(
          (e) => e.failure,
          'failure',
          HandoffFailure.failed,
        ),
      ),
    );
  });

  const redirect = 'http://127.0.0.1:49152/callback';
  const issuer = 'https://atode.example';

  HandoffRequest request({int seed = 1, String? installationId}) =>
      HandoffRequest.create(
        serverUrl: 'https://atode.example/',
        clientId: HandoffClients.cli,
        redirectUri: redirect,
        label: 'Work laptop',
        installationId: installationId,
        random: Random(seed),
      );

  Uri back(HandoffRequest r, Map<String, String> parameters) => Uri.parse(
    redirect,
  ).replace(queryParameters: {'state': r.state, 'iss': issuer, ...parameters});

  Matcher fails(HandoffFailure failure) => throwsA(
    isA<HandoffException>().having((e) => e.failure, 'failure', failure),
  );

  group('GH53-AC31 the authorize URL', () {
    test('has PKCE S256, a state, and the client', () {
      final r = request(installationId: 'installation-1');
      final query = r.authorizeUrl.queryParameters;
      expect(r.authorizeUrl.origin, issuer);
      expect(r.authorizeUrl.path, '/oauth/authorize');
      expect(query['response_type'], 'code');
      expect(query['client_id'], 'atode-cli');
      expect(query['redirect_uri'], redirect);
      expect(query['state'], r.state);
      expect(query['code_challenge_method'], 'S256');
      expect(
        query['code_challenge'],
        base64Url
            .encode(sha256.convert(ascii.encode(r.verifier)).bytes)
            .replaceAll('=', ''),
      );
      expect(query['label'], 'Work laptop');
      expect(query['installation_id'], 'installation-1');
      // The verifier is never in the URL.
      expect('${r.authorizeUrl}', isNot(contains(r.verifier)));
      expect(r.state, hasLength(43));
      expect(r.verifier, hasLength(43));
    });

    test('a stored request reads back, and other JSON does not', () {
      final r = request(installationId: 'installation-1');
      final back = HandoffRequest.fromJson(r.toJson())!;
      expect(back.state, r.state);
      expect(back.verifier, r.verifier);
      expect(back.authorizeUrl, r.authorizeUrl);
      expect(back.redirectUri, r.redirectUri);
      expect(back.issuer, r.issuer);
      expect(HandoffRequest.fromJson(null), isNull);
      expect(HandoffRequest.fromJson({...r.toJson()}..remove('state')), isNull);
      expect(HandoffRequest.fromJson({...r.toJson(), 'verifier': 1}), isNull);
    });

    test('each request has its own state and verifier', () {
      final a = request();
      final b = request(seed: 2);
      expect(a.state, isNot(b.state));
      expect(a.verifier, isNot(b.verifier));
      expect(a.state, isNot(a.verifier));
      expect(
        a.authorizeUrl.queryParameters.containsKey('installation_id'),
        isFalse,
      );
    });
  });

  group('GH53-AC31 the returned URL', () {
    test('gives the code', () {
      final r = request();
      expect(r.readRedirect(back(r, {'code': 'the-code'})), 'the-code');
    });

    test('a wrong or missing state fails', () {
      final r = request();
      expect(
        () => r.readRedirect(back(r, {'code': 'c', 'state': 'other'})),
        fails(HandoffFailure.failed),
      );
      expect(
        () => r.readRedirect(
          Uri.parse('$redirect?code=c&iss=${Uri.encodeComponent(issuer)}'),
        ),
        fails(HandoffFailure.failed),
      );
    });

    test('a wrong or missing issuer fails', () {
      final r = request();
      expect(
        () => r.readRedirect(
          back(r, {'code': 'c', 'iss': 'https://evil.example'}),
        ),
        fails(HandoffFailure.failed),
      );
      expect(
        () => r.readRedirect(Uri.parse('$redirect?code=c&state=${r.state}')),
        fails(HandoffFailure.failed),
      );
    });

    test('access_denied is "denied", and another error is "failed"', () {
      final r = request();
      expect(
        () => r.readRedirect(back(r, {'error': 'access_denied'})),
        fails(HandoffFailure.denied),
      );
      expect(
        () => r.readRedirect(back(r, {'error': 'invalid_request'})),
        fails(HandoffFailure.failed),
      );
    });

    test('an error with a wrong state is "failed", not "denied"', () {
      final r = request();
      expect(
        () => r.readRedirect(
          back(r, {'error': 'access_denied', 'state': 'other'}),
        ),
        fails(HandoffFailure.failed),
      );
    });

    test('another address or no code fails', () {
      final r = request();
      expect(() => r.readRedirect(back(r, {})), fails(HandoffFailure.failed));
      expect(
        () => r.readRedirect(
          Uri.parse('http://127.0.0.1:49153/callback').replace(
            queryParameters: {'code': 'c', 'state': r.state, 'iss': issuer},
          ),
        ),
        fails(HandoffFailure.failed),
      );
    });

    test('the messages are for the person', () {
      expect(
        const HandoffException(HandoffFailure.denied).message,
        contains('Not invited'),
      );
      expect(
        const HandoffException(HandoffFailure.failed).message,
        'Sign-in failed.',
      );
      expect(
        '${const HandoffException(HandoffFailure.failed)}',
        'HandoffException(failed)',
      );
    });
  });

  group('GH53-AC32 the exchange', () {
    final refresh = 'atode_rt_${'a' * 32}${'B' * 43}';
    String good() => jsonEncode({
      'access_token': 'atode_at_access',
      'refresh_token': refresh,
      'token_type': 'Bearer',
      'expires_in': 3600,
      'account_name': 'Ada',
    });

    test('posts the code and the verifier, and returns the pair', () async {
      final r = request();
      late Uri url;
      late Map<String, String> form;
      final result = await r.exchange('the-code', (to, body) async {
        url = to;
        form = body;
        return (status: 200, body: good());
      }, clock: () => DateTime.utc(2026, 12, 10, 12));
      expect('$url', 'https://atode.example/oauth/token');
      expect(form, {
        'grant_type': 'authorization_code',
        'code': 'the-code',
        'code_verifier': r.verifier,
        'redirect_uri': redirect,
        'client_id': 'atode-cli',
      });
      expect(result.accountName, 'Ada');
      expect(result.credential.token, refresh);
      expect(result.credential.accessToken, 'atode_at_access');
      expect(result.credential.accessUntil, DateTime.utc(2026, 12, 10, 13));
      expect(result.credential.rotates, isTrue);
    });

    test('a refused code fails, and an answer with no pair fails', () async {
      final r = request();
      await expectLater(
        r.exchange(
          'c',
          (_, _) async => (status: 400, body: '{"error":"invalid_grant"}'),
        ),
        fails(HandoffFailure.failed),
      );
      for (final body in [
        'not json',
        '[]',
        '{"access_token":"a"}',
        jsonEncode({...jsonDecode(good()) as Map, 'refresh_token': 'short'}),
        jsonEncode({...jsonDecode(good()) as Map, 'token_type': 'mac'}),
      ]) {
        await expectLater(
          r.exchange('c', (_, _) async => (status: 200, body: body)),
          fails(HandoffFailure.failed),
          reason: body,
        );
      }
    });

    test('no answer or a server error is a network failure', () async {
      final r = request();
      await expectLater(
        r.exchange('c', (_, _) async => throw Exception('offline')),
        fails(HandoffFailure.network),
      );
      await expectLater(
        r.exchange('c', (_, _) async => (status: 503, body: '')),
        fails(HandoffFailure.network),
      );
    });
  });

  group('GH53-AC32 revoke', () {
    test('posts the token and reads the status', () async {
      late Uri url;
      late Map<String, String> form;
      final ok = await revokeDevice('https://atode.example/', 'the-token', (
        to,
        body,
      ) async {
        url = to;
        form = body;
        return (status: 200, body: '{}');
      });
      expect(ok, isTrue);
      expect('$url', 'https://atode.example/oauth/revoke');
      expect(form, {'token': 'the-token'});
    });

    test('is false when the server does not confirm', () async {
      expect(
        await revokeDevice(
          'https://atode.example/',
          't',
          (_, _) async => (status: 500, body: ''),
        ),
        isFalse,
      );
      expect(
        await revokeDevice(
          'https://atode.example/',
          't',
          (_, _) async => throw Exception('offline'),
        ),
        isFalse,
      );
    });
  });
}
