/// Sentry envelopes for `sentry local`, the local error view (GH-36).
///
/// Development builds post one envelope for each uncaught error to the
/// `sentry local` receiver on this machine. This library writes those
/// envelopes. It has no Sentry SDK and no network code, so every part (the
/// server, the web app, the extension) uses it with its own transport.
///
/// An envelope holds one event with one exception: the type, the message,
/// and the stack frames. It holds no request, header, cookie, or user. The
/// writer removes Atode tokens, bearer values, cookies, and URL queries from
/// every string it writes (GH36-AC8).
///
/// `atode_core.dart` does not export this library. Import it only from
/// development code.
library;

import 'dart:convert';
import 'dart:math';

/// The default port of `sentry local`.
const sentryLocalDefaultPort = 8969;

/// The longest message an event keeps.
const maxMessageLength = 2000;

const _loopbackHosts = {'127.0.0.1', 'localhost', '::1'};

/// The envelope route of the `sentry local` receiver on [port].
Uri sentryLocalReceiver({int port = sentryLocalDefaultPort}) {
  if (port < 1 || port > 65535) {
    throw ArgumentError.value(port, 'port', 'must be from 1 to 65535');
  }
  return Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: port,
    path: '/api/0/envelope/',
  );
}

/// Whether [uri] is a receiver on this machine: plain `http` to a loopback
/// host. Error data must not leave the machine (GH36-AC9).
bool isLoopbackReceiver(Uri uri) =>
    uri.isScheme('http') && _loopbackHosts.contains(uri.host.toLowerCase());

/// Writes the envelope of one uncaught [error] with its [stackTrace].
///
/// [platform] is `dart` for the server and `javascript` for compiled
/// browser code. [logger] names the part, such as `atode_server`. [tags]
/// are short context values, such as the endpoint name. [type] replaces
/// the Dart type name, for a JavaScript error. [now] and
/// [eventId] are for tests.
String errorEnvelope({
  required Object error,
  required StackTrace? stackTrace,
  required String platform,
  required String logger,
  required int port,
  Map<String, String> tags = const {},
  String? type,
  DateTime? now,
  String? eventId,
}) {
  final id = eventId ?? _newEventId();
  final time = (now ?? DateTime.now()).toUtc().toIso8601String();
  final frames = stackTrace == null
      ? const <Map<String, Object>>[]
      : parseFrames('$stackTrace');
  final exception = <String, Object>{
    'type': _cut(scrub(type ?? _typeName(error)), 200),
    'value': _cut(scrub('$error')),
    if (frames.isNotEmpty) 'stacktrace': {'frames': frames},
  };
  final event = jsonEncode({
    'event_id': id,
    'timestamp': time,
    'platform': platform,
    'level': 'error',
    'logger': logger,
    if (tags.isNotEmpty)
      'tags': {
        for (final MapEntry(:key, :value) in tags.entries) key: scrub(value),
      },
    'exception': {
      'values': [exception],
    },
  });
  final header = jsonEncode({
    'event_id': id,
    'sent_at': time,
    'dsn': 'http://atode@127.0.0.1:$port/0',
  });
  final itemHeader = jsonEncode({
    'type': 'event',
    'length': utf8.encode(event).length,
  });
  return '$header\n$itemHeader\n$event\n';
}

/// Removes secrets from [text] (GH36-AC8): Atode tokens, legacy
/// 64-character hex tokens, recovery codes, authorization and cookie
/// values (also quoted, as in a map or JSON), URL credentials, URL queries,
/// and URL fragments, which hold invite codes.
String scrub(String text) => text
    .replaceAllMapped(_userInfo, (m) => '${m[1]}[redacted]@')
    .replaceAllMapped(_quotedSecret, (m) => '${m[1]}${m[2]}[redacted]${m[2]}')
    .replaceAll(_cookie, r'Cookie: [redacted]')
    .replaceAll(_sessionCookie, 'atode_session=[redacted]')
    .replaceAllMapped(_authorization, (m) => '${m[1]}${m[2]} [redacted]')
    .replaceAllMapped(_bearer, (m) => '${m[1]} [redacted]')
    .replaceAll(_atodeToken, '[token]')
    .replaceAll(_hexToken, '[token]')
    .replaceAll(_recoveryCode, '[code]')
    .replaceAllMapped(_query, (m) => '${m[1]}?[query]')
    .replaceAllMapped(_pathQuery, (m) => '${m[1]}?[query]')
    .replaceAllMapped(_fragment, (m) => '${m[1]}#[fragment]');

