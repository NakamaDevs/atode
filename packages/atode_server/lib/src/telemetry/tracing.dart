import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:serverpod/serverpod.dart';

/// Development traces for the Aspire dashboard (GH35-AC6, GH35-AC10).
///
/// The server sends one span for each request as OTLP over HTTP with JSON.
/// It needs no OpenTelemetry package. It is on only in the development run
/// mode, with an OTLP endpoint on this machine in the environment:
/// `mise run dev` sets that. Production and the tests never trace.
///
/// A span holds the HTTP method, the path, the status, and the endpoint and
/// method names of an authenticated call. It never holds a header, a
/// cookie, a query, or a body.

/// The settings of the trace export, read from the OpenTelemetry variables.
final class TraceConfig {
  const TraceConfig({
    required this.endpoint,
    required this.headers,
    required this.resource,
    this.certificateDirectory,
  });

  /// The OTLP base URL. Spans go to `<endpoint>/v1/traces`.
  final Uri endpoint;

  /// Request headers of the export, such as the dashboard's API key.
  final Map<String, String> headers;

  /// The resource attributes. `service.name` is always there.
  final Map<String, String> resource;

  /// A directory of extra trusted certificates (`*.pem`), or null. Aspire
  /// puts its development certificate there.
  final String? certificateDirectory;

  /// Reads the settings from [environment].
  ///
  /// Returns null, so the server does not trace, unless [runMode] is
  /// `development` and `OTEL_EXPORTER_OTLP_ENDPOINT` is set (GH35-AC10).
  /// It also returns null, and gives [warn] the reason, when the endpoint
  /// is not on this machine or the protocol is not `http/json`: trace data
  /// must not leave the machine, and the server speaks no other protocol.
  static TraceConfig? fromEnvironment(
    Map<String, String> environment, {
    required String runMode,
    void Function(String message)? warn,
  }) {
    final raw = environment['OTEL_EXPORTER_OTLP_ENDPOINT'] ?? '';
    if (runMode != 'development' || raw.isEmpty) return null;
    final endpoint = Uri.tryParse(raw);
    if (endpoint == null ||
        !(endpoint.isScheme('http') || endpoint.isScheme('https')) ||
        !_loopbackHosts.contains(endpoint.host.toLowerCase())) {
      warn?.call(
        'WARNING Traces are off: OTEL_EXPORTER_OTLP_ENDPOINT must be an '
        'http or https URL on localhost.',
      );
      return null;
    }
    final protocol = environment['OTEL_EXPORTER_OTLP_PROTOCOL'] ?? '';
    if (protocol != 'http/json') {
      warn?.call(
        'WARNING Traces are off: OTEL_EXPORTER_OTLP_PROTOCOL must be '
        'http/json, not "$protocol".',
      );
      return null;
    }
    final certificates = environment['SSL_CERT_DIR'] ?? '';
    return TraceConfig(
      endpoint: endpoint,
      headers: _pairs(environment['OTEL_EXPORTER_OTLP_HEADERS']),
      resource: {
        ..._pairs(environment['OTEL_RESOURCE_ATTRIBUTES']),
        'service.name': switch (environment['OTEL_SERVICE_NAME']) {
          final name? when name.isNotEmpty => name,
          _ => 'atode-server',
        },
      },
      certificateDirectory: certificates.isEmpty ? null : certificates,
    );
  }
}

const _loopbackHosts = {'localhost', '127.0.0.1', '::1', '[::1]'};

/// Parses `key=value,key=value`, the form of the OpenTelemetry variables.
Map<String, String> _pairs(String? text) => {
  for (final part in (text ?? '').split(','))
    if (part.indexOf('=') case final at when at > 0)
      Uri.decodeComponent(part.substring(0, at).trim()): Uri.decodeComponent(
        part.substring(at + 1).trim(),
      ),
};

/// One finished or running unit of work.
final class Span {
  Span._(this.name, this.start, Random random)
    : traceId = _hex(random, 16),
      spanId = _hex(random, 8);

