/// GH48-AC4: the stub GitHub of the development stack.
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_e2e/dev_github_stub.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:test/test.dart';

void main() {
  late StubGitHub github;
  late HttpClient client;

  setUp(() async {
    github = await startDevGitHubStub(port: 0);
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await github.close();
  });

  Future<HttpClientResponse> send(
    String method,
    String path, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final request =
        await client.openUrl(method, Uri.parse('${github.url}$path'))
          ..followRedirects = false;
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    return request.close();
  }

  test('GH48-AC4: the stub listens on the loopback interface only', () {
    expect(Uri.parse(github.url).host, '127.0.0.1');
    expect(github.address.isLoopback, isTrue);
  });

  test('GH48-AC4: a full sign-in returns the stack owner', () async {
    final authorize = await send(
      'GET',
      '/login/oauth/authorize?client_id=${StubGitHub.clientId}'
          '&code_challenge_method=S256&state=s1'
          '&redirect_uri=${Uri.encodeQueryComponent('http://localhost:8191/auth/github/callback')}',
    );
    await authorize.drain<void>();
    expect(authorize.statusCode, HttpStatus.found);
    final back = Uri.parse(authorize.headers.value('location')!);
    expect(back.path, '/auth/github/callback');
    expect(back.queryParameters['state'], 's1');

    final exchange = await send(
      'POST',
      '/login/oauth/access_token',
      headers: {'content-type': 'application/x-www-form-urlencoded'},
      body: Uri(
        queryParameters: {
          'client_id': StubGitHub.clientId,
          'client_secret': StubGitHub.clientSecret,
          'code': back.queryParameters['code']!,
          'code_verifier': 'verifier',
        },
      ).query,
    );
    final token =
        (jsonDecode(await utf8.decodeStream(exchange)) as Map)['access_token'];
    expect(token, isA<String>());

    final user = await send(
      'GET',
      '/user',
      headers: {'authorization': 'Bearer $token'},
    );
    expect(user.statusCode, HttpStatus.ok);
    expect(jsonDecode(await utf8.decodeStream(user)), {
      'id': 1,
      'login': 'atode-dev-owner',
    });
  });

  test('GH48-AC4: the stub keeps the rules of the E2E stub', () async {
    final wrongClient = await send(
      'GET',
      '/login/oauth/authorize?client_id=other&code_challenge_method=S256'
          '&redirect_uri=http://localhost/',
    );
    await wrongClient.drain<void>();
    expect(wrongClient.statusCode, HttpStatus.badRequest);
    final noToken = await send('GET', '/user');
    await noToken.drain<void>();
    expect(noToken.statusCode, HttpStatus.unauthorized);
  });
}
