/// Tests of the `sentry local` envelope writer (GH-36).
library;

import 'dart:convert';

import 'package:atode_core/sentry_envelope.dart';
import 'package:test/test.dart';

/// A fake token, built at run time so that no token literal is in the code.
String fakeToken([String kind = '']) => 'atode_$kind${'Ab3_' * 10}xyz';

final fixedTime = DateTime.utc(2026, 12, 12, 6, 30, 5);

const vmTrace = '''
#0      LinkEndpoint.save (package:atode_server/src/links/link_endpoint.dart:42:7)
#1      _rootRunUnary (dart:async/zone.dart:1546:13)
<asynchronous suspension>
#2      main (file:///Users/dev/atode/bin/main.dart:9:3)
''';

const v8Trace = '''
Error: boom
    at Object.wrapException (http://localhost:8190/main.dart.js:4:19)
    at LinkList.render (http://localhost:8190/main.dart.js:120:33)
    at chrome-extension://abcdefghijklmnop/background.dart.js:77:5
''';

List<Object?> lines(String envelope) => [
  for (final line in const LineSplitter().convert(envelope)) jsonDecode(line),
];

Map<String, Object?> eventOf(String envelope) =>
    lines(envelope)[2]! as Map<String, Object?>;

Map<String, Object?> exceptionOf(String envelope) {
  final values =
      (eventOf(envelope)['exception']! as Map<String, Object?>)['values']!
          as List<Object?>;
  return values.single! as Map<String, Object?>;
}

String envelopeFor(Object error, {String trace = vmTrace, int port = 8969}) =>
    errorEnvelope(
      error: error,
      stackTrace: StackTrace.fromString(trace),
      platform: 'dart',
      logger: 'atode_server',
      tags: {'endpoint': 'link', 'method': 'save'},
      port: port,
      now: fixedTime,
      eventId: 'a' * 32,
    );

