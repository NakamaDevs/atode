@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/device_sessions.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// GH51-AC3 and AC22: the limits of M9 and the link limit of GH-40 on the
/// remote MCP endpoint, with small limits.
void main() {
  late Serverpod pod;
  late HttpClient http;
  final lines = <String>[];
  var github = 9100;

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_TOKEN': '4/60',
        'ATODE_RATE_AUTH_FAILURES': '3/600',
        'ATODE_MAX_LINKS_PER_ACCOUNT': '2',
      },
      guardLog: lines.add,
      quotaLog: lines.add,
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(lines.clear);

  /// A new account with one MCP session, and its access token.
  Future<String> mcpToken() async {
    final session = await pod.createSession();
    try {
      final account = await Accounts(session)
          .findOrCreate(githubUserId: github++, githubLogin: 'user$github');
      return await session.db.transaction((transaction) async {
        final now = DateTime.now().toUtc();
        final client = await Accounts(session).signInClient(
          account.id!,
          kind: 'mcp',
          label: 'Test client',
          installationId: null,
          method: 'passkey',
          now: now,
          transaction: transaction,
          oauthClientId: 'https://client.example/c',
        );
        final tokens = await DeviceSessions(session)
            .issue(client.id!, transaction: transaction, now: now, mcp: true);
        return tokens.accessToken;
      });
    } finally {
      await session.close();
    }
  }

  /// One `tools/call` as the exe.dev proxy forwards it for [forwardedFor].
  Future<({int status, Map<String, Object?>? result})> callTool(
    String? bearer,
    String tool,
    Map<String, Object?> arguments, {
    required String forwardedFor,
  }) async {
    final request = await http.postUrl(serverUri(pod, '/mcp'));
    request.headers
      ..set('x-forwarded-for', forwardedFor)
      ..set('accept', 'application/json, text/event-stream')
      ..set('mcp-protocol-version', '2026-07-28')
      ..set('mcp-method', 'tools/call')
      ..set('mcp-name', tool)
      ..contentType = ContentType.json;
    if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
    request.add(
      utf8.encode(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {
            'name': tool,
            'arguments': arguments,
            '_meta': {
              'io.modelcontextprotocol/protocolVersion': '2026-07-28',
              'io.modelcontextprotocol/clientInfo': {
                'name': 'test',
                'version': '0.0.0',
              },
              'io.modelcontextprotocol/clientCapabilities': <String, Object?>{},
            },
          },
        }),
      ),
    );
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    if (response.statusCode != HttpStatus.ok) {
      return (status: response.statusCode, result: null);
    }
    final json = jsonDecode(body) as Map<String, Object?>;
    return (
      status: response.statusCode,
      result: json['result'] as Map<String, Object?>?,
    );
  }

  test('GH51-AC22 each tool call counts as one request of the token '
      'limit', () async {
    final token = await mcpToken();
    for (var i = 0; i < 4; i++) {
      final reply = await callTool(
        token,
        'list_links',
        const {},
        forwardedFor: '203.0.113.10',
      );
      expect(reply.status, HttpStatus.ok, reason: 'call $i');
    }
    final over = await callTool(
      token,
      'list_links',
      const {},
      forwardedFor: '203.0.113.10',
    );
    expect(over.status, HttpStatus.tooManyRequests);
    expect(lines.join('\n'), contains('"scope":"token"'));
    expect(lines.join('\n'), isNot(contains(token)));
    // Another token has its own count.
    final other = await callTool(
      await mcpToken(),
      'list_links',
      const {},
      forwardedFor: '203.0.113.10',
    );
    expect(other.status, HttpStatus.ok);
  });

  test('GH51-AC22 save_link in a full account is a tool error that names '
      'the limit', () async {
    final token = await mcpToken();
    for (var i = 0; i < 2; i++) {
      final saved = await callTool(token, 'save_link', {
        'url': 'https://atode-test.example/limit-$i',
      }, forwardedFor: '203.0.113.11');
      expect(saved.status, HttpStatus.ok);
      expect(saved.result!['isError'], isNot(true));
    }
    final full = await callTool(token, 'save_link', {
      'url': 'https://atode-test.example/limit-2',
    }, forwardedFor: '203.0.113.11');
    expect(full.status, HttpStatus.ok);
    expect(full.result!['isError'], isTrue);
    final text = jsonEncode(full.result!['content']);
    expect(text, contains('2 links'));
    expect(text, contains('limit is 2'));
    expect(lines.join('\n'), contains('link_quota_refused'));
    final session = await pod.createSession();
    try {
      expect(
        await LinkRow.db.count(
          session,
          where: (t) => t.url.like('https://atode-test.example/limit-%'),
        ),
        2,
      );
    } finally {
      await session.close();
    }
    // A link that is saved already is still an answer, not an error.
    final again = await callTool(token, 'save_link', {
      'url': 'https://atode-test.example/limit-0',
    }, forwardedFor: '203.0.113.11');
    expect(again.result!['isError'], isNot(true));
  });

  test('GH51-AC3 a request with no good token counts toward the failure '
      'limit of its address', () async {
    final good = await mcpToken();
    for (final bearer in [null, 'atode_mt_${'A' * 43}', 'not-a-token']) {
      final reply = await callTool(
        bearer,
        'list_links',
        const {},
        forwardedFor: '203.0.113.12',
      );
      expect(reply.status, HttpStatus.unauthorized, reason: '$bearer');
    }
    final over = await callTool(
      'atode_mt_${'B' * 43}',
      'list_links',
      const {},
      forwardedFor: '203.0.113.12',
    );
    expect(over.status, HttpStatus.tooManyRequests);
    expect(lines.join('\n'), contains('"scope":"auth"'));
    // Another address still signs in.
    final other = await callTool(
      good,
      'list_links',
      const {},
      forwardedFor: '203.0.113.13',
    );
    expect(other.status, HttpStatus.ok);
  });
}
