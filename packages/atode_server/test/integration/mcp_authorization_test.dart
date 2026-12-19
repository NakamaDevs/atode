@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart' as api;
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/device_sessions.dart';
import 'package:atode_server/src/auth/github_sign_in.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/handoff/mcp_client_store.dart';
import 'package:atode_server/src/handoff/metadata_fetcher.dart';
import 'package:atode_server/src/handoff/sign_in_routes.dart';
import 'package:atode_server/src/passkeys/passkeys.dart';
import 'package:atode_server/src/passkeys/webauthn.dart';
import 'package:crypto/crypto.dart';
import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/streamable_http.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session, UuidValue;
import 'package:test/test.dart';

import '../test_tools/soft_authenticator.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';
import 'test_tools/stub_github.dart';

typedef Reply = ({
  int status,
  Uri? location,
  List<Cookie> cookies,
  String body,
  HttpHeaders headers,
});

const cimdId = 'https://client.example/oauth/client.json';
const loopback = 'http://localhost:53124/callback';
const verifier = 'v-0123456789-0123456789-0123456789-0123456789';

void main() {
  late StubGitHub github;
  late Serverpod pod;
  late HttpClient http;
  late Uri server;
  late HttpServer documents;
  final warnings = <String>[];
  final guardLines = <String>[];

  /// The documents of `client.example`, by path, and how many times the
  /// server got each.
  final served = <String, Object?>{};
  final fetched = <String>[];

  /// The clock of the fetch limit. Each test starts in a new window.
  var fetchClock = DateTime.utc(2026, 12, 14);

  setUpAll(() async {
    github = await StubGitHub.start();
    documents = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    documents.listen((request) async {
      fetched.add(request.uri.path);
      final document = served[request.uri.path];
      final response = request.response;
      if (document == null) {
        response.statusCode = HttpStatus.notFound;
      } else {
        response.headers.contentType = ContentType.json;
        response.write(document is String ? document : jsonEncode(document));
      }
      await response.close();
    });
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_AUTH_FAILURES': '1000/600',
      },
      signInConfig: (publicOrigin) => GitHubSignInConfig(
        clientId: StubGitHub.clientId,
        clientSecret: StubGitHub.clientSecret,
        webBase: github.url,
        apiBase: github.url,
        allowedIds: const {1001},
        publicOrigin: publicOrigin,
      ),
      signInWarning: warnings.add,
      guardLog: guardLines.add,
      metadataFetcher: MetadataFetcher(
        lookup: (host) async => [
          InternetAddress(
            host == 'client.example' ? '93.184.216.34' : '10.0.0.5',
          ),
        ],
        open: (address, port, host) =>
            Socket.connect(InternetAddress.loopbackIPv4, documents.port),
        clock: () => fetchClock,
      ),
    );
    server = serverUri(pod, '');
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    await github.close();
    await documents.close(force: true);
  });

  String origin() => 'http://localhost:${pod.server.port}';

  setUp(() async {
    await resetAccounts(pod);
    final session = await pod.createSession();
    try {
      await session.db.unsafeExecute('DELETE FROM oauth_client');
    } finally {
      await session.close();
    }
    github
      ..userId = 1001
      ..login = 'ada'
      ..failExchange = false
      ..exchanges.clear();
    fetchClock = fetchClock.add(const Duration(minutes: 11));
    warnings.clear();
    guardLines.clear();
    fetched.clear();
    served
      ..clear()
      ..['/oauth/client.json'] = {
        'client_id': cimdId,
        'client_name': 'Example assistant',
        'redirect_uris': [
          'http://localhost/callback',
          'https://client.example/cb',
        ],
      };
  });

  String challengeOf(String text) => base64Url
      .encode(sha256.convert(ascii.encode(text)).bytes)
      .replaceAll('=', '');

  Future<T> withSession<T>(Future<T> Function(Session s) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<Reply> send(
    String method,
    String pathAndQuery, {
    Object? json,
    Map<String, String>? form,
    List<Cookie> cookies = const [],
    String? from,
    bool sendOrigin = true,
    Map<String, String> headers = const {},
  }) async {
    final request = await http.openUrl(method, server.resolve(pathAndQuery));
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    request.cookies.addAll([for (final c in cookies) Cookie(c.name, c.value)]);
    if (method == 'POST' && sendOrigin) {
      request.headers.set('origin', from ?? origin());
    }
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(json)));
    } else if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.add(utf8.encode(Uri(queryParameters: form).query));
    }
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    final location = response.headers.value(HttpHeaders.locationHeader);
    return (
      status: response.statusCode,
      location: location == null ? null : Uri.parse(location),
      cookies: response.cookies,
      body: body,
      headers: response.headers,
    );
  }

  Map<String, Object?> jsonOf(Reply reply) =>
      jsonDecode(reply.body) as Map<String, Object?>;

  Cookie? cookie(Reply reply, String name) =>
      reply.cookies.where((c) => c.name == name).firstOrNull;

  SoftAuthenticator device({int seed = 1}) =>
      SoftAuthenticator(rpId: 'localhost', origin: origin(), seed: seed);

  Future<String> invite({UuidValue? accountId, Duration? lifetime}) =>
      withSession(
        (s) async => (await Passkeys(s).createInvite(
          note: 'test',
          accountId: accountId,
          lifetime: lifetime ?? inviteLifetime,
        )).code,
      );

  /// Registers a passkey of [authenticator] with [grant], the JSON members
  /// that name the grant.
  Future<Reply> register(
    SoftAuthenticator authenticator,
    Map<String, Object?> grant, {
    List<Cookie> cookies = const [],
  }) async {
    final options = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'register', ...grant},
      cookies: cookies,
    );
    if (options.status != HttpStatus.ok) return options;
    final json = jsonOf(options);
    final user = json['user']! as Map<String, Object?>;
    final made = authenticator.create(
      json['challenge']! as String,
      userHandle: base64UrlBytes(user['id']! as String)!,
    );
    return send(
      'POST',
      '/auth/passkey/register',
      json: {
        'clientDataJSON': base64UrlNoPad(made.clientDataJson),
        'attestationObject': base64UrlNoPad(made.attestationObject),
        'label': 'Test key',
      },
      cookies: cookies,
    );
  }

  /// Signs in with [authenticator]. With [handoff], for the pending
  /// request of that cookie.
  Future<Reply> signIn(
    SoftAuthenticator authenticator, {
    Cookie? handoff,
    String Function(String challenge)? challenge,
  }) async {
    final cookies = [?handoff];
    final options = await send(
      'POST',
      '/auth/passkey/options',
      json: {'purpose': 'sign-in', if (handoff != null) 'handoff': true},
      cookies: cookies,
    );
    if (options.status != HttpStatus.ok) return options;
    final sent = jsonOf(options)['challenge']! as String;
    final answer = authenticator.get(challenge?.call(sent) ?? sent);
    return send(
      'POST',
      '/auth/passkey/sign-in',
      json: {
        'id': base64UrlNoPad(authenticator.credentialId),
        'clientDataJSON': base64UrlNoPad(answer.clientDataJson),
        'authenticatorData': base64UrlNoPad(answer.authenticatorData),
        'signature': base64UrlNoPad(answer.signature),
        'userHandle': base64UrlNoPad(authenticator.userHandle),
      },
      cookies: cookies,
    );
  }

  /// A new account with one passkey, made through an invite.
  Future<({SoftAuthenticator key, Cookie session, String recoveryCode})>
  newAccount({int seed = 1, String name = 'Ada'}) async {
    final key = device(seed: seed);
    final reply = await register(key, {
      'invite': await invite(),
      'displayName': name,
    });
    expect(reply.status, HttpStatus.ok, reason: reply.body);
    return (
      key: key,
      session: cookie(reply, sessionCookie)!,
      recoveryCode: jsonOf(reply)['recoveryCode']! as String,
    );
  }

  String resource() => '${origin()}/mcp';

  Future<Reply> authorize({
    String clientId = cimdId,
    String? redirectUri = loopback,
    String? state = 'state-1',
    String? method = 'S256',
    String? responseType = 'code',
    String? resource,
    String? scope,
    Map<String, String> headers = const {},
  }) => send(
    'GET',
    Uri(
      path: '/oauth/authorize',
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': ?redirectUri,
        'state': ?state,
        'response_type': ?responseType,
        'code_challenge': challengeOf(verifier),
        'code_challenge_method': ?method,
        'resource': ?resource,
        'scope': ?scope,
      },
    ).toString(),
    headers: headers,
  );

  Future<Reply> token(
    String code, {
    String codeVerifier = verifier,
    String redirectUri = loopback,
    String clientId = cimdId,
    String? resource,
  }) => send(
    'POST',
    '/oauth/token',
    sendOrigin: false,
    form: {
      'grant_type': 'authorization_code',
      'code': code,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'client_id': clientId,
      'resource': ?resource,
    },
  );

  Future<Reply> refresh(String refreshToken, {String clientId = cimdId}) =>
      send(
        'POST',
        '/oauth/token',
        sendOrigin: false,
        form: {
          'grant_type': 'refresh_token',
          'refresh_token': refreshToken,
          'client_id': clientId,
        },
      );

  /// The consent page of the flow [flow], and its form value.
  Future<({Reply page, String form})> consent(Cookie flow) async {
    final page = await send('GET', '/oauth/consent', cookies: [flow]);
    expect(page.status, HttpStatus.ok, reason: page.body);
    return (
      page: page,
      form: RegExp('data-consent="([^"]+)"').firstMatch(page.body)![1]!,
    );
  }

  /// Runs the sign-in of an MCP client with a passkey and Allow, up to the
  /// redirect to the client.
  Future<Uri> allowed(
    SoftAuthenticator key, {
    String clientId = cimdId,
    String redirectUri = loopback,
  }) async {
    final page = await authorize(clientId: clientId, redirectUri: redirectUri);
    expect(page.status, HttpStatus.ok, reason: page.body);
    final flow = cookie(page, handoffCookie)!;
    final signed = await signIn(key, handoff: flow);
    expect(signed.status, HttpStatus.ok, reason: signed.body);
    expect(jsonOf(signed)['redirect'], '/oauth/consent');
    final shown = await consent(flow);
    final allow = await send(
      'POST',
      '/oauth/consent',
      json: {'allow': true, 'consent': shown.form},
      cookies: [flow],
    );
    expect(allow.status, HttpStatus.ok, reason: allow.body);
    return Uri.parse(jsonOf(allow)['redirect']! as String);
  }

  /// The tokens of a new MCP session of [key].
  Future<({String access, String refresh})> mcpSession(
    SoftAuthenticator key, {
    String clientId = cimdId,
  }) async {
    final redirect = await allowed(key, clientId: clientId);
    final reply = await token(
      redirect.queryParameters['code']!,
      clientId: clientId,
    );
    expect(reply.status, HttpStatus.ok, reason: reply.body);
    final json = jsonOf(reply);
    return (
      access: json['access_token']! as String,
      refresh: json['refresh_token']! as String,
    );
  }

  Future<String> registered({
    List<String> redirectUris = const ['http://localhost/callback'],
    String name = 'Registered app',
  }) async {
    final reply = await send(
      'POST',
      '/oauth/register',
      sendOrigin: false,
      json: {'client_name': name, 'redirect_uris': redirectUris},
    );
    expect(reply.status, HttpStatus.created, reason: reply.body);
    return jsonOf(reply)['client_id']! as String;
  }

  /// One POST to /mcp with no MCP client.
  Future<Reply> postMcp({
    String? bearer,
    String? from,
    Object? json,
    String method = 'POST',
  }) => send(
    method,
    '/mcp',
    json:
        json ??
        {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/list',
          'params': {
            '_meta': {
              'io.modelcontextprotocol/protocolVersion': '2026-07-28',
              'io.modelcontextprotocol/clientInfo': {
                'name': 'test',
                'version': '0.0.0',
              },
              'io.modelcontextprotocol/clientCapabilities': <String, Object?>{},
            },
          },
        },
    sendOrigin: from != null,
    from: from,
    headers: {
      'authorization': ?(bearer == null ? null : 'Bearer $bearer'),
      'accept': 'application/json, text/event-stream',
      'mcp-protocol-version': '2026-07-28',
      'mcp-method': 'tools/list',
    },
  );

  /// Runs [body] with an MCP client that sends [accessToken] to /mcp.
  Future<T> withMcp<T>(
    String accessToken,
    Future<T> Function(ServerConnection connection) body,
  ) async {
    final client = MCPClient(Implementation(name: 'test', version: '0.0.0'));
    const version = ProtocolVersion.v2026_07_28;
    final connection = client.connectServer(
      streamableHttpClientChannel(
        serverUri(pod, '/mcp'),
        protocolVersion: version,
        clientCapabilities: client.capabilities,
        clientInfo: client.implementation,
        headers: {'authorization': 'Bearer $accessToken'},
      ),
    )..protocolVersion = version;
    try {
      await connection.discover(
        protocolVersion: version,
        capabilities: client.capabilities,
        clientInfo: client.implementation,
      );
      return await body(connection);
    } finally {
      await client.shutdown();
    }
  }

  Future<Map<String, Object?>> call(
    ServerConnection connection,
    String tool,
    Map<String, Object?> arguments,
  ) async {
    final result = await connection.callTool(
      CallToolRequest(name: tool, arguments: arguments),
    );
    expect(result.isError, isNot(true), reason: '${result.content}');
    return result.structuredContent!;
  }

  api.Client endpoints(String token) =>
      api.Client(serverUri(pod).toString())
        ..authKeyProvider = api.ApiTokenAuth(token);

  group('discovery', () {
    test('GH51-AC1 the protected resource metadata names /mcp and the '
        'authorization server', () async {
      for (final path in [
        '/.well-known/oauth-protected-resource/mcp',
        '/.well-known/oauth-protected-resource',
      ]) {
        final reply = await send('GET', path);
        expect(reply.status, HttpStatus.ok, reason: path);
        expect(reply.headers.contentType!.mimeType, 'application/json');
        final json = jsonOf(reply);
        expect(json['resource'], resource());
        expect(json['authorization_servers'], [origin()]);
        expect(json['scopes_supported'], ['links']);
        expect(json['bearer_methods_supported'], ['header']);
      }
    });

    test('GH51-AC2 the authorization server metadata names both '
        'registration types', () async {
      final json = jsonOf(
        await send('GET', '/.well-known/oauth-authorization-server'),
      );
      expect(json['issuer'], origin());
      expect(json['authorization_endpoint'], '${origin()}/oauth/authorize');
      expect(json['token_endpoint'], '${origin()}/oauth/token');
      expect(json['code_challenge_methods_supported'], ['S256']);
      expect(json['response_types_supported'], ['code']);
      expect(json['authorization_response_iss_parameter_supported'], isTrue);
      expect(json['client_id_metadata_document_supported'], isTrue);
      expect(json['registration_endpoint'], '${origin()}/oauth/register');
      expect(json['grant_types_supported'], [
        'authorization_code',
        'refresh_token',
      ]);
      expect(json['scopes_supported'], ['links']);
      expect(json['token_endpoint_auth_methods_supported'], ['none']);
    });

    test('GH51-AC3 a request with no good token gets 401 and the metadata '
        'URL, and counts as a failure', () async {
      final made = await newAccount();
      final device = await withSession((s) async {
        final account = (await AccountRow.db.find(s)).single;
        return Accounts(s).createClient(account.id!, 'Laptop');
      });
      final mcp = await mcpSession(made.key);
      await withSession((s) async {
        final row = (await ClientRow.db.find(
          s,
          where: (t) => t.kind.equals('mcp'),
        )).single;
        await Accounts(s).revokeClient(row.accountId, row.id!);
      });
      for (final bearer in [
        null,
        'atode_mt_${'A' * 43}',
        'atode_at_${'A' * 43}',
        device.token,
        mcp.access,
        mcp.refresh,
        'x',
      ]) {
        final reply = await postMcp(bearer: bearer);
        expect(reply.status, HttpStatus.unauthorized, reason: '$bearer');
        expect(
          reply.headers.value('www-authenticate'),
          'Bearer resource_metadata="${origin()}'
          '/.well-known/oauth-protected-resource/mcp", scope="links"',
        );
        expect(reply.body, isNot(contains('atode_')));
      }
    });
  });

  group('metadata documents', () {
    test('GH51-AC4 an authorize request with a client_id URL shows the '
        'client, and a second one makes no second fetch', () async {
      final page = await authorize();
      expect(page.status, HttpStatus.ok, reason: page.body);
      expect(page.body, contains('Example assistant'));
      expect(page.body, contains('id="source">client.example<'));
      expect(page.body, contains('id="target">localhost port 53124<'));
      expect(page.body, contains('Atode did not check it'));
      expect(page.body, contains('id="loopback"'));
      expect(cookie(page, handoffCookie), isNotNull);
      expect((await authorize()).status, HttpStatus.ok);
      expect(fetched, ['/oauth/client.json']);
      await withSession((s) async {
        final row = (await OauthClientRow.db.find(s)).single;
        expect(row.clientId, cimdId);
        expect(row.source, 'cimd');
        expect(row.name, 'Example assistant');
        // After one hour the server gets the document again.
        await OauthClientRow.db.updateRow(
          s,
          row.copyWith(
            fetchedAt: DateTime.now().toUtc().subtract(documentLifetime),
          ),
        );
      });
      served['/oauth/client.json'] = {
        'client_id': cimdId,
        'client_name': 'New name',
        'redirect_uris': ['http://localhost/callback'],
      };
      expect((await authorize()).body, contains('New name'));
      expect(fetched, hasLength(2));
    });

    test('GH51-AC5 AC6 a client_id URL that is not allowed, or on a private '
        'address, gets an error page and no fetch', () async {
      for (final bad in [
        'http://client.example/oauth/client.json',
        'https://client.example/',
        'https://client.example/c?x=1',
        'https://client.example:8443/c',
        'https://user@client.example/c',
        'https://private.example/oauth/client.json',
        'atode-dcr-${'A' * 43}',
        'atode-unknown',
      ]) {
        final page = await authorize(clientId: bad);
        expect(page.status, HttpStatus.badRequest, reason: bad);
        expect(page.location, isNull, reason: bad);
        expect(page.body, contains('not valid'));
      }
      expect(fetched, isEmpty);
      expect(await withSession(OauthClientRow.db.count), 0);
      expect(await withSession(AuthorizationRequestRow.db.count), 0);
    });

    test('GH51-AC7 a bad document gets an error page and no client', () async {
      served['/a'] = {
        'client_id': cimdId,
        'client_name': 'x',
        'redirect_uris': [loopback],
      };
      served['/b'] = '<html>';
      served['/c'] = {
        'client_id': 'https://client.example/c',
        'client_name': '<script>alert(1)</script>\u202e',
        'redirect_uris': [loopback],
      };
      served['/d'] = {
        'client_id': 'https://client.example/d',
        'client_name': 'x',
        'redirect_uris': ['myapp://cb'],
      };
      for (final path in ['/a', '/b', '/c', '/d', '/missing']) {
        final page = await authorize(clientId: 'https://client.example$path');
        expect(page.status, HttpStatus.badRequest, reason: path);
        expect(page.body, isNot(contains('script>alert')));
      }
      expect(await withSession(OauthClientRow.db.count), 0);
    });

    test('GH51-AC4 a request that is not a page load makes no '
        'fetch', () async {
      final page = await authorize(headers: {'sec-fetch-dest': 'image'});
      expect(page.status, HttpStatus.badRequest);
      expect(fetched, isEmpty);
    });
  });

  group('registration', () {
    test('GH51-AC9 a registration gives a client_id and no secret', () async {
      final reply = await send(
        'POST',
        '/oauth/register',
        sendOrigin: false,
        json: {
          'client_name': 'Registered app',
          'redirect_uris': ['http://localhost:8080/callback'],
          'grant_types': ['authorization_code', 'refresh_token'],
          'response_types': ['code'],
          'token_endpoint_auth_method': 'none',
        },
      );
      expect(reply.status, HttpStatus.created, reason: reply.body);
      expect(reply.headers.value('cache-control'), 'no-store');
      final json = jsonOf(reply);
      expect(
        json['client_id'],
        matches(RegExp(r'^atode-dcr-[A-Za-z0-9_-]{43}$')),
      );
      expect(json['client_name'], 'Registered app');
      expect(json['redirect_uris'], ['http://localhost:8080/callback']);
      expect(json['token_endpoint_auth_method'], 'none');
      expect(json.containsKey('client_secret'), isFalse);

      // The client signs in with another loopback port.
      final made = await newAccount();
      final page = await authorize(clientId: json['client_id']! as String);
      expect(page.status, HttpStatus.ok, reason: page.body);
      expect(page.body, contains('registered by itself'));
      final tokens = await mcpSession(
        made.key,
        clientId: json['client_id']! as String,
      );
      expect(tokens.access, startsWith('atode_mt_'));
    });

    test('GH51-AC9 a bad registration is refused', () async {
      Future<(int, Object?)> register(Object? body) async {
        final reply = await send(
          'POST',
          '/oauth/register',
          sendOrigin: false,
          json: body,
        );
        return (reply.status, jsonOf(reply)['error']);
      }

      expect(await register({'client_name': 'x'}), (
        HttpStatus.badRequest,
        'invalid_redirect_uri',
      ));
      expect(
        await register({
          'redirect_uris': ['myapp://cb'],
        }),
        (HttpStatus.badRequest, 'invalid_redirect_uri'),
      );
      expect(
        await register({
          'redirect_uris': [loopback],
          'token_endpoint_auth_method': 'client_secret_basic',
        }),
        (HttpStatus.badRequest, 'invalid_client_metadata'),
      );
      expect(
        await register({
          'redirect_uris': [loopback],
          'client_name': 'a' * 81,
        }),
        (HttpStatus.badRequest, 'invalid_client_metadata'),
      );
      expect(await withSession(OauthClientRow.db.count), 0);
    });

    test('GH51-AC10 one address registers 5 clients in 1 hour', () async {
      for (var i = 0; i < 5; i++) {
        await registered(name: 'App $i');
      }
      final over = await send(
        'POST',
        '/oauth/register',
        sendOrigin: false,
        json: {
          'redirect_uris': [loopback],
        },
      );
      expect(over.status, HttpStatus.tooManyRequests);
      expect(await withSession(OauthClientRow.db.count), 5);
    });

    test('GH51-AC10 the cleanup deletes a registered client that nobody '
        'used for 24 hours, and keeps one with a session', () async {
      final made = await newAccount();
      final used = await registered(name: 'Used');
      final unused = await registered(name: 'Unused');
      final fresh = await registered(name: 'Fresh');
      await mcpSession(made.key, clientId: used);
      await mcpSession(made.key);
      await withSession((s) async {
        await s.db.unsafeExecute(
          'UPDATE oauth_client SET "createdAt" = now() - interval \'25 hours\', '
          '"fetchedAt" = now() - interval \'25 hours\' '
          'WHERE "clientId" <> \'$fresh\'',
        );
        await cleanUp(s);
        final left = {
          for (final row in await OauthClientRow.db.find(s)) row.clientId,
        };
        expect(left, {used, fresh, cimdId});
        expect(left, isNot(contains(unused)));
      });
    });
  });

  group('authorize and consent', () {
    test('GH51-AC11 a redirect URI that is not registered gets an error '
        'page', () async {
      for (final bad in [
        'http://localhost:53124/other',
        'http://127.0.0.1:53124/callback',
        'https://client.example/cb/',
        'https://client.example:8443/cb',
        'https://evil.example/cb',
        null,
      ]) {
        final page = await authorize(redirectUri: bad);
        expect(page.status, HttpStatus.badRequest, reason: '$bad');
        expect(page.location, isNull);
      }
      final https = await authorize(redirectUri: 'https://client.example/cb');
      expect(https.status, HttpStatus.ok);
      expect(https.body, isNot(contains('id="loopback"')));
      expect(https.body, contains('id="target">client.example port 443<'));
    });

    test('GH51-AC11 a bad request goes back to the client with its '
        'error', () async {
      final noPkce = await authorize(method: 'plain');
      expect(noPkce.status, HttpStatus.found);
      expect(noPkce.location!.queryParameters['error'], 'invalid_request');
      expect(noPkce.location!.queryParameters['iss'], origin());
      expect(noPkce.location!.port, 53124);
      final type = await authorize(responseType: 'token');
      expect(
        type.location!.queryParameters['error'],
        'unsupported_response_type',
      );
    });

    test('GH51-AC12 a passkey sign-in shows the consent page, and only '
        'Allow gives the code', () async {
      final made = await newAccount();
      final page = await authorize(resource: resource(), scope: 'links');
      final flow = cookie(page, handoffCookie)!;
      final signed = await signIn(made.key, handoff: flow);
      expect(signed.status, HttpStatus.ok, reason: signed.body);
      expect(jsonOf(signed)['redirect'], '/oauth/consent');
      expect(signed.body, isNot(contains('code=')));
      await withSession((s) async {
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.codeHash, isNull);
        expect(row.method, 'passkey');
      });

      final shown = await consent(flow);
      expect(shown.page.body, contains('Example assistant'));
      expect(shown.page.body, contains('Atode did not check it'));
      expect(shown.page.body, contains('id="source">client.example<'));
      expect(shown.page.body, contains('id="target">localhost port 53124<'));
      expect(shown.page.body, contains('id="loopback"'));
      expect(shown.page.body, contains('Read, save, and change the links'));
      expect(shown.page.body, contains('id="account">Ada<'));

      final wrong = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': 'A' * 43},
        cookies: [flow],
      );
      expect(wrong.status, HttpStatus.badRequest);

      final allow = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': shown.form},
        cookies: [flow],
      );
      expect(allow.status, HttpStatus.ok, reason: allow.body);
      final redirect = Uri.parse(jsonOf(allow)['redirect']! as String);
      expect(redirect.host, 'localhost');
      expect(redirect.port, 53124);
      expect(redirect.path, '/callback');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters['iss'], origin());
      expect(redirect.queryParameters['code'], isNotEmpty);
    });

    test('GH110-AC7 an invite in the window leads to the consent page of '
        'the MCP client', () async {
      final code = await withSession(
        (s) async => (await Passkeys(s).createInvite(note: 'test')).code,
      );
      final flow = cookie(await authorize(), handoffCookie)!;
      final options = await send(
        'POST',
        '/auth/passkey/options',
        json: {
          'purpose': 'register',
          'invite': code,
          'displayName': 'Grace',
          'handoff': true,
        },
        cookies: [flow],
      );
      expect(options.status, HttpStatus.ok, reason: options.body);
      final user = jsonOf(options)['user']! as Map<String, Object?>;
      final made =
          SoftAuthenticator(
            rpId: 'localhost',
            origin: origin(),
            seed: 7,
          ).create(
            jsonOf(options)['challenge']! as String,
            userHandle: base64UrlBytes(user['id']! as String)!,
          );
      final reply = await send(
        'POST',
        '/auth/passkey/register',
        json: {
          'clientDataJSON': base64UrlNoPad(made.clientDataJson),
          'attestationObject': base64UrlNoPad(made.attestationObject),
          'handoff': true,
        },
        cookies: [flow],
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(jsonOf(reply)['next'], '/oauth/consent');
      final shown = await consent(flow);
      expect(shown.page.body, contains('Atode did not check it'));
      expect(shown.page.body, contains('id="account">Grace<'));
      await withSession((s) async {
        final row = (await AuthorizationRequestRow.db.find(s)).single;
        expect(row.codeHash, isNull);
      });
    });

    test('GH51-AC12 Deny goes back with access_denied', () async {
      final made = await newAccount();
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      await signIn(made.key, handoff: flow);
      final deny = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': false},
        cookies: [flow],
      );
      final redirect = Uri.parse(jsonOf(deny)['redirect']! as String);
      expect(redirect.queryParameters['error'], 'access_denied');
      expect(redirect.queryParameters['state'], 'state-1');
      expect(redirect.queryParameters['iss'], origin());
      expect(redirect.queryParameters.containsKey('code'), isFalse);
      expect(await withSession(ClientRow.db.count), 0);
    });

    test('GH51-AC12 a GitHub sign-in shows the same consent page', () async {
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final start = await send(
        'GET',
        '/auth/github/start?for=handoff',
        cookies: [flow],
      );
      final oauth = cookie(start, 'atode_oauth')!;
      github
        ..expectedChallenge = start.location!.queryParameters['code_challenge']
        ..expectedRedirectUri = start.location!.queryParameters['redirect_uri'];
      final back = await send(
        'GET',
        '/auth/github/callback?code=${github.code}'
            '&state=${start.location!.queryParameters['state']}',
        cookies: [flow, oauth],
      );
      expect(back.location.toString(), endsWith('/oauth/consent'));
      final shown = await consent(flow);
      expect(shown.page.body, contains('Example assistant'));
      expect(shown.page.body, contains('id="account">ada<'));
      final allow = await send(
        'POST',
        '/oauth/consent',
        json: {'allow': true, 'consent': shown.form},
        cookies: [flow],
      );
      final code = Uri.parse(jsonOf(allow)['redirect']! as String)
          .queryParameters['code']!;
      final reply = await token(code);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      await withSession((s) async {
        final client = (await ClientRow.db.find(s)).single;
        expect(client.kind, 'mcp');
        expect(client.method, 'github');
      });
    });

    test('GH51-AC13 a fixed client keeps its rules, and cannot ask for the '
        'MCP resource', () async {
      final asked = await send(
        'GET',
        Uri(
          path: '/oauth/authorize',
          queryParameters: {
            'client_id': 'atode-cli',
            'redirect_uri': 'http://127.0.0.1:49152/callback',
            'state': 's',
            'response_type': 'code',
            'code_challenge': challengeOf(verifier),
            'code_challenge_method': 'S256',
            'resource': resource(),
          },
        ).toString(),
      );
      expect(asked.status, HttpStatus.found);
      expect(asked.location!.queryParameters['error'], 'invalid_target');
    });

    test('GH51-AC14 a GitHub user who is not invited gets no code', () async {
      github.userId = 2002;
      final page = await authorize();
      final flow = cookie(page, handoffCookie)!;
      final start = await send(
        'GET',
        '/auth/github/start?for=handoff',
        cookies: [flow],
      );
      final oauth = cookie(start, 'atode_oauth')!;
      github
        ..expectedChallenge = start.location!.queryParameters['code_challenge']
        ..expectedRedirectUri = start.location!.queryParameters['redirect_uri'];
      final back = await send(
        'GET',
        '/auth/github/callback?code=${github.code}'
            '&state=${start.location!.queryParameters['state']}',
        cookies: [flow, oauth],
      );
      expect(back.location.toString(), isNot(contains('/oauth/consent')));
      final shown = await send('GET', '/oauth/consent', cookies: [flow]);
      expect(shown.status, HttpStatus.badRequest);
      await withSession((s) async {
        expect(
          (await AuthorizationRequestRow.db.find(s)).single.codeHash,
          isNull,
        );
        expect(await AccountRow.db.count(s), 0);
      });
    });
  });

  group('tokens', () {
    test('GH51-AC15 the code gives MCP tokens, which work on /mcp and on no '
        'other endpoint', () async {
      final made = await newAccount();
      final redirect = await allowed(made.key);
      final reply = await token(
        redirect.queryParameters['code']!,
        resource: resource(),
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(reply.headers.value('cache-control'), 'no-store');
      final json = jsonOf(reply);
      final access = json['access_token']! as String;
      final refreshToken = json['refresh_token']! as String;
      expect(access, matches(RegExp(r'^atode_mt_[A-Za-z0-9_-]{43}$')));
      expect(refreshToken, startsWith('atode_mr_'));
      expect(json['token_type'], 'Bearer');
      expect(json['expires_in'], 3600);
      expect(json['scope'], 'links');
      expect(json.containsKey('account_name'), isFalse);

      expect((await postMcp(bearer: access)).status, HttpStatus.ok);

      final client = endpoints(access);
      for (final call in <Future<Object?> Function()>[
        () => client.link.list(null, 10),
        () => client.account.me(),
        () => client.account.listClients(),
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<api.ServerpodClientHttpException>().having(
              (e) => e.statusCode,
              'statusCode',
              HttpStatus.unauthorized,
            ),
          ),
        );
      }
      client.close();
      await withSession((s) async {
        expect(await DeviceSessions(s).authenticate(access), isNull);
        expect(
          await DeviceSessions(s).authenticate(access, mcp: true),
          isNotNull,
        );
        final row = (await ClientRow.db.find(s)).single;
        expect(row.kind, 'mcp');
        expect(row.label, 'Example assistant');
        expect(row.oauthClientId, cimdId);
        // Only hashes are stored.
        final stored = (await DeviceSessionRow.db.find(s)).single;
        expect(stored.accessHash, hashToken(access));
        expect(stored.refreshHash, hashToken(refreshToken));
      });
    });

    test('GH51-AC15 a wrong resource or scope is refused', () async {
      final made = await newAccount();
      final wrong = await authorize(resource: '${origin()}/other');
      expect(wrong.location!.queryParameters['error'], 'invalid_target');
      final slash = await authorize(resource: '${resource()}/');
      expect(slash.location!.queryParameters['error'], 'invalid_target');
      final scope = await authorize(scope: 'links admin');
      expect(scope.location!.queryParameters['error'], 'invalid_scope');

      final redirect = await allowed(made.key);
      final reply = await token(
        redirect.queryParameters['code']!,
        resource: 'https://other.example/mcp',
      );
      expect(reply.status, HttpStatus.badRequest);
      expect(jsonOf(reply)['error'], 'invalid_target');
    });

    test('GH51-AC16 a wrong verifier, redirect, or client, and an old '
        'code, are refused', () async {
      final made = await newAccount();
      final other = await registered();
      Future<String> code() async =>
          (await allowed(made.key)).queryParameters['code']!;
      for (final bad in [
        await token(await code(), codeVerifier: 'w' * 43),
        await token(await code(), redirectUri: 'http://localhost:1/callback'),
        await token(await code(), clientId: other),
        await token(await code(), clientId: 'atode-cli'),
        await token('A' * 43),
      ]) {
        expect(bad.status, HttpStatus.badRequest);
        expect(jsonOf(bad)['error'], 'invalid_grant');
      }
      final old = await code();
      await withSession(
        (s) => s.db.unsafeExecute(
          'UPDATE authorization_request SET "codeIssuedAt" = '
          '"codeIssuedAt" - interval \'61 seconds\' WHERE "closedAt" IS NULL',
        ),
      );
      expect(jsonOf(await token(old))['error'], 'invalid_grant');
      expect(await withSession(DeviceSessionRow.db.count), 0);
    });

    test('GH51-AC16 a second use of a code ends the session of the first '
        'use', () async {
      final made = await newAccount();
      final code = (await allowed(made.key)).queryParameters['code']!;
      final first = jsonOf(await token(code));
      final access = first['access_token']! as String;
      expect((await postMcp(bearer: access)).status, HttpStatus.ok);
      expect((await token(code)).status, HttpStatus.badRequest);
      expect((await postMcp(bearer: access)).status, HttpStatus.unauthorized);
    });

    test('GH51-AC17 a refresh rotates both tokens', () async {
      final made = await newAccount();
      final first = await mcpSession(made.key);
      final reply = await refresh(first.refresh);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final json = jsonOf(reply);
      final access = json['access_token']! as String;
      expect(access, startsWith('atode_mt_'));
      expect(access, isNot(first.access));
      expect(json['refresh_token'], startsWith('atode_mr_'));
      expect(json['refresh_token'], isNot(first.refresh));
      expect(json['scope'], 'links');
      expect((await postMcp(bearer: access)).status, HttpStatus.ok);
      expect(
        (await postMcp(bearer: first.access)).status,
        HttpStatus.unauthorized,
      );
    });

    test('GH51-AC17 a refresh token of another client, of a device '
        'session, and an unknown one are refused', () async {
      final made = await newAccount();
      final other = await registered();
      final mcp = await mcpSession(made.key);
      final device = await withSession((s) async {
        final account = (await AccountRow.db.find(s)).single;
        final client = await Accounts(s).createClient(account.id!, 'Laptop');
        return (await DeviceSessions(s).start(client.token)).tokens!;
      });
      for (final bad in [
        await refresh(mcp.refresh, clientId: other),
        await refresh(mcp.refresh, clientId: 'atode-cli'),
        await refresh(device.refreshToken),
        await refresh('atode_mr_${'0' * 32}${'A' * 43}'),
        await refresh(mcp.access),
      ]) {
        expect(bad.status, HttpStatus.badRequest);
        expect(jsonOf(bad)['error'], 'invalid_grant');
      }
      // No refusal ended a session.
      expect((await postMcp(bearer: mcp.access)).status, HttpStatus.ok);
      expect(
        await withSession(
          (s) => DeviceSessions(s).authenticate(device.accessToken),
        ),
        isNotNull,
      );
    });

    test('GH51-AC17 a reuse after the grace time ends the session', () async {
      final made = await newAccount();
      final first = await mcpSession(made.key);
      final second = jsonOf(await refresh(first.refresh));
      await withSession(
        (s) => s.db.unsafeExecute(
          'UPDATE device_session SET "rotatedAt" = '
          '"rotatedAt" - interval \'61 seconds\'',
        ),
      );
      expect((await refresh(first.refresh)).status, HttpStatus.badRequest);
      expect(
        (await postMcp(bearer: second['access_token']! as String)).status,
        HttpStatus.unauthorized,
      );
      expect(
        (await refresh(second['refresh_token']! as String)).status,
        HttpStatus.badRequest,
      );
    });

    test('GH51-AC17 the device endpoint refuses an MCP refresh token, and '
        'the session stays', () async {
      final made = await newAccount();
      final mcp = await mcpSession(made.key);
      final client = endpoints('');
      await expectLater(client.device.refresh(mcp.refresh), throwsA(anything));
      // The same session id in the form of a device token does not end it.
      await expectLater(
        client.device.refresh('atode_rt_${mcp.refresh.substring(9)}'),
        throwsA(anything),
      );
      client.close();
      expect((await postMcp(bearer: mcp.access)).status, HttpStatus.ok);
      expect((await refresh(mcp.refresh)).status, HttpStatus.ok);
    });

    test('GH51-AC18 the client list has the MCP client, and a sign-out or '
        'a revoke ends it', () async {
      final made = await newAccount();
      final one = await mcpSession(made.key);
      final two = await mcpSession(made.key);
      final three = await mcpSession(made.key);
      await withSession((s) async {
        final account = (await AccountRow.db.find(s)).single;
        final clients = await ClientRow.db.find(s, orderBy: (t) => t.createdAt);
        expect(clients, hasLength(3));
        expect({for (final c in clients) c.kind}, {'mcp'});
        expect(clients.first.label, 'Example assistant');
        final owner = await DeviceSessions(s)
            .authenticate(one.access, mcp: true);
        await Accounts(s).revokeClient(account.id!, owner!.clientId);
      });
      expect(
        (await postMcp(bearer: one.access)).status,
        HttpStatus.unauthorized,
      );
      expect((await refresh(one.refresh)).status, HttpStatus.badRequest);

      for (final secret in [two.access, three.refresh]) {
        final revoked = await send(
          'POST',
          '/oauth/revoke',
          sendOrigin: false,
          form: {'token': secret},
        );
        expect(revoked.status, HttpStatus.ok);
      }
      expect(
        (await postMcp(bearer: two.access)).status,
        HttpStatus.unauthorized,
      );
      expect(
        (await postMcp(bearer: three.access)).status,
        HttpStatus.unauthorized,
      );
    });
  });

  group('the MCP endpoint', () {
    test('GH51-AC19 the endpoint lists the five tools with their '
        'schemas', () async {
      final made = await newAccount();
      final mcp = await mcpSession(made.key);
      await withMcp(mcp.access, (connection) async {
        final tools = (await connection.listTools(ListToolsRequest())).tools;
        expect(tools.map((t) => t.name).toSet(), {
          'save_link',
          'search_links',
          'list_links',
          'get_link',
          'set_link_state',
        });
        expect(tools, hasLength(5));
        for (final tool in tools) {
          expect(tool.outputSchema, isNotNull, reason: tool.name);
        }
      });
    });

    test('GH51-AC20 the tools work on the links of the account, and '
        'another account sees none of them', () async {
      final ada = await newAccount();
      final bob = await newAccount(seed: 2, name: 'Bob');
      final adaMcp = await mcpSession(ada.key);
      final bobMcp = await mcpSession(bob.key);
      late String ref;
      await withMcp(adaMcp.access, (connection) async {
        final saved = await call(connection, 'save_link', {
          'url': 'https://atode-test.example/remote-mcp?utm_source=x',
          'title': 'Remote MCP',
        });
        expect(saved['created'], isTrue);
        // The server has no queue, so a save has no sync status.
        expect(saved['sync'], isNull);
        final link = saved['link']! as Map<String, Object?>;
        expect(link['normalizedUrl'], 'https://atode-test.example/remote-mcp');
        ref = link['ref']! as String;
        expect(ref, matches(RegExp(r'^[0-9a-f]{8}$')));

        final again = await call(connection, 'save_link', {
          'url': 'https://atode-test.example/remote-mcp',
        });
        expect(again['created'], isFalse);

        final found = await call(connection, 'search_links', {
          'query': 'remote mcp',
        });
        expect((found['links']! as List).single, containsPair('ref', ref));
        final listed = await call(connection, 'list_links', {
          'state': 'unread',
        });
        expect(listed['links'], hasLength(1));
        final got = await call(connection, 'get_link', {'ref_or_url': ref});
        expect((got['link']! as Map)['title'], 'Remote MCP');

        final read = await call(connection, 'set_link_state', {
          'ref_or_url': ref,
          'state': 'read',
        });
        expect((read['link']! as Map)['state'], 'read');
        final archived = await call(connection, 'set_link_state', {
          'ref_or_url': 'https://atode-test.example/remote-mcp',
          'state': 'archived',
        });
        expect((archived['link']! as Map)['state'], 'archived');
        expect(
          (await call(connection, 'list_links', <String, Object?>{}))['links'],
          isEmpty,
        );
        expect(
          (await call(connection, 'list_links', {
            'state': 'archived',
          }))['links'],
          hasLength(1),
        );

        final bad = await connection.callTool(
          CallToolRequest(
            name: 'save_link',
            arguments: {'url': 'ftp://atode-test.example/x'},
          ),
        );
        expect(bad.isError, isTrue);
        final missing = await connection.callTool(
          CallToolRequest(
            name: 'get_link',
            arguments: {'ref_or_url': 'abcd1234'},
          ),
        );
        expect(missing.isError, isTrue);
      });

      await withMcp(bobMcp.access, (connection) async {
        expect(
          (await call(connection, 'list_links', {
            'state': 'archived',
          }))['links'],
          isEmpty,
        );
        expect(
          (await call(connection, 'search_links', {
            'query': 'remote',
            'include_archived': true,
          }))['links'],
          isEmpty,
        );
        final missing = await connection.callTool(
          CallToolRequest(name: 'get_link', arguments: {'ref_or_url': ref}),
        );
        expect(missing.isError, isTrue);
      });

      await withSession((s) async {
        final rows = await LinkRow.db.find(s);
        expect(rows, hasLength(1));
        final row = rows.single;
        final client = await ClientRow.db.findById(s, row.clientId);
        expect(client!.kind, 'mcp');
        expect(row.source, 'manual');
        expect(row.readAt, isNotNull);
        expect(row.archivedAt, isNotNull);
        // The state changes are in the change feed with their own clocks.
        expect(row.readChangedAt.isAfter(row.savedAt), isTrue);
        expect(row.archivedChangedAt.isAfter(row.savedAt), isTrue);
      });
    });

    test('GH51-AC21 a request from an origin that is not allowed gets '
        '403', () async {
      final made = await newAccount();
      final mcp = await mcpSession(made.key);
      final evil = await postMcp(
        bearer: mcp.access,
        from: 'https://evil.example',
      );
      expect(evil.status, HttpStatus.forbidden);
      for (final good in [origin(), null]) {
        final reply = await postMcp(bearer: mcp.access, from: good);
        expect(reply.status, HttpStatus.ok, reason: '$good');
        expect(reply.body, contains('save_link'));
      }
    });

    test('GH51-AC21 another method gets 405, and a large body gets '
        '413', () async {
      final made = await newAccount();
      final mcp = await mcpSession(made.key);
      for (final method in ['GET', 'DELETE']) {
        final reply = await send(
          method,
          '/mcp',
          headers: {'authorization': 'Bearer ${mcp.access}'},
        );
        expect(reply.status, HttpStatus.methodNotAllowed, reason: method);
        expect(reply.headers.value('allow'), 'POST');
      }
      final large = await postMcp(
        bearer: mcp.access,
        json: {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/list',
          'params': {'pad': 'a' * (1024 * 1024 + 1)},
        },
      );
      expect(large.status, HttpStatus.requestEntityTooLarge);
    });
  });

  test('GH51-AC23 no table, log line, or warning holds a token, a code, '
      'or a verifier', () async {
    final made = await newAccount();
    final redirect = await allowed(made.key);
    final code = redirect.queryParameters['code']!;
    final tokens = jsonOf(await token(code));
    final access = tokens['access_token']! as String;
    final refreshToken = tokens['refresh_token']! as String;
    await postMcp(bearer: access);
    await postMcp(bearer: 'atode_mt_${'B' * 43}');
    final secrets = [code, access, refreshToken, verifier];
    for (final line in [...warnings, ...guardLines]) {
      for (final secret in secrets) {
        expect(line, isNot(contains(secret)));
      }
    }
    await withSession((s) async {
      for (final table in [
        'authorization_request',
        'device_session',
        'client',
        'oauth_client',
      ]) {
        final rows = await s.db.unsafeQuery(
          'SELECT row_to_json(t)::text FROM $table t',
        );
        for (final row in rows) {
          for (final secret in secrets) {
            expect(row[0], isNot(contains(secret)), reason: table);
          }
        }
      }
    });
  });

  group('fetch limit', () {
    test('GH51-AC8 one address starts 10 fetches in 10 minutes', () async {
      for (var i = 0; i < 10; i++) {
        final page = await authorize(clientId: 'https://client.example/no$i');
        expect(page.status, HttpStatus.badRequest);
      }
      final before = fetched.length;
      final over = await authorize(clientId: 'https://client.example/again');
      expect(over.status, HttpStatus.tooManyRequests);
      expect(fetched, hasLength(before));
      // A client that the server knows needs no fetch.
      await registered();
    });
  });
}