  final String traceId;
  final String spanId;
  final DateTime start;
  final Map<String, Object> attributes = {};

  /// A short name with no user data, such as `link.list` or `POST /link`.
  String name;
  DateTime? end;
  bool failed = false;
  bool _hasStatus = false;

  /// Records the HTTP status of the answer. A 5xx status is a failure.
  void setStatus(int status) {
    attributes['http.response.status_code'] = status;
    failed = status >= 500;
    _hasStatus = true;
  }

  /// Names the span after the endpoint call that the request makes.
  void nameCall(String endpoint, String method) {
    name = '$endpoint.$method';
    attributes['rpc.system'] = 'serverpod';
    attributes['rpc.service'] = endpoint;
    attributes['rpc.method'] = method;
  }

  static String _hex(Random random, int bytes) => [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Sends [spans] somewhere. It may throw: [Tracer] reports the failure.
typedef SpanExport = Future<void> Function(List<Span> spans);

const _zoneKey = #atodeTraceSpan;

/// The span of the request that the server is answering now, or null.
Span? currentSpan() => Zone.current[_zoneKey] as Span?;

/// Collects finished spans and gives them to [export] once each [interval].
final class Tracer {
  Tracer(
    this.export, {
    this.interval = const Duration(seconds: 1),
    this.maxPending = 2048,
    void Function(String message)? warn,
    Random? random,
    DateTime Function()? now,
  }) : _warn = warn ?? stderr.writeln,
       _random = random ?? Random.secure(),
       _now = now ?? DateTime.now;

  final SpanExport export;
  final Duration interval;

  /// The most finished spans that wait for an export. With more, the
  /// oldest ones are dropped, so a dashboard that is down costs no memory.
  final int maxPending;

  final void Function(String message) _warn;
  final Random _random;
  final DateTime Function() _now;
  final _pending = <Span>[];
  Timer? _timer;
  bool _warned = false;
  bool _exporting = false;

  /// The longest that one export may take.
  static const exportTimeout = Duration(seconds: 10);

  /// Runs [body] inside a new span named [name], and ends the span when
  /// [body] ends. An error marks the span as failed and goes on to the
  /// caller.
  Future<T> trace<T>(String name, Future<T> Function(Span span) body) async {
    final span = Span._(name, _now().toUtc(), _random);
    try {
      return await runZoned(() => body(span), zoneValues: {_zoneKey: span});
    } catch (_) {
      // An error with a known status, such as a 401, is not a failure.
      if (!span._hasStatus) span.failed = true;
      rethrow;
    } finally {
      span.end = _now().toUtc();
      _pending.add(span);
      if (_pending.length > maxPending) {
        _pending.removeRange(0, _pending.length - maxPending);
      }
      if (!_exporting) _timer ??= Timer(interval, flush);
    }
  }

  /// Exports the finished spans now. A failure writes one warning, and no
  /// more until an export works again. It never throws.
  ///
  /// One export runs at a time. Spans that end during an export wait for
  /// the next one, inside [maxPending], so a slow dashboard costs no memory.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_pending.isEmpty || _exporting) return;
    final batch = List.of(_pending);
    _pending.clear();
    _exporting = true;
    try {
      await export(batch).timeout(exportTimeout);
      _warned = false;
    } on Object catch (error) {
      if (!_warned) {
        _warned = true;
        _warn(
          'WARNING Could not send ${batch.length} trace spans: '
          '${error.runtimeType}',
        );
      }
    } finally {
      _exporting = false;
      if (_pending.isNotEmpty) _timer ??= Timer(interval, flush);
    }
  }
}

/// The middleware that makes one span for each request (GH35-AC6).
///
/// The span starts as `<METHOD> <path>`. The authentication handler calls
/// [Span.nameCall], so an authenticated endpoint call becomes, for example,
/// `link.list`. The path has no query. No header, cookie, or body is read.
Middleware traceRequests(Tracer tracer) =>
    (next) => (request) {
      final method = request.method.value.toUpperCase();
      final path = request.url.path;
      return tracer.trace('$method $path', (span) async {
        span.attributes['http.request.method'] = method;
        span.attributes['url.path'] = path;
        try {
          final result = await next(request);
          if (result is Response) span.setStatus(result.statusCode);
          return result;
        } on Object catch (error) {
          // Serverpod's own middleware sits outside this one and turns an
          // exception into an answer. The span records the status of it.
          span.setStatus(statusOfError(error));
          rethrow;
        }
      });
    };

/// The HTTP status that Serverpod answers when a request ends with [error].
int statusOfError(Object error) => switch (error) {
  EndpointNotFoundException() => HttpStatus.notFound,
  NotAuthorizedException(:final reason) => switch (reason) {
    AuthenticationFailureReason.unauthenticated => HttpStatus.unauthorized,
    AuthenticationFailureReason.insufficientAccess => HttpStatus.forbidden,
  },
  MaxBodySizeExceeded() => HttpStatus.requestEntityTooLarge,
  EndpointDispatchException() ||
  SerializableException() ||
  HeaderException() ||
  AuthHeaderEncodingException() => HttpStatus.badRequest,
  _ => HttpStatus.internalServerError,
};

/// The OTLP JSON document for [spans] (`ExportTraceServiceRequest`).
Map<String, Object> otlpTraces(List<Span> spans, Map<String, String> resource) {
  Map<String, Object> attribute(String key, Object value) => {
    'key': key,
    'value': value is int ? {'intValue': '$value'} : {'stringValue': '$value'},
  };
  String nanos(DateTime time) => '${time.microsecondsSinceEpoch}000';
  return {
    'resourceSpans': [
      {
        'resource': {
          'attributes': [
            for (final entry in resource.entries)
              attribute(entry.key, entry.value),
          ],
        },
        'scopeSpans': [
          {
            'scope': {'name': 'atode.server'},
            'spans': [
              for (final span in spans)
                {
                  'traceId': span.traceId,
                  'spanId': span.spanId,
                  'name': span.name,
                  'kind': 2, // SPAN_KIND_SERVER
                  'startTimeUnixNano': nanos(span.start),
                  'endTimeUnixNano': nanos(span.end ?? span.start),
                  'attributes': [
                    for (final entry in span.attributes.entries)
                      attribute(entry.key, entry.value),
                  ],
                  // STATUS_CODE_ERROR or STATUS_CODE_OK
                  'status': {'code': span.failed ? 2 : 1},
                },
            ],
          },
        ],
      },
    ],
  };
}

/// An export that POSTs OTLP JSON to the endpoint of [config].
SpanExport otlpHttpExport(TraceConfig config) {
  final context = SecurityContext(withTrustedRoots: true);
  final directory = config.certificateDirectory;
  if (directory != null && Directory(directory).existsSync()) {
    // A file that is not a certificate must not stop the server. The
    // export then fails with a warning, as with any untrusted endpoint.
    try {
      for (final file in Directory(directory).listSync().whereType<File>()) {
        if (file.path.endsWith('.pem')) {
          context.setTrustedCertificates(file.path);
        }
      }
    } on Exception {
      // Keep the certificates that loaded.
    }
  }
  // No proxy: `http_proxy` in the environment must not send the spans and
  // the API key of the dashboard to another host.
  final client = HttpClient(context: context)
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 5);
  final base = config.endpoint.toString().replaceAll(RegExp(r'/+$'), '');
  final url = Uri.parse('$base/v1/traces');
  return (spans) async {
    final request = await client.postUrl(url);
    request.headers.contentType = ContentType.json;
    config.headers.forEach(request.headers.set);
    request.write(jsonEncode(otlpTraces(spans, config.resource)));
    final response = await request.close().timeout(const Duration(seconds: 5));
    await response.drain<void>();
    if (response.statusCode >= 300) {
      throw HttpException('OTLP export answered ${response.statusCode}');
    }
  };
}
