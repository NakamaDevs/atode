/// A stub GitHub for the M8 sign-in E2E (M8-AC22).
///
/// Real GitHub sign-in cannot be automated, so the browser goes through this
/// stub instead. One local server plays the three GitHub URLs the flow
/// uses: the authorize page (it redirects back at once, as GitHub does after
/// the user approves), the token exchange, and `GET /user`. The server under
/// test reaches it through `ATODE_GITHUB_WEB_URL` and `ATODE_GITHUB_API_URL`,
/// which only the test and development run modes accept.
library;

import 'dart:convert';
import 'dart:io';

final class StubGitHub {
  StubGitHub._(this._server) {
    _server.listen(_handle);
  }

  /// Starts the stub on [port] of the loopback interface; 0 picks a free
  /// port.
  static Future<StubGitHub> start({int port = 0}) async =>
      StubGitHub._(await HttpServer.bind(InternetAddress.loopbackIPv4, port));

  final HttpServer _server;

  /// The address that the stub listens on.
  InternetAddress get address => _server.address;

  /// The base URL of both stub hosts.
  String get url => 'http://127.0.0.1:${_server.port}';

  static const clientId = 'e2e-stub-client-id';
  static const clientSecret = 'e2e-stub-client-secret';
  static const _code = 'e2e-stub-code';
  static const _accessToken = 'e2e-stub-access-token';

  /// The GitHub user that the next sign-in returns.
  int userId = 1;
  String login = 'atode-e2e-owner';

  /// The environment that points the server at this stub.
  Map<String, String> get serverEnvironment => {
    'ATODE_GITHUB_WEB_URL': url,
    'ATODE_GITHUB_API_URL': url,
    'SERVERPOD_PASSWORD_githubClientId': clientId,
    'SERVERPOD_PASSWORD_githubClientSecret': clientSecret,
  };

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path;
    if (request.method == 'GET' && path == '/login/oauth/authorize') {
      final query = request.uri.queryParameters;
      if (query['client_id'] != clientId ||
          query['code_challenge_method'] != 'S256') {
        response.statusCode = HttpStatus.badRequest;
      } else {
        final back = Uri.parse(query['redirect_uri']!).replace(
          queryParameters: {'code': _code, 'state': query['state'] ?? ''},
        );
        response
          ..statusCode = HttpStatus.found
          ..headers.set(HttpHeaders.locationHeader, '$back');
      }
    } else if (request.method == 'POST' &&
        path == '/login/oauth/access_token') {
      final form = Uri.splitQueryString(
        await utf8.decoder.bind(request).join(),
      );
      final ok =
          form['client_id'] == clientId &&
          form['client_secret'] == clientSecret &&
          form['code'] == _code &&
          (form['code_verifier'] ?? '').isNotEmpty;
      response.headers.contentType = ContentType.json;
      response.write(
        jsonEncode(
          ok
              ? {'access_token': _accessToken, 'token_type': 'bearer'}
              : {'error': 'bad_verification_code'},
        ),
      );
    } else if (request.method == 'GET' && path == '/user') {
      response.headers.contentType = ContentType.json;
      if (request.headers.value('authorization') != 'Bearer $_accessToken') {
        response.statusCode = HttpStatus.unauthorized;
      } else {
        response.write(jsonEncode({'id': userId, 'login': login}));
      }
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}
