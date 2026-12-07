import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// A stub of the two GitHub URLs the sign-in flow calls: the token
/// exchange on the web host and `GET /user` on the API host. One server
/// plays both hosts.
class StubGitHub {
  StubGitHub._(this._server) {
    _server.listen(_handle);
  }

  static Future<StubGitHub> start() async =>
      StubGitHub._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  Uri get url => Uri.parse('http://127.0.0.1:${_server.port}');

  /// The client id and secret the stub accepts.
  static const clientId = 'stub-client-id';
  static const clientSecret = 'stub-client-secret';

  /// The code the stub accepts, and the PKCE challenge it must match.
  String code = 'good-code';
  String? expectedChallenge;
  String? expectedRedirectUri;

  /// The user that `GET /user` returns.
  int userId = 1001;
  String login = 'ada';

  /// When true, the token exchange answers with an OAuth error.
  bool failExchange = false;

  /// What the stub saw, for the tests to check.
  final exchanges = <Map<String, String>>[];

  static const _accessToken = 'stub-access-token';

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    if (request.method == 'POST' &&
        request.uri.path == '/login/oauth/access_token') {
      final form = Uri.splitQueryString(
        await utf8.decoder.bind(request).join(),
      );
      exchanges.add(form);
      final verifier = form['code_verifier'] ?? '';
      final challenge = base64Url
          .encode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');
      final ok =
          !failExchange &&
          request.headers.value('accept') == 'application/json' &&
          form['client_id'] == clientId &&
          form['client_secret'] == clientSecret &&
          form['code'] == code &&
          form['redirect_uri'] == expectedRedirectUri &&
          challenge == expectedChallenge;
      response.write(
        jsonEncode(
          ok
              ? {'access_token': _accessToken, 'token_type': 'bearer'}
              : {'error': 'bad_verification_code'},
        ),
      );
    } else if (request.method == 'GET' && request.uri.path == '/user') {
      if (request.headers.value('authorization') != 'Bearer $_accessToken') {
        response.statusCode = HttpStatus.unauthorized;
        response.write('{"message":"Bad credentials"}');
      } else {
        response.write(jsonEncode({'id': userId, 'login': login}));
      }
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}