final _userInfo = RegExp(r'''([a-z][a-z0-9+.-]*://)[^\s/@"'<>()]+@''');
// `'cookie': '...'`, `"authorization": "..."`, and the like.
final _quotedSecret = RegExp(
  r'''((?:(?:set-)?cookie|authorization)["']?\s*[:=]\s*)(["'])[^"']*\2''',
  caseSensitive: false,
);
final _cookie = RegExp(
  r'(?:set-)?cookie:\s*(?:[^=\s;]+=[^;\s]*;?\s?)+',
  caseSensitive: false,
);
final _sessionCookie = RegExp(r'atode_session=[^;\s]*');
// Any scheme, such as `Authorization: Token x` or `Digest x`.
final _authorization = RegExp(
  r'(authorization\s*:\s*)([A-Za-z-]+)\s+[^\s,;]+',
  caseSensitive: false,
);
final _bearer = RegExp(r'\b(bearer|basic)\s+[^\s,;]+', caseSensitive: false);
final _atodeToken = RegExp(r'atode_(?:at_|rt_)?[A-Za-z0-9_-]{20,}');
final _hexToken = RegExp(r'\b[0-9a-fA-F]{64}\b');
// 20 characters of the recovery alphabet, with or without dashes.
final _recoveryCode = RegExp(r'\b(?:[A-HJ-NP-Z2-9]-?){19}[A-HJ-NP-Z2-9]\b');
// A URL up to its query. The query ends at a space, a quote, a bracket, a
// fragment, or a `:line:column` suffix of a stack frame.
final _query = RegExp(
  r'''([a-z][a-z0-9+.-]*://[^\s?#"'<>()]+)\?[^\s#"'<>()]*?(?=:\d+(?::\d+)?\)?(?:\s|$)|[\s#"'<>()]|$)''',
);
// A path with no scheme and a `key=value` query, as in a request line.
final _pathQuery = RegExp(
  r'''((?:^|[\s"'(])/[^\s?#"'<>()]*)\?[^\s=#"'<>()]+=[^\s#"'<>()]*''',
);
final _fragment = RegExp(
  r'''([a-z][a-z0-9+.-]*://[^\s#"'<>()]*)#[^\s"'<>()]+''',
);

/// Parses the frames of a Dart VM or V8 stack trace, oldest first, as
/// Sentry expects. Lines in other forms are skipped.
List<Map<String, Object>> parseFrames(String trace) {
  final frames = <Map<String, Object>>[];
  for (final line in const LineSplitter().convert(trace)) {
    final frame = _vmFrame(line.trim()) ?? _v8Frame(line.trim());
    if (frame != null) frames.add(frame);
  }
  return frames.reversed.toList();
}

// `#0      LinkEndpoint.save (package:x/y.dart:42:7)`
final _vmLine = RegExp(r'^#\d+\s+(.+?)\s+\((.+?)(?::(\d+))?(?::(\d+))?\)$');
// `at Name (url:line:col)` or `at url:line:col`
final _v8Named = RegExp(r'^at\s+(.+?)\s+\((.+?):(\d+):(\d+)\)$');
final _v8Bare = RegExp(r'^at\s+(.+?):(\d+):(\d+)$');

Map<String, Object>? _vmFrame(String line) {
  final m = _vmLine.firstMatch(line);
  if (m == null) return null;
  return _frame(m[1]!, m[2]!, m[3], m[4]);
}

Map<String, Object>? _v8Frame(String line) {
  final named = _v8Named.firstMatch(line);
  if (named != null) return _frame(named[1]!, named[2]!, named[3], named[4]);
  final bare = _v8Bare.firstMatch(line);
  if (bare != null) return _frame('?', bare[1]!, bare[2], bare[3]);
  return null;
}

Map<String, Object> _frame(
  String function,
  String file,
  String? line,
  String? column,
) {
  final filename = scrub(file);
  return {
    'function': function,
    'filename': filename,
    if (line != null) 'lineno': int.parse(line),
    if (column != null) 'colno': int.parse(column),
    'in_app':
        !filename.startsWith('dart:') &&
        !filename.startsWith('package:serverpod'),
  };
}

String _typeName(Object error) {
  var name = '${error.runtimeType}';
  // Serverpod's generated exceptions are private `_<Name>Impl` classes.
  final generated = RegExp(r'^_(\w+)Impl$').firstMatch(name);
  if (generated != null) name = generated[1]!;
  // dart2js can minify type names. Keep the minified name; it is still
  // useful next to the message.
  return name.isEmpty ? 'Error' : name;
}

String _cut(String text, [int max = maxMessageLength]) =>
    text.length <= max ? text : text.substring(0, max);

final _random = Random();

String _newEventId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// Sends one envelope [body] to [receiver].
typedef EnvelopeSend = void Function(Uri receiver, String body);

/// Reports errors of a browser part (the web app, the extension) to
/// `sentry local` (GH36-AC5, AC6). It never throws, and it sends at most
/// [maxReports] envelopes, so an error loop cannot flood the receiver.
final class ErrorReporter {
  ErrorReporter({
    required this.logger,
    required this.platform,
    required this._send,
    this.port = sentryLocalDefaultPort,
    this.maxReports = 100,
  }) : receiver = sentryLocalReceiver(port: port);

  /// The part that reports, such as `atode_web`.
  final String logger;

  /// `javascript` for compiled browser code.
  final String platform;

  /// The receiver's port.
  final int port;

  /// The most envelopes this reporter sends.
  final int maxReports;

  /// The receiver's envelope URL.
  final Uri receiver;

  final EnvelopeSend _send;
  var _count = 0;

  /// Reports a Dart [error] with its [stackTrace].
  void report(Object error, StackTrace? stackTrace) => _post(
    () => errorEnvelope(
      error: error,
      stackTrace: stackTrace,
      platform: platform,
      logger: logger,
      port: port,
    ),
  );

  /// Reports a JavaScript error with its [name], [message], and [stack].
  void reportJs(String name, String message, String? stack) => _post(
    () => errorEnvelope(
      error: message,
      stackTrace: stack == null ? null : StackTrace.fromString(stack),
      platform: platform,
      logger: logger,
      port: port,
      type: name.isEmpty ? 'Error' : name,
    ),
  );

  void _post(String Function() envelope) {
    if (_count >= maxReports) return;
    _count++;
    try {
      _send(receiver, envelope());
    } on Object {
      // The developer may not run sentry local. Drop the report.
    }
  }
}