void main() {
  group('receiver URL', () {
    test('GH36-AC9: the default receiver is the loopback envelope route', () {
      expect(
        sentryLocalReceiver().toString(),
        'http://127.0.0.1:8969/api/0/envelope/',
      );
      expect(
        sentryLocalReceiver(port: 9001).toString(),
        'http://127.0.0.1:9001/api/0/envelope/',
      );
    });

    test('GH36-AC9: only http on a loopback host is a receiver', () {
      for (final ok in [
        'http://127.0.0.1:8969/api/0/envelope/',
        'http://localhost:8969/api/0/envelope/',
        'http://[::1]:8969/api/0/envelope/',
      ]) {
        expect(isLoopbackReceiver(Uri.parse(ok)), isTrue, reason: ok);
      }
      for (final bad in [
        'https://o1.ingest.us.sentry.io/api/1/envelope/',
        'http://10.0.0.5:8969/api/0/envelope/',
        'http://127.0.0.1.example.com:8969/',
        'https://127.0.0.1:8969/api/0/envelope/',
        'file:///tmp/x',
      ]) {
        expect(isLoopbackReceiver(Uri.parse(bad)), isFalse, reason: bad);
      }
    });

    test('GH36-AC9: a port outside 1 to 65535 is refused', () {
      expect(() => sentryLocalReceiver(port: 0), throwsArgumentError);
      expect(() => sentryLocalReceiver(port: 70000), throwsArgumentError);
    });
  });

  group('envelope', () {
    test('GH36-AC4: three JSON lines: header, item header, event', () {
      final envelope = envelopeFor(StateError('save failed'));
      final parts = lines(envelope);
      expect(parts, hasLength(3));
      final header = parts[0]! as Map<String, Object?>;
      expect(header['event_id'], 'a' * 32);
      expect(header['dsn'], 'http://atode@127.0.0.1:8969/0');
      expect(header['sent_at'], '2026-12-12T06:30:05.000Z');
      final item = parts[1]! as Map<String, Object?>;
      expect(item['type'], 'event');
      expect(
        item['length'],
        utf8.encode(const LineSplitter().convert(envelope)[2]).length,
      );
    });

    test('GH36-AC4: the event has the type, the message, and the tags', () {
      final envelope = envelopeFor(StateError('save failed'));
      final event = eventOf(envelope);
      expect(event['event_id'], 'a' * 32);
      expect(event['platform'], 'dart');
      expect(event['level'], 'error');
      expect(event['logger'], 'atode_server');
      expect(event['timestamp'], '2026-12-12T06:30:05.000Z');
      expect(event['tags'], {'endpoint': 'link', 'method': 'save'});
      final exception = exceptionOf(envelope);
      expect(exception['type'], 'StateError');
      expect(exception['value'], 'Bad state: save failed');
    });

    test('GH36-AC4: VM frames are parsed, oldest first', () {
      final frames =
          ((exceptionOf(envelopeFor(StateError('x')))['stacktrace']!
                      as Map<String, Object?>)['frames']!
                  as List<Object?>)
              .cast<Map<String, Object?>>();
      expect(frames, hasLength(3));
      expect(frames.last, {
        'function': 'LinkEndpoint.save',
        'filename': 'package:atode_server/src/links/link_endpoint.dart',
        'lineno': 42,
        'colno': 7,
        'in_app': true,
      });
      expect(frames[1]['filename'], 'dart:async/zone.dart');
      expect(frames[1]['in_app'], isFalse);
      expect(frames.first['function'], 'main');
    });

    test('GH36-AC5: V8 frames of compiled JavaScript are parsed', () {
      final frames =
          ((exceptionOf(
                        envelopeFor(StateError('x'), trace: v8Trace),
                      )['stacktrace']!
                      as Map<String, Object?>)['frames']!
                  as List<Object?>)
              .cast<Map<String, Object?>>();
      expect(frames, hasLength(3));
      expect(frames.last['function'], 'Object.wrapException');
      expect(frames.last['filename'], 'http://localhost:8190/main.dart.js');
      expect(frames.last['lineno'], 4);
      expect(frames.first['function'], '?');
      expect(
        frames.first['filename'],
        'chrome-extension://abcdefghijklmnop/background.dart.js',
      );
      expect(frames.first['colno'], 5);
    });

    test(
      'GH36-AC4: an unknown trace format keeps no frames but still sends',
      () {
        final exception = exceptionOf(
          envelopeFor(StateError('x'), trace: 'nothing useful'),
        );
        expect(exception.containsKey('stacktrace'), isFalse);
        expect(exception['value'], 'Bad state: x');
      },
    );

    test('GH36-AC4: a new event id is 32 lowercase hexadecimal characters', () {
      final envelope = errorEnvelope(
        error: 'boom',
        stackTrace: null,
        platform: 'javascript',
        logger: 'atode_web',
        port: 8969,
      );
      expect(eventOf(envelope)['event_id'], matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(exceptionOf(envelope)['type'], 'String');
    });
  });

  test('GH36-AC4: a generated _NameImpl type shows as Name', () {
    final envelope = envelopeFor(_InvalidListRequestImpl());
    expect(exceptionOf(envelope)['type'], 'InvalidListRequest');
  });

  group('reporter', () {
    test('GH36-AC5: report posts one envelope to the loopback receiver', () {
      final sent = <(Uri, String)>[];
      final reporter = ErrorReporter(
        logger: 'atode_web',
        platform: 'javascript',
        port: 9200,
        send: (uri, body) => sent.add((uri, body)),
      );
      reporter.report(StateError('web boom'), StackTrace.fromString(v8Trace));
      final (uri, body) = sent.single;
      expect(uri.toString(), 'http://127.0.0.1:9200/api/0/envelope/');
      expect(eventOf(body)['logger'], 'atode_web');
      expect(exceptionOf(body)['value'], 'Bad state: web boom');
    });

    test('GH36-AC6: reportJs keeps the JavaScript error name as the type', () {
      final sent = <String>[];
      ErrorReporter(
        logger: 'atode_extension',
        platform: 'javascript',
        send: (uri, body) => sent.add(body),
      ).reportJs('TypeError', 'x is not a function', v8Trace);
      final exception = exceptionOf(sent.single);
      expect(exception['type'], 'TypeError');
      expect(exception['value'], 'x is not a function');
      expect(exception.containsKey('stacktrace'), isTrue);
    });

    test('GH36-AC5: a failing send never throws', () {
      final reporter = ErrorReporter(
        logger: 'atode_web',
        platform: 'javascript',
        send: (uri, body) => throw StateError('offline'),
      );
      expect(() => reporter.report('x', null), returnsNormally);
    });

    test('GH36-AC5: at most 100 reports, so an error loop cannot flood', () {
      var count = 0;
      final reporter = ErrorReporter(
        logger: 'atode_web',
        platform: 'javascript',
        send: (uri, body) => count++,
      );
      for (var i = 0; i < 150; i++) {
        reporter.report('x', null);
      }
      expect(count, 100);
    });
  });

  group('scrubbing', () {
    test(
      'GH36-AC8: tokens, bearer values, cookies, and queries are removed',
      () {
        final secrets = [
          fakeToken(),
          fakeToken('at_'),
          'atode_rt_${'0' * 32}${'Ab3_' * 10}xyz',
          'f' * 64,
          'abc.def.ghi-not-hex',
        ];
        final message =
            'token ${secrets[0]} access ${secrets[1]} refresh '
            '${secrets[2]} legacy ${secrets[3]} Authorization: Bearer '
            '${secrets[4]} Cookie: atode_session=s3cr3t; other=1 '
            'url https://atode.nakamadevs.com/v1/link?auth=hidden&x=1 end';
        final envelope = envelopeFor(
          StateError(message),
          trace: '''
#0      f (https://atode.nakamadevs.com/app.js?auth=frame-secret:1:1)
''',
        );
        for (final secret in [...secrets, 's3cr3t', 'hidden', 'frame-secret']) {
          expect(envelope, isNot(contains(secret)), reason: secret);
        }
        final value = exceptionOf(envelope)['value']! as String;
        expect(value, contains('[token]'));
        expect(value, contains('Bearer [redacted]'));
        expect(value, contains('Cookie: [redacted]'));
        expect(value, contains('https://atode.nakamadevs.com/v1/link?[query]'));
        expect(value, endsWith('end'));
      },
    );

    test('GH36-AC8: fragments, bare queries, and URL credentials go', () {
      final cases = {
        'http://127.0.0.1:8080/invite#code=frag-secret':
            'http://127.0.0.1:8080/invite#[fragment]',
        'GET /signin/callback?code=path-secret&state=abc failed':
            'GET /signin/callback?[query] failed',
        'https://user:url-pass@example.test/x':
            'https://[redacted]@example.test/x',
        'see https://example.test/a#top.':
            'see https://example.test/a#[fragment]',
      };
      cases.forEach((input, expected) {
        expect(scrub(input), expected, reason: input);
      });
    });

    test('GH36-AC8: quoted cookies, any authorization, and codes go', () {
      final recovery = 'ABCDEFGHJKMNPQRSTUVW';
      final inputs = [
        "{'cookie': 'other=c-secret; atode_session=s-secret'}",
        '{"authorization": "Token t-secret"}',
        'authorization: Digest d-secret',
        '{"recoveryCode": "$recovery", "x": 1}',
        'code ABCDE-FGHJK-MNPQR-STUVW used',
      ];
      for (final input in inputs) {
        final out = scrub(input);
        for (final secret in [
          'c-secret',
          's-secret',
          't-secret',
          'd-secret',
          recovery,
          'ABCDE-FGHJK-MNPQR-STUVW',
        ]) {
          expect(out, isNot(contains(secret)), reason: '$input -> $out');
        }
      }
      expect(scrub("{'cookie': 'a=b'}"), "{'cookie': '[redacted]'}");
    });

    test('GH36-AC8: a given type is scrubbed and cut too', () {
      final envelope = errorEnvelope(
        error: 'x',
        stackTrace: null,
        platform: 'javascript',
        logger: 'atode_web',
        port: 8969,
        type: 'Error ${fakeToken()} ${'y' * 500}',
      );
      final type = exceptionOf(envelope)['type']! as String;
      expect(type, isNot(contains(fakeToken())));
      expect(type.length, lessThanOrEqualTo(200));
    });

    test('GH36-AC8: ordinary text stays', () {
      for (final text in [
        'StateError: Bad state: list is empty',
        'The limit must be between 1 and 500, not 0.',
        'https://example.test/v1/link',
        'Is CONFIGURATION_INVALID set?',
      ]) {
        expect(scrub(text), text);
      }
    });

    test('GH36-AC8: a long message is cut to 2000 characters', () {
      final value =
          exceptionOf(envelopeFor(StateError('x' * 5000)))['value']! as String;
      expect(value.length, lessThanOrEqualTo(2000));
    });

    test('GH36-AC8: tags are scrubbed too', () {
      final envelope = errorEnvelope(
        error: 'x',
        stackTrace: null,
        platform: 'dart',
        logger: 'atode_server',
        tags: {'path': '/v1/link?auth=${fakeToken()}'},
        port: 8969,
      );
      expect(envelope, isNot(contains(fakeToken())));
    });
  });
}

// ignore: camel_case_types
class _InvalidListRequestImpl implements Exception {}
