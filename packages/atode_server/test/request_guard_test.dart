@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/guard/client_address.dart';
import 'package:atode_server/src/guard/guard_config.dart';
import 'package:atode_server/src/guard/guard_middleware.dart';
import 'package:atode_server/src/guard/request_guard.dart';
import 'package:test/test.dart';

final _proxy = InternetAddress('172.18.0.1');
final _stranger = InternetAddress('198.51.100.99');
final _trusted = GuardConfig.defaults.trustedProxies;

ClientAddress _via(String forwardedFor) =>
    resolveClient(_proxy, [forwardedFor], _trusted);

void main() {
  group('M9-AC1: the client IP is the rightmost X-Forwarded-For entry', () {
    test('from a trusted proxy peer', () {
      final client = _via('203.0.113.7, 198.51.100.4');
      expect(client.ip, '198.51.100.4');
      expect(client.key, '198.51.100.4');
      expect(client.badForwardedFor, isFalse);
    });

    test('over several header lines, the last line wins', () {
      final client = resolveClient(_proxy, [
        '203.0.113.7',
        '198.51.100.4, 192.0.2.10',
      ], _trusted);
      expect(client.ip, '192.0.2.10');
    });

    test('from loopback, also as an IPv4-mapped IPv6 peer', () {
      for (final peer in ['127.0.0.1', '::1', '::ffff:172.18.0.1']) {
        final client = resolveClient(InternetAddress(peer), [
          '192.0.2.10',
        ], _trusted);
        expect(client.ip, '192.0.2.10', reason: peer);
      }
    });
  });

  test('M9-AC2: a peer that is not a trusted proxy is the client IP', () {
    final client = resolveClient(_stranger, ['203.0.113.7'], _trusted);
    expect(client.ip, '198.51.100.99');
  });

  test('M9-AC3: X-Real-IP and Forwarded are not read', () {
    // resolveClient takes only X-Forwarded-For, so there is no way to pass
    // the other headers. With no X-Forwarded-For the peer is the client.
    final client = resolveClient(_proxy, null, _trusted);
    expect(client.ip, '172.18.0.1');
  });

  group('M9-AC4: a rightmost entry that is not an IP', () {
    test('makes the peer the client and marks the header', () {
      final client = _via('203.0.113.7, not-an-ip');
      expect(client.ip, '172.18.0.1');
      expect(client.badForwardedFor, isTrue);
    });

    test('gives the peer 5 bot points', () {
      final guard = _Guard();
      guard.check(_via('203.0.113.7, not-an-ip'));
      expect(guard.guard.score('172.18.0.1'), 5);
    });
  });

  test('M9-AC5: IPv6 clients share a /64 key, IPv4 clients do not', () {
    final a = _via('2001:db8:1:2::a');
    final b = _via('2001:db8:1:2:ffff::b');
    final c = _via('2001:db8:1:3::a');
    expect(a.ip, '2001:db8:1:2::a');
    expect(a.key, b.key);
    expect(a.key, isNot(c.key));
    expect(_via('192.0.2.1').key, isNot(_via('192.0.2.2').key));
  });

  group('M9-AC6: a bad setting stops the server and names the variable', () {
    for (final (name, value) in [
      ('ATODE_RATE_IP', '600'),
      ('ATODE_RATE_IP', '0/60'),
      ('ATODE_RATE_TOKEN', 'x/60'),
      ('ATODE_RATE_AUTH_FAILURES', '10/0'),
      ('ATODE_BOT_LOG_SCORE', '-1'),
      ('ATODE_BOT_BLOCK_SCORE', 'many'),
      ('ATODE_BOT_WINDOW', '0'),
      ('ATODE_BOT_MODE', 'shout'),
      ('ATODE_RATE_MAX_KEYS', '0'),
      ('ATODE_TRUSTED_PROXIES', '127.0.0.1/40'),
      ('ATODE_BLOCKED_RANGES', 'example.com/24'),
    ]) {
      test('$name=$value', () {
        expect(
          () => GuardConfig.fromEnvironment({name: value}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(name),
            ),
          ),
        );
      });
    }

    test('no variables give the defaults', () {
      final config = GuardConfig.fromEnvironment(const {});
      expect(config.ipLimit.count, 600);
      expect(config.ipLimit.window, const Duration(seconds: 60));
      expect(config.tokenLimit.count, 300);
      expect(config.authFailureLimit.count, 10);
      expect(config.authFailureLimit.window, const Duration(seconds: 600));
      expect(config.botLogScore, 10);
      expect(config.botBlockScore, 50);
      expect(config.botWindow, const Duration(seconds: 600));
      expect(config.botMode, BotMode.block);
      expect(config.maxKeys, 50000);
      expect(config.blockedRanges, isEmpty);
    });
  });

  group('M9-AC7: the IP limit', () {
    test('request N + 1 gets 429 with the seconds left, rounded up', () {
      final guard = _Guard(env: {'ATODE_RATE_IP': '3/60'});
      final client = _via('192.0.2.1');
      for (var i = 0; i < 3; i++) {
        expect(guard.check(client), isA<Pass>());
      }
      guard.advance(const Duration(seconds: 20, milliseconds: 500));
      final verdict = guard.check(client);
      expect(verdict, isA<Reject>());
      verdict as Reject;
      expect(verdict.status, 429);
      expect(verdict.scope, 'ip');
      expect(verdict.retryAfter, 40);
    });

    test('Retry-After is at least 1', () {
      final guard = _Guard(env: {'ATODE_RATE_IP': '1/60'});
      final client = _via('192.0.2.1');
      guard.check(client);
      guard.advance(const Duration(seconds: 59, milliseconds: 999));
      expect((guard.check(client) as Reject).retryAfter, 1);
    });

    test('another client IP has its own count', () {
      final guard = _Guard(env: {'ATODE_RATE_IP': '1/60'});
      guard.check(_via('192.0.2.1'));
      expect(guard.check(_via('192.0.2.2')), isA<Pass>());
    });
  });

  test('M9-AC8: the token limit counts across client IPs', () {
    final guard = _Guard(env: {'ATODE_RATE_TOKEN': '2/60'});
    const token = 'atode_token';
    expect(guard.check(_via('192.0.2.1'), token: token), isA<Pass>());
    expect(guard.check(_via('192.0.2.2'), token: token), isA<Pass>());
    final verdict = guard.check(_via('192.0.2.3'), token: token) as Reject;
    expect(verdict.status, 429);
    expect(verdict.scope, 'token');
    expect(verdict.retryAfter, 60);
  });

  test('M9-AC9: a new window starts after the old one ends', () {
    final guard = _Guard(env: {'ATODE_RATE_IP': '1/60'});
    final client = _via('192.0.2.1');
    guard.check(client);
    expect(guard.check(client), isA<Reject>());
    guard.advance(const Duration(seconds: 60));
    expect(guard.check(client), isA<Pass>());
    expect(guard.check(client), isA<Reject>());
  });

  group('M9-AC8, AC10: the token is read the way Serverpod reads it', () {
    test('every header form of one token gives the same token', () {
      final basic = base64.encode(utf8.encode('tok'));
      for (final header in [
        'Bearer tok',
        'bearer tok',
        'BEARER tok',
        'Basic $basic',
        'tok',
      ]) {
        expect(requestCredential(header, const {}), 'tok', reason: header);
      }
    });

    test('the auth query parameter counts when there is no header', () {
      expect(requestCredential(null, const {'auth': 'tok'}), 'tok');
      expect(requestCredential('Bearer a', const {'auth': 'b'}), 'a');
      expect(requestCredential(null, const {}), isNull);
    });

    test('a header that does not unwrap is the token itself', () {
      expect(requestCredential('Bearer a b', const {}), 'Bearer a b');
    });
  });

  group('M9-AC10: the failed authentication limit', () {
    test('N failures block the next request, with or without a token', () {
      final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '2/600'});
      final client = _via('192.0.2.1');
      for (var i = 0; i < 2; i++) {
        expect(guard.call(client, token: 'bad$i', status: 401), isNull);
      }
      guard.advance(const Duration(seconds: 100));
      final verdict = guard.check(client, token: 'bad3') as Reject;
      expect(verdict.status, 429);
      expect(verdict.scope, 'auth');
      expect(verdict.retryAfter, 500);
      // A token can also come in the request body, which the guard does not
      // read. So a request with no token is blocked too.
      expect((guard.check(client) as Reject).scope, 'auth');
    });

    test('a request with no token is not a failure', () {
      final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '1/600'});
      final client = _via('192.0.2.1');
      guard.call(client, status: 401);
      guard.call(client, status: 401);
      expect(guard.check(client, token: 'x'), isA<Pass>());
    });

    test('a valid token is not a failure', () {
      final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '1/600'});
      final client = _via('192.0.2.1');
      guard.call(client, token: 'good', valid: true);
      guard.call(client, token: 'good', valid: true);
      expect(guard.check(client, token: 'other'), isA<Pass>());
    });

    test('checks in flight count, so a parallel burst gets no lookup', () {
      final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '3/600'});
      final client = _via('192.0.2.1');
      final tickets = <AuthTicket?>[];
      for (var i = 0; i < 5; i++) {
        final request = guard.request(client, token: 'bad$i');
        expect(guard.guard.check(request), isA<Pass>());
        tickets.add(guard.guard.beginAuth(request, 'bad$i'));
      }
      // Three may run the lookup. The other two are refused at once and
      // count as failures.
      expect(tickets.where((t) => t != null), hasLength(3));
      for (final ticket in tickets.whereType<AuthTicket>()) {
        guard.guard.endAuth(ticket, authenticated: false);
      }
      expect((guard.check(client, token: 'bad9') as Reject).scope, 'auth');
    });
  });

  test('M9-AC11: a known-good token passes the failure limit', () {
    final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '1/600'});
    final client = _via('192.0.2.1');
    guard.guard.markAuthenticated('good');
    guard.call(client, token: 'bad', status: 401);
    expect(guard.check(client, token: 'bad'), isA<Reject>());
    expect(guard.check(client, token: 'good'), isA<Pass>());
    final request = guard.request(client, token: 'good');
    expect(guard.guard.beginAuth(request, 'good'), isNotNull);
    // A token is known-good for the bot window after it authenticated.
    guard.advance(const Duration(seconds: 601));
    guard.call(client, token: 'bad', status: 401);
    expect(guard.check(client, token: 'good'), isA<Reject>());
  });

  test('M9-AC11: each authentication restarts the known-good time', () {
    final guard = _Guard(env: {'ATODE_RATE_AUTH_FAILURES': '1/600'});
    final client = _via('192.0.2.1');
    guard.guard.markAuthenticated('good');
    guard.advance(const Duration(seconds: 590));
    guard.guard.markAuthenticated('good');
    guard.advance(const Duration(seconds: 60));
    guard.call(client, token: 'bad', status: 401);
    expect(guard.check(client, token: 'good'), isA<Pass>());
  });

  group('M9-AC12: the key cap', () {
    test('drops expired keys first, then the oldest', () {
      final guard = _Guard(
        env: {'ATODE_RATE_MAX_KEYS': '3', 'ATODE_RATE_IP': '1/60'},
      );
      guard.check(_via('192.0.2.1'));
      guard.advance(const Duration(seconds: 30));
      guard.check(_via('192.0.2.2'));
      guard.check(_via('192.0.2.3'));
      guard.advance(const Duration(seconds: 31));
      // 192.0.2.1 has expired. It goes first, and the others stay.
      guard.check(_via('192.0.2.4'));
      expect(guard.guard.trackedIpKeys, 3);
      expect(guard.check(_via('192.0.2.2')), isA<Reject>());
      // None has expired now: the oldest, 192.0.2.2, goes.
      guard.check(_via('192.0.2.5'));
      expect(guard.guard.trackedIpKeys, 3);
      expect(guard.check(_via('192.0.2.3')), isA<Reject>());
    });

    test('a flood of new addresses stays at the cap', () {
      final guard = _Guard(env: {'ATODE_RATE_MAX_KEYS': '10'});
      for (var i = 0; i < 1000; i++) {
        guard.call(
          _via('10.0.${i ~/ 256}.${i % 256}'),
          token: 't$i',
          status: 401,
        );
      }
      expect(guard.guard.trackedIpKeys, lessThanOrEqualTo(10));
      expect(guard.guard.trackedKeys, lessThanOrEqualTo(10 * 5));
    });
  });

  test('M9-AC13: the score is the sum of the signal points', () {
    final guard = _Guard(
      env: {
        'ATODE_RATE_IP': '2/60',
        'ATODE_BOT_LOG_SCORE': '1000',
        'ATODE_BOT_BLOCK_SCORE': '1000',
      },
    );
    final client = _via('192.0.2.1');
    guard.call(client, token: 'bad', status: 401); // 1
    guard.call(client, status: 404, userAgent: false); // 1 + 1
    guard.check(client); // 429: 2
    expect(guard.guard.score('192.0.2.1'), 5);
    guard.advance(const Duration(seconds: 600));
    expect(guard.guard.score('192.0.2.1'), 0);
  });

  test('M9-AC14: one bot_score line when the log score is reached', () {
    final guard = _Guard(env: {'ATODE_BOT_LOG_SCORE': '3'});
    final client = _via('192.0.2.1');
    for (var i = 0; i < 5; i++) {
      guard.call(client, status: 404, userAgent: false);
    }
    final lines = guard.events('bot_score');
    expect(lines, hasLength(1));
    expect(lines.single['ip'], '192.0.2.1');
    expect(lines.single['score'], 4);
    expect(lines.single['signals'], {'not_found': 2, 'no_user_agent': 2});
    guard.advance(const Duration(seconds: 600));
    for (var i = 0; i < 2; i++) {
      guard.call(client, status: 404, userAgent: false);
    }
    expect(guard.events('bot_score'), hasLength(2));
  });

  group('M9-AC15: block mode', () {
    test('blocks with 403 until the window ends, and logs it once', () {
      final guard = _Guard(env: {'ATODE_BOT_BLOCK_SCORE': '4'});
      final client = _via('192.0.2.1');
      for (var i = 0; i < 2; i++) {
        guard.call(client, status: 404, userAgent: false);
      }
      guard.advance(const Duration(seconds: 100));
      final verdict = guard.check(client) as Reject;
      expect(verdict.status, 403);
      expect(verdict.scope, 'bot');
      expect(verdict.retryAfter, 500);
      expect(guard.check(client), isA<Reject>());
      expect(guard.events('bot_blocked').single, {
        'event': 'bot_blocked',
        'ip': '192.0.2.1',
        'scope': 'bot',
        'retryAfter': 500,
        'score': 4,
      });
      guard.advance(const Duration(seconds: 500));
      expect(guard.check(client), isA<Pass>());
    });

    test('a known-good token passes the block', () {
      final guard = _Guard(env: {'ATODE_BOT_BLOCK_SCORE': '2'});
      final client = _via('192.0.2.1');
      guard.guard.markAuthenticated('good');
      guard.call(client, status: 404, userAgent: false);
      expect(guard.check(client), isA<Reject>());
      expect(guard.check(client, token: 'good'), isA<Pass>());
    });
  });

  test('M9-AC16: log mode logs and does not block', () {
    final guard = _Guard(
      env: {
        'ATODE_BOT_MODE': 'log',
        'ATODE_BOT_LOG_SCORE': '2',
        'ATODE_BOT_BLOCK_SCORE': '2',
      },
    );
    final client = _via('192.0.2.1');
    for (var i = 0; i < 3; i++) {
      guard.call(client, status: 404, userAgent: false);
    }
    expect(guard.check(client), isA<Pass>());
    expect(guard.events('bot_score'), hasLength(1));
    expect(guard.events('bot_blocked'), isEmpty);
  });

  test('M9-AC17: a client IP in a blocked range gets 403', () {
    final guard = _Guard(
      env: {'ATODE_BLOCKED_RANGES': '192.0.2.0/24, 2001:db8::/32'},
    );
    expect((guard.check(_via('192.0.2.77')) as Reject).status, 403);
    expect((guard.check(_via('2001:db8:5::1')) as Reject).status, 403);
    expect(guard.check(_via('198.51.100.1')), isA<Pass>());
  });

  group('M9-AC18: rejection lines', () {
    test('are JSON with event, ip, scope, and retryAfter, once a window', () {
      final guard = _Guard(env: {'ATODE_RATE_IP': '1/60'});
      final client = _via('192.0.2.1');
      for (var i = 0; i < 4; i++) {
        guard.check(client);
      }
      final lines = guard.events('rate_limited');
      expect(lines, hasLength(1));
      expect(lines.single, {
        'event': 'rate_limited',
        'ip': '192.0.2.1',
        'scope': 'ip',
        'retryAfter': 60,
      });
    });

    test('never hold the token or its hash', () {
      final guard = _Guard(
        env: {
          'ATODE_RATE_TOKEN': '1/60',
          'ATODE_RATE_AUTH_FAILURES': '1/600',
          'ATODE_BOT_LOG_SCORE': '1',
          'ATODE_BOT_BLOCK_SCORE': '6',
        },
      );
      // Built here, so the secret scan does not see a token in the source.
      final token = 'atode_${'A' * 43}';

      final client = _via('192.0.2.1');
      for (var i = 0; i < 6; i++) {
        guard.call(client, token: token, status: 401, userAgent: false);
      }
      expect(guard.lines, isNotEmpty);
      for (final line in guard.lines) {
        expect(line, isNot(contains(token)));
        expect(line, isNot(contains(hashToken(token))));
      }
    });
  });

  test('M9-AC19: a normal request writes no line', () {
    final guard = _Guard();
    for (var i = 0; i < 100; i++) {
      guard.call(_via('192.0.2.1'), token: 'good', valid: true, status: 200);
    }
    expect(guard.lines, isEmpty);
  });
}

