@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_server/src/telemetry/tracing.dart';
import 'package:test/test.dart';

/// The variables that `mise run dev` gives the server through Aspire.
const aspire = {
  'OTEL_EXPORTER_OTLP_ENDPOINT': 'https://localhost:50478',
  'OTEL_EXPORTER_OTLP_PROTOCOL': 'http/json',
  'OTEL_EXPORTER_OTLP_HEADERS': 'x-otlp-api-key=dashboard-key',
  'OTEL_SERVICE_NAME': 'server',
  'OTEL_RESOURCE_ATTRIBUTES': 'service.instance.id=abc123',
};

void main() {
  group('GH35-AC10: when the server traces', () {
    TraceConfig? read(
      Map<String, String> environment, {
      String runMode = 'development',
      List<String>? warnings,
    }) => TraceConfig.fromEnvironment(
      environment,
      runMode: runMode,
      warn: warnings?.add,
    );

    test('development with the Aspire variables', () {
      final config = read(aspire)!;
      expect(config.endpoint, Uri.parse('https://localhost:50478'));
      expect(config.headers, {'x-otlp-api-key': 'dashboard-key'});
      expect(config.resource, {
        'service.instance.id': 'abc123',
        'service.name': 'server',
      });
      expect(config.certificateDirectory, isNull);
    });

    test('no endpoint: no traces, and no warning', () {
      final warnings = <String>[];
      expect(read({}, warnings: warnings), isNull);
      expect(
        read({'OTEL_EXPORTER_OTLP_ENDPOINT': ''}, warnings: warnings),
        isNull,
      );
      expect(warnings, isEmpty);
    });

    test('production, staging, and test never trace', () {
      for (final mode in ['production', 'staging', 'test']) {
        final warnings = <String>[];
        expect(read(aspire, runMode: mode, warnings: warnings), isNull);
        expect(warnings, isEmpty, reason: mode);
      }
    });

    test('an endpoint off this machine is refused with a warning', () {
      for (final endpoint in [
        'https://otel.example.com:4318',
        'https://10.0.0.5:4318',
        'ftp://localhost:21',
        'not a url',
      ]) {
        final warnings = <String>[];
        expect(
          read({
            ...aspire,
            'OTEL_EXPORTER_OTLP_ENDPOINT': endpoint,
          }, warnings: warnings),
          isNull,
          reason: endpoint,
        );
        expect(warnings.single, contains('on localhost'));
        expect(warnings.single, isNot(contains('example.com')));
      }
    });

    test('127.0.0.1 and ::1 are this machine', () {
      for (final endpoint in ['http://127.0.0.1:4318', 'http://[::1]:4318']) {
        expect(
          read({...aspire, 'OTEL_EXPORTER_OTLP_ENDPOINT': endpoint}),
          isNotNull,
          reason: endpoint,
        );
      }
    });

    test('another protocol is refused with a warning', () {
      for (final protocol in ['grpc', 'http/protobuf', null]) {
        final warnings = <String>[];
        final environment = {...aspire};
        if (protocol == null) {
          environment.remove('OTEL_EXPORTER_OTLP_PROTOCOL');
        } else {
          environment['OTEL_EXPORTER_OTLP_PROTOCOL'] = protocol;
        }
        expect(read(environment, warnings: warnings), isNull);
        expect(warnings.single, contains('http/json'));
      }
    });

    test('a warning never holds the header value', () {
      final warnings = <String>[];
      read({
        ...aspire,
        'OTEL_EXPORTER_OTLP_PROTOCOL': 'grpc',
      }, warnings: warnings);
      expect(warnings.single, isNot(contains('dashboard-key')));
    });

    test('the default service name and the certificate directory', () {
      final config = read({
        'OTEL_EXPORTER_OTLP_ENDPOINT': 'http://localhost:4318',
        'OTEL_EXPORTER_OTLP_PROTOCOL': 'http/json',
        'SSL_CERT_DIR': '/tmp/certs',
      })!;
      expect(config.resource, {'service.name': 'atode-server'});
      expect(config.headers, isEmpty);
      expect(config.certificateDirectory, '/tmp/certs');
    });
  });

  group('GH35-AC6: spans', () {
    late List<List<Span>> exported;
    late List<String> warnings;
    late Tracer tracer;
    var clock = DateTime.utc(2026, 12, 9, 12);

    setUp(() {
      exported = [];
      warnings = [];
      clock = DateTime.utc(2026, 12, 9, 12);
      tracer = Tracer(
        (spans) async => exported.add(spans),
        warn: warnings.add,
        random: Random(1),
        now: () => clock,
      );
    });

    test('a span has ids, a name, a start, and an end', () async {
      final result = await tracer.trace('POST /link', (span) async {
        expect(currentSpan(), same(span));
        clock = clock.add(const Duration(milliseconds: 7));
        return 42;
      });
      expect(result, 42);
      expect(currentSpan(), isNull);
      await tracer.flush();
      final span = exported.single.single;
      expect(span.name, 'POST /link');
      expect(span.traceId, matches(r'^[0-9a-f]{32}$'));
      expect(span.spanId, matches(r'^[0-9a-f]{16}$'));
      expect(span.end!.difference(span.start), const Duration(milliseconds: 7));
      expect(span.failed, isFalse);
    });

    test('nameCall names the span after the endpoint and the method', () async {
      await tracer.trace('POST /link', (span) async {
        // The authentication handler does this, some calls deeper.
        await Future<void>.delayed(Duration.zero);
        currentSpan()!.nameCall('link', 'list');
      });
      await tracer.flush();
      final span = exported.single.single;
      expect(span.name, 'link.list');
      expect(span.attributes, {
        'rpc.system': 'serverpod',
        'rpc.service': 'link',
        'rpc.method': 'list',
      });
    });

    test('two requests at the same time keep their own spans', () async {
      final gate = Completer<void>();
      final first = tracer.trace('one', (span) async {
        await gate.future;
        currentSpan()!.nameCall('link', 'save');
      });
      final second = tracer.trace('two', (span) async {
        currentSpan()!.nameCall('link', 'list');
      });
      await second;
      gate.complete();
      await first;
      await tracer.flush();
      final spans = exported.single;
      expect({for (final span in spans) span.name}, {'link.save', 'link.list'});
      expect({for (final span in spans) span.traceId}, hasLength(2));
    });

    test('an error marks the span and goes on to the caller', () async {
      await expectLater(
        tracer.trace<void>('POST /link', (_) async => throw StateError('x')),
        throwsStateError,
      );
      await tracer.flush();
      expect(exported.single.single.failed, isTrue);
    });

    test('an error with a known status is not a failure', () async {
      await expectLater(
        tracer.trace<void>('POST /link', (span) async {
          span.setStatus(401);
          throw StateError('refused');
        }),
        throwsStateError,
      );
      await tracer.trace('GET /', (span) async => span.setStatus(503));
      await tracer.flush();
      expect([for (final span in exported.single) span.failed], [false, true]);
    });

    test('statusOfError gives 500 for an unknown error', () {
      expect(statusOfError(StateError('x')), 500);
      expect(statusOfError(const FormatException('x')), 500);
    });

    test('one export runs at a time, and later spans wait', () async {
      final gate = Completer<void>();
      final batches = <List<String>>[];
      final slow = Tracer((spans) async {
        batches.add([for (final span in spans) span.name]);
        if (batches.length == 1) await gate.future;
      }, interval: const Duration(milliseconds: 10));
      await slow.trace('one', (_) async {});
      final first = slow.flush();
      await slow.trace('two', (_) async {});
      await slow.flush(); // The first export still runs: this one waits.
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(batches, [
        ['one'],
      ]);
      gate.complete();
      await first;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(batches, [
        ['one'],
        ['two'],
      ]);
    });

    test('a failed export warns once and never throws', () async {
      var fail = true;
      final failing = Tracer((spans) async {
        if (fail) throw const SocketException('refused, key dashboard-key');
      }, warn: warnings.add);
      for (var i = 0; i < 3; i++) {
        await failing.trace('GET /', (_) async {});
        await failing.flush();
      }
      expect(warnings, [
        'WARNING Could not send 1 trace spans: SocketException',
      ]);
      fail = false;
      await failing.trace('GET /', (_) async {});
      await failing.flush();
      fail = true;
      await failing.trace('GET /', (_) async {});
      await failing.flush();
      expect(warnings, hasLength(2));
    });

    test('the oldest spans are dropped when the export is down', () async {
      final small = Tracer(
        (spans) async => exported.add(spans),
        maxPending: 3,
        interval: const Duration(hours: 1),
      );
      for (var i = 0; i < 5; i++) {
        await small.trace('span $i', (_) async {});
      }
      await small.flush();
      expect(
        [for (final span in exported.single) span.name],
        ['span 2', 'span 3', 'span 4'],
      );
    });

    test('finished spans are exported after the interval', () async {
      final quick = Tracer(
        (spans) async => exported.add(spans),
        interval: const Duration(milliseconds: 20),
      );
      await quick.trace('GET /', (_) async {});
      expect(exported, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(exported.single.single.name, 'GET /');
    });
  });

  group('GH35-AC6: the OTLP document', () {
    test('it has the resource, the span, and its attributes', () async {
      final exported = <List<Span>>[];
      var clock = DateTime.utc(2026, 12, 9, 12);
      final tracer = Tracer(
        (spans) async => exported.add(spans),
        random: Random(1),
        now: () => clock,
      );
      await tracer.trace('POST /link', (span) async {
        span.attributes['http.request.method'] = 'POST';
        span.setStatus(200);
        span.nameCall('link', 'list');
        clock = clock.add(const Duration(milliseconds: 5));
      });
      await tracer.flush();
      final document = otlpTraces(exported.single, {'service.name': 'server'});
      final resourceSpans = (document['resourceSpans']! as List).single as Map;
      expect(resourceSpans['resource'], {
        'attributes': [
          {
            'key': 'service.name',
            'value': {'stringValue': 'server'},
          },
        ],
      });
      final span =
          (((resourceSpans['scopeSpans'] as List).single as Map)['spans']
                      as List)
                  .single
              as Map;
      expect(span['name'], 'link.list');
      expect(span['kind'], 2);
      expect(span['startTimeUnixNano'], '1796817600000000000');
      expect(span['endTimeUnixNano'], '1796817600005000000');
      expect(span['status'], {'code': 1});
      expect(
        span['attributes'],
        contains(
          equals({
            'key': 'http.response.status_code',
            'value': {'intValue': '200'},
          }),
        ),
      );
      expect(
        span['attributes'],
        contains(
          equals({
            'key': 'rpc.method',
            'value': {'stringValue': 'list'},
          }),
        ),
      );
      // The document must be plain JSON.
      expect(jsonDecode(jsonEncode(document)), document);
    });
  });

  group('GH35-AC6: the HTTP export', () {
    test('it posts the document with the headers to /v1/traces', () async {
      final received = <(String, String?, String?, String)>[];
      final collector = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => collector.close(force: true));
      var status = HttpStatus.ok;
      collector.listen((request) async {
        received.add((
          '${request.method} ${request.uri.path}',
          request.headers.value('x-otlp-api-key'),
          request.headers.contentType?.mimeType,
          await utf8.decodeStream(request),
        ));
        request.response.statusCode = status;
        request.response.write('{}');
        await request.response.close();
      });
      final config = TraceConfig.fromEnvironment({
        ...aspire,
        'OTEL_EXPORTER_OTLP_ENDPOINT': 'http://127.0.0.1:${collector.port}/',
      }, runMode: 'development')!;
      final warnings = <String>[];
      final tracer = Tracer(otlpHttpExport(config), warn: warnings.add);
      await tracer.trace('GET /', (_) async {});
      await tracer.flush();
      expect(warnings, isEmpty);
      final (line, key, type, body) = received.single;
      expect(line, 'POST /v1/traces');
      expect(key, 'dashboard-key');
      expect(type, 'application/json');
      final spans = jsonDecode(body) as Map;
      expect(jsonEncode(spans), contains('"name":"GET /"'));
      expect(jsonEncode(spans), contains('abc123'));

      // A refusal from the collector is a warning, not an error.
      status = HttpStatus.unauthorized;
      await tracer.trace('GET /', (_) async {});
      await tracer.flush();
      expect(warnings.single, contains('HttpException'));
      expect(warnings.single, isNot(contains('dashboard-key')));
    });
  });
}
