@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// The status, Retry-After, and body of one raw call to `link.list`.
typedef Reply = ({int status, String? retryAfter});

void main() {
  late Serverpod pod;
  late HttpClient http;
  late String token;
  final lines = <String>[];

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_IP': '8/60',
        'ATODE_RATE_TOKEN': '4/60',
        'ATODE_RATE_AUTH_FAILURES': '3/600',
        'ATODE_BLOCKED_RANGES': '198.18.0.0/15',
      },
      guardLog: lines.add,
    );
    http = HttpClient();
    final session = await pod.createSession();
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 9001,
        githubLogin: 'user9001',
      );
      token = (await accounts.createClient(account.id!, 'M9 test')).token;
    } finally {
      await session.close();
    }
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(lines.clear);

  /// Calls `link.list` as if the exe.dev proxy forwarded it for
  /// [forwardedFor].
  Future<Reply> list(
    String? forwardedFor, {
    String? bearer,
    String? bodyAuth,
    String? queryAuth,
    Map<String, String> headers = const {},
  }) async {
    final request = await http.postUrl(
      serverUri(pod, '/link').replace(
        queryParameters: queryAuth == null ? null : {'auth': queryAuth},
      ),
    );
    request.headers.set('content-type', 'application/json');
    if (forwardedFor != null) {
      request.headers.set('x-forwarded-for', forwardedFor);
    }
    headers.forEach(request.headers.set);
    if (bearer != null) request.headers.set('authorization', 'Bearer $bearer');
    request.write(
      jsonEncode({
        'method': 'list',
        'cursor': null,
        'limit': 1,
        'auth': ?bodyAuth,
      }),
    );
    final response = await request.close();
    await response.drain<void>();
    return (
      status: response.statusCode,
      retryAfter: response.headers.value('retry-after'),
    );
  }

  List<Map<String, Object?>> events(String name) => [
    for (final line in lines)
      if ((jsonDecode(line) as Map<String, Object?>)['event'] == name)
        jsonDecode(line) as Map<String, Object?>,
  ];

  void expectRetryAfter(Reply reply, {required int status, required int max}) {
    expect(reply.status, status);
    final seconds = int.tryParse(reply.retryAfter ?? '');
    expect(seconds, isNotNull, reason: 'Retry-After: ${reply.retryAfter}');
    expect(seconds, inInclusiveRange(1, max));
  }

  test('M9-AC7: a burst from one client IP gets 429 with Retry-After, and '
      'the line holds the rightmost X-Forwarded-For entry', () async {
    const forwarded = '203.0.113.7, 192.0.2.10';
    for (var i = 0; i < 8; i++) {
      expect((await list(forwarded)).status, HttpStatus.unauthorized);
    }
    expectRetryAfter(
      await list(forwarded),
      status: HttpStatus.tooManyRequests,
      max: 60,
    );
    expect(events('rate_limited').single, {
      'event': 'rate_limited',
      'ip': '192.0.2.10',
      'scope': 'ip',
      'retryAfter': isA<int>(),
    });
  });

  test(
    'M9-AC8: one token over its limit gets 429 from any client IP',
    () async {
      for (var i = 0; i < 4; i++) {
        expect(
          (await list('192.0.2.2$i', bearer: token)).status,
          HttpStatus.ok,
        );
      }
      expectRetryAfter(
        await list('192.0.2.30', bearer: token),
        status: HttpStatus.tooManyRequests,
        max: 60,
      );
      expect(events('rate_limited').single['scope'], 'token');
    },
  );

  test('M9-AC10, AC11: wrong tokens slow down, and a known-good token '
      'still passes', () async {
    const ip = '192.0.2.40';
    for (var i = 0; i < 3; i++) {
      expect(
        (await list(ip, bearer: 'atode_wrong$i')).status,
        HttpStatus.unauthorized,
      );
    }
    expectRetryAfter(
      await list(ip, bearer: 'atode_wrong4'),
      status: HttpStatus.tooManyRequests,
      max: 600,
    );
    expect(events('rate_limited').single['scope'], 'auth');
    // A locked client IP gets 429 with no token too.
    expect((await list(ip)).status, HttpStatus.tooManyRequests);

    // The token limit (4) is used up by AC8 in this window, so make a
    // second token, make it known-good from another IP, then use it.
    final session = await pod.createSession();
    final String good;
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 9002,
        githubLogin: 'user9002',
      );
      good = (await accounts.createClient(account.id!, 'M9 good')).token;
    } finally {
      await session.close();
    }
    expect((await list('192.0.2.41', bearer: good)).status, HttpStatus.ok);
    expect((await list(ip, bearer: good)).status, HttpStatus.ok);
  });

  test('M9-AC15, AC17: a blocked range gets 403 with Retry-After, and a '
      'known-good token passes', () async {
    expectRetryAfter(
      await list('198.18.0.5'),
      status: HttpStatus.forbidden,
      max: 600,
    );
    expect(events('bot_blocked').single['ip'], '198.18.0.5');

    final session = await pod.createSession();
    final String good;
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 9003,
        githubLogin: 'user9003',
      );
      good = (await accounts.createClient(account.id!, 'M9 block')).token;
    } finally {
      await session.close();
    }
    expect((await list('192.0.2.50', bearer: good)).status, HttpStatus.ok);
    expect((await list('198.18.0.5', bearer: good)).status, HttpStatus.ok);
  });

  test('M9-AC10: a token in the body or the query is not a credential, so '
      'the server does not check it', () async {
    // Serverpod 4 reads a token only from the Authorization header (#63).
    const ip = '192.0.2.60';
    final session = await pod.createSession();
    final String good;
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 9004,
        githubLogin: 'user9004',
      );
      good = (await accounts.createClient(account.id!, 'M9 carrier')).token;
    } finally {
      await session.close();
    }
    // A good token in the body or the query does not sign the request in.
    expect((await list(ip, bodyAuth: good)).status, HttpStatus.unauthorized);
    expect((await list(ip, queryAuth: good)).status, HttpStatus.unauthorized);
    // No token check runs, so no failure counts: the failure limit is 3,
    // and the IP is not locked after 6 such requests.
    for (final token in ['atode_wrong1', 'atode_wrong2']) {
      expect((await list(ip, bodyAuth: token)).status, HttpStatus.unauthorized);
      expect(
        (await list(ip, queryAuth: token)).status,
        HttpStatus.unauthorized,
      );
    }
    expect((await list(ip)).status, HttpStatus.unauthorized);
    // The same token in the header signs the request in.
    expect((await list(ip, bearer: good)).status, HttpStatus.ok);
  });

  test('M9-AC10: /livez does not check a token', () async {
    // Serverpod 4 checks only its own service secret on the health paths
    // (#63), so a wrong token there is not a failed token check.
    const ip = '192.0.2.70';
    Future<int> livez() async {
      final request = await http.getUrl(serverUri(pod, '/livez'));
      request.headers
        ..set('x-forwarded-for', ip)
        ..set('authorization', 'Bearer atode_wrong');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    // The failure limit is 3, so a counted failure would lock the fourth
    // request. The limit of one token is 4, so there is no fifth request.
    for (var i = 0; i < 4; i++) {
      expect(await livez(), HttpStatus.ok);
    }
    // The client IP is not locked: a call with no token gets 401, not 429.
    expect((await list(ip)).status, HttpStatus.unauthorized);
  });

  test('M9-AC10: the websocket paths answer 404', () async {
    for (final path in ['/websocket', '/v1/websocket']) {
      final request = await http.getUrl(serverUri(pod, path));
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.notFound, reason: path);
    }
  });

  test('M9-AC3: the server ignores X-Real-IP and Forwarded', () async {
    const forged = {'x-real-ip': '203.0.113.9', 'forwarded': 'for=203.0.113.9'};
    var limited = false;
    for (var i = 0; i < 9 && !limited; i++) {
      limited =
          (await list(null, headers: forged)).status ==
          HttpStatus.tooManyRequests;
    }
    expect(limited, isTrue);
    final ip = events('rate_limited').single['ip'];
    expect(ip, isNot('203.0.113.9'));
    expect(['127.0.0.1', '::1'], contains(ip));
  });
}
