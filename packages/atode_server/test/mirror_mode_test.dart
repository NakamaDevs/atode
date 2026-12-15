import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/mirror/mirror_mode.dart';
import 'package:test/test.dart';

/// A synthetic standby state, as Postgres gives it.
const _standby = MirrorState(
  inRecovery: true,
  receiver: 'streaming',
  replayDelaySeconds: 0.4,
  unappliedBytes: 0,
);

const _promoted = MirrorState(inRecovery: false);

void main() {
  group('GH-86 decision 4: ATODE_MIRROR turns mirror mode on', () {
    test('true turns it on; no value or false leaves it off', () {
      expect(readMirrorMode(const {}), isFalse);
      expect(readMirrorMode(const {'ATODE_MIRROR': 'false'}), isFalse);
      expect(readMirrorMode(const {'ATODE_MIRROR': ' '}), isFalse);
      expect(readMirrorMode(const {'ATODE_MIRROR': 'true'}), isTrue);
      expect(readMirrorMode(const {'ATODE_MIRROR': ' TRUE '}), isTrue);
    });

    test('another value stops the start, with the name of the variable', () {
      expect(
        () => readMirrorMode(const {'ATODE_MIRROR': 'yes'}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('ATODE_MIRROR'),
          ),
        ),
      );
    });
  });

  group('GH86-AC2: the mirror status', () {
    test('a standby is a mirror, with its delay', () {
      expect(_standby.toJson(), {
        'role': 'mirror',
        'inRecovery': true,
        'receiver': 'streaming',
        'replayDelaySeconds': 0.4,
        'unappliedBytes': 0,
      });
    });

    test('a database out of recovery is a main server', () {
      expect(_promoted.toJson(), {
        'role': 'main',
        'inRecovery': false,
        'receiver': null,
        'replayDelaySeconds': null,
        'unappliedBytes': null,
      });
    });

    test('a Postgres row gives the state', () {
      expect(
        MirrorState.fromRow([true, 'streaming', '1.25', 4096]).toJson(),
        _standby.toJson()
          ..['replayDelaySeconds'] = 1.25
          ..['unappliedBytes'] = 4096,
      );
      expect(
        MirrorState.fromRow([false, null, null, null]).toJson(),
        _promoted.toJson(),
      );
    });

    test('the query reads only the recovery functions and views', () {
      expect(mirrorStateQuery, contains('pg_is_in_recovery()'));
      expect(mirrorStateQuery, contains('pg_stat_wal_receiver'));
      expect(mirrorStateQuery, contains('pg_last_xact_replay_timestamp()'));
      expect(
        mirrorStateQuery.toUpperCase(),
        isNot(
          anyOf(contains('INSERT'), contains('UPDATE'), contains('DELETE')),
        ),
      );
    });
  });

  group('GH86-AC1 and AC3: the mirror gate', () {
    late HttpClient http;
    setUp(() => http = HttpClient());
    tearDown(() => http.close(force: true));

    Future<(int, Map<String, String>, Object?)> call(
      MirrorGate gate,
      String method,
      String path,
    ) async {
      final request = await http.openUrl(
        method,
        Uri.parse('http://127.0.0.1:${gate.port}$path'),
      );
      if (method == 'POST') request.write('{"links":[]}');
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      final headers = <String, String>{};
      response.headers.forEach((name, values) => headers[name] = values.join());
      return (
        response.statusCode,
        headers,
        body.isEmpty ? null : jsonDecode(body),
      );
    }

    test('a standby answers 503 to every request but the status', () async {
      final gate = await MirrorGate.start(
        read: () async => _standby,
        port: 0,
        interval: const Duration(hours: 1),
      );
      addTearDown(gate.close);
      for (final (method, path) in [
        ('POST', '/link/save'),
        ('GET', '/'),
        ('GET', '/app/main.dart.js'),
        ('POST', '/mcp'),
        ('GET', '/mirror/status/x'),
      ]) {
        final (status, headers, body) = await call(gate, method, path);
        expect(status, 503, reason: '$method $path');
        expect(headers['retry-after'], '30', reason: path);
        expect(headers['content-type'], startsWith('application/json'));
        expect(body, {
          'mirror': true,
          'message':
              'This Atode server is a mirror. It takes no requests until '
              'it is promoted.',
        });
      }
      final (status, _, body) = await call(gate, 'GET', '/mirror/status');
      expect(status, 200);
      expect(body, _standby.toJson());
      expect(gate.promoted, isA<Future<void>>());
    });

    test(
      'the gate closes its port when the database leaves recovery',
      () async {
        var state = _standby;
        final gate = await MirrorGate.start(
          read: () async => state,
          port: 0,
          interval: const Duration(milliseconds: 20),
        );
        final port = gate.port!;
        var done = false;
        unawaited(gate.promoted.then((_) => done = true));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(done, isFalse);

        state = _promoted;
        await gate.promoted.timeout(const Duration(seconds: 2));
        await expectLater(
          Socket.connect('127.0.0.1', port),
          throwsA(isA<SocketException>()),
        );
      },
    );

    test('a promoted database opens no gate', () async {
      final gate = await MirrorGate.start(
        read: () async => _promoted,
        port: 0,
        interval: const Duration(hours: 1),
      );
      expect(gate.port, isNull);
      await gate.promoted.timeout(const Duration(seconds: 1));
    });

    test('a database that does not answer keeps the gate shut', () async {
      var calls = 0;
      final gate = await MirrorGate.start(
        read: () async {
          calls++;
          throw const SocketException('Connection refused');
        },
        port: 0,
        interval: const Duration(milliseconds: 20),
      );
      addTearDown(gate.close);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(calls, greaterThan(1));
      final (status, _, body) = await call(gate, 'GET', '/mirror/status');
      expect(status, 503);
      expect(body, {
        'role': 'mirror',
        'error': 'The database does not answer.',
      });
      final (save, _, _) = await call(gate, 'POST', '/link/save');
      expect(save, 503);
    });
  });

  group('GH86-AC2: the status after a takeover', () {
    test('only GET /mirror/status is the status path', () {
      expect(isMirrorStatusPath('GET', '/mirror/status'), isTrue);
      expect(isMirrorStatusPath('HEAD', '/mirror/status'), isFalse);
      expect(isMirrorStatusPath('POST', '/mirror/status'), isFalse);
      expect(isMirrorStatusPath('GET', '/mirror/status/'), isFalse);
      expect(isMirrorStatusPath('GET', '/mirror'), isFalse);
    });
  });
}