/// A [RequestGuard] with a fake clock that keeps its log lines.
final class _Guard {
  _Guard({Map<String, String> env = const {}}) {
    guard = RequestGuard(
      GuardConfig.fromEnvironment(env),
      clock: () => _now,
      log: lines.add,
    );
  }

  late final RequestGuard guard;
  final lines = <String>[];
  DateTime _now = DateTime.utc(2026, 12, 8);

  void advance(Duration by) => _now = _now.add(by);

  GuardRequest request(
    ClientAddress client, {
    String? token,
    bool userAgent = true,
  }) =>
      GuardRequest(client: client, credential: token, hasUserAgent: userAgent);

  Verdict check(ClientAddress client, {String? token, bool userAgent = true}) =>
      guard.check(request(client, token: token, userAgent: userAgent));

  /// Runs a request the way the middleware and the authentication handler
  /// do: check it, look up its [token] (valid or not) when it has one, and
  /// finish it with [status]. Returns the rejection, or null.
  Reject? call(
    ClientAddress client, {
    String? token,
    bool valid = false,
    int status = 200,
    bool userAgent = true,
  }) {
    final r = request(client, token: token, userAgent: userAgent);
    final verdict = guard.check(r);
    if (verdict is Reject) return verdict;
    if (token != null) {
      final ticket = guard.beginAuth(r, token);
      if (ticket != null) guard.endAuth(ticket, authenticated: valid);
    }
    guard.finish(r, status);
    return null;
  }

  List<Map<String, Object?>> events(String name) => [
    for (final line in lines)
      if ((jsonDecode(line) as Map<String, Object?>)['event'] == name)
        jsonDecode(line) as Map<String, Object?>,
  ];
}
