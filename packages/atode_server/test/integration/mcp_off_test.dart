@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/handoff/metadata_fetcher.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// `ATODE_MCP=off`: the server has no remote MCP endpoint and knows no MCP
/// client (GH-51).
void main() {
  late Serverpod pod;
  late HttpClient http;
  var fetches = 0;

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment, 'ATODE_MCP': 'off'},
      metadataFetcher: MetadataFetcher(
        lookup: (host) async {
          fetches++;
          return const [];
        },
      ),
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  Future<({int status, String body, HttpHeaders headers})> send(
    String method,
    String path, {
    String? body,
  }) async {
    final request = await http.openUrl(method, serverUri(pod, path));
    request.followRedirects = false;
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(body);
    }
    final response = await request.close();
    return (
      status: response.statusCode,
      body: await utf8.decoder.bind(response).join(),
      headers: response.headers,
    );
  }

  test('the MCP routes are not there', () async {
    final mcp = await send('POST', '/mcp', body: '{}');
    expect(mcp.status, isNot(HttpStatus.ok));
    expect(mcp.headers.value('www-authenticate'), isNull);
    for (final path in [
      '/.well-known/oauth-protected-resource',
      '/.well-known/oauth-protected-resource/mcp',
    ]) {
      expect((await send('GET', path)).status, HttpStatus.notFound);
    }
    final register = await send(
      'POST',
      '/oauth/register',
      body: jsonEncode({
        'redirect_uris': ['http://localhost/callback'],
      }),
    );
    expect(register.status, isNot(HttpStatus.created));
  });

  test('the metadata names no registration, and a client_id URL is '
      'refused with no fetch', () async {
    final metadata = jsonDecode(
      (await send('GET', '/.well-known/oauth-authorization-server')).body,
    ) as Map<String, Object?>;
    expect(metadata.containsKey('registration_endpoint'), isFalse);
    expect(
      metadata.containsKey('client_id_metadata_document_supported'),
      isFalse,
    );
    expect(metadata['grant_types_supported'], ['authorization_code']);
    final page = await send(
      'GET',
      Uri(
        path: '/oauth/authorize',
        queryParameters: {
          'client_id': 'https://client.example/oauth/client.json',
          'redirect_uri': 'http://localhost:53124/callback',
          'state': 's',
          'response_type': 'code',
          'code_challenge': 'A' * 43,
          'code_challenge_method': 'S256',
        },
      ).toString(),
    );
    expect(page.status, HttpStatus.badRequest);
    expect(fetches, 0);
    final token = await send('POST', '/oauth/token');
    expect(token.status, HttpStatus.badRequest);
  });
}
