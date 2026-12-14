import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:atode_mcp/atode_mcp.dart';
import 'package:dart_mcp/streamable_http.dart';
import 'package:serverpod/serverpod.dart';

import '../accounts/accounts.dart' show TokenOwner;
import '../accounts/device_sessions.dart';
import '../auth/http_tools.dart';
import '../auth/public_origin.dart';
import '../guard/guard_middleware.dart';
import '../handoff/mcp_clients.dart';
import 'server_link_port.dart';

/// The most bytes of one request body of `/mcp` (GH51-AC21).
const maxMcpBodyBytes = 1024 * 1024;

const _ticketHeader = 'x-atode-mcp-ticket';

/// The remote MCP endpoint `POST /mcp` (GH51-AC19 to AC22).
///
/// Each request is one MCP message, with no session between requests. The
/// route checks the method, the origin, the MCP access token, and the body
/// size. The MCP SDK then serves the message. A request with no good
/// token gets 401 with the URL of the protected resource metadata
/// (GH51-AC3).
Middleware mcpRoute(Serverpod pod, {Random? random}) {
  final bridge = _Bridge(pod, random ?? Random.secure());
  pod.experimental.shutdownTasks.addTask(#atodeMcpBridge, bridge.close);
  return (next) => (request) async {
    if (request.url.path != '/mcp') return next(request);
    final origin = publicOrigin(pod);
    // A program that is not a browser sends no Origin. A page of another
    // site must not call the endpoint with a token that it got somewhere.
    // Serverpod answers each preflight request before this route, and its
    // answer does not allow the MCP headers, so only the public origin is
    // in the list.
    final sent = request.headers['origin'];
    if (sent != null &&
        (sent.length != 1 || sent.single != origin.toString())) {
      return Response(HttpStatus.forbidden, headers: noStore());
    }
    if (request.method != Method.post) {
      return Response(
        HttpStatus.methodNotAllowed,
        headers: noStore(more: const {'allow': 'POST'}),
      );
    }
    final owner = await _authenticate(pod, request);
    if (owner == null) {
      return Response(
        HttpStatus.unauthorized,
        headers: noStore(
          more: {
            'www-authenticate':
                'Bearer resource_metadata="${origin.origin}'
                '/.well-known/oauth-protected-resource/mcp", '
                'scope="$mcpScope"',
          },
        ),
      );
    }
    final length = request.body.contentLength;
    if (length != null && length > maxMcpBodyBytes) return _tooLarge();
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request.body.read()) {
      bytes.add(chunk);
      if (bytes.length > maxMcpBodyBytes) return _tooLarge();
    }
    return bridge.forward(request, bytes.takeBytes(), owner);
  };
}

Response _tooLarge() =>
    Response(HttpStatus.requestEntityTooLarge, headers: noStore());

/// The owner of the MCP access token of [request], or null. A missing or
/// bad token counts as a failed authentication of the client address (M9).
Future<TokenOwner?> _authenticate(Serverpod pod, Request request) async {
  final header = request.headers['authorization']?.firstOrNull;
  final token = header != null && header.startsWith('Bearer ')
      ? header.substring('Bearer '.length).trim()
      : null;
  Future<TokenOwner?> look() async {
    if (token == null || !looksLikeMcpAccessToken(token)) return null;
    final session = await pod.createSession(enableLogging: false);
    try {
      return await DeviceSessions(session).authenticate(token, mcp: true);
    } finally {
      await session.close();
    }
  }

  final guard = currentGuard();
  final guarded = currentGuardRequest();
  if (guard == null || guarded == null) return look();
  // The guard counts requests under the credential that it read from the
  // header, so the lookup uses the same key.
  final ticket = guard.beginAuth(
    guarded,
    guarded.credential ?? 'mcp:none:${guarded.client.key}',
  );
  if (ticket == null) return null;
  final TokenOwner? owner;
  try {
    owner = await look();
  } catch (_) {
    guard.abortAuth(ticket);
    rethrow;
  }
  guard.endAuth(ticket, authenticated: owner != null);
  return owner;
}

/// Gives each `/mcp` request to the MCP SDK.
///
/// The SDK serves a `dart:io` request, and Serverpod gives another type.
/// So the bridge has an HTTP server of its own on a loopback port, and
/// sends each request there after the checks of the route. A request
/// reaches a tool only with a one-time ticket that the bridge made for it,
/// so no other program of the computer can use the loopback port.
final class _Bridge {
  _Bridge(this._pod, this._random);

  final Serverpod _pod;
  final Random _random;
  final _owners = <String, TokenOwner>{};
  final _client = HttpClient();
  Future<HttpServer>? _server;

  Future<HttpServer> _start() => _server ??= () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(_serve);
    return server;
  }();

  Future<void> _serve(HttpRequest request) async {
    final owner = _owners[request.headers.value(_ticketHeader)];
    if (owner == null) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    try {
      await handleStreamableHttpRequest(
        request,
        (channel) => AtodeMcpServer(
          channel,
          port: ServerLinkPort(
            _pod,
            accountId: owner.accountId,
            clientId: owner.clientId,
          ),
        ),
        maxRequestBodyBytes: maxMcpBodyBytes,
      );
    } on Object catch (error) {
      // The SDK answered the client before it gave the error.
      stderr.writeln('WARNING The MCP endpoint failed: ${error.runtimeType}');
    }
  }

  /// Sends [body] of [request] to the SDK for [owner], and returns its
  /// answer.
  Future<Response> forward(
    Request request,
    Uint8List body,
    TokenOwner owner,
  ) async {
    final ticket = randomText(_random);
    _owners[ticket] = owner;
    try {
      final server = await _start();
      final out = await _client.post('127.0.0.1', server.port, '/mcp');
      request.headers.forEach((key, value) {
        final name = '$key'.toLowerCase();
        if (name == 'accept' ||
            name == 'content-type' ||
            name.startsWith('mcp-')) {
          out.headers.add(name, value);
        }
      });
      out.headers.set(_ticketHeader, ticket);
      out.contentLength = body.length;
      out.add(body);
      final answer = await out.close();
      final bytes = BytesBuilder(copy: false);
      await answer.forEach(bytes.add);
      final type = answer.headers.contentType;
      return Response(
        answer.statusCode,
        body: bytes.isEmpty
            ? null
            : Body.fromData(
                bytes.takeBytes(),
                mimeType: type == null
                    ? null
                    : MimeType(type.primaryType, type.subType),
              ),
        headers: noStore(),
      );
    } finally {
      _owners.remove(ticket);
    }
  }

  Future<void> close() async {
    _client.close(force: true);
    final server = _server;
    if (server != null) await (await server).close(force: true);
  }
}
