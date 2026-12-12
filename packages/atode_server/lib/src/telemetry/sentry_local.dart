import 'dart:async';
import 'dart:io';

import 'package:atode_core/sentry_envelope.dart';
import 'package:serverpod/serverpod.dart';

import '../web/web_files.dart';

/// Development errors for `sentry local` (GH-36).
///
/// In the development run mode, with `ATODE_SENTRY_LOCAL=1`, the server
/// posts one Sentry envelope for each exception that Serverpod reports to
/// the `sentry local` receiver on this machine. `mise run sentry-local`
/// starts that receiver. The server sends exceptions only: traces go to
/// Aspire (#35).
///
/// An envelope holds the exception type, its scrubbed message, the stack
/// frames, and the endpoint, method, and path of the call. It never holds
/// a header, a cookie, a query, or a body (GH36-AC8).

/// The settings of the error reports.
final class SentryLocalConfig {
  const SentryLocalConfig({this.port = sentryLocalDefaultPort});

  /// The port of the `sentry local` receiver on 127.0.0.1.
  final int port;

  /// The receiver's envelope URL.
  Uri get receiver => sentryLocalReceiver(port: port);

  /// The origin that the web app may connect to (GH36-AC10).
  String get origin => 'http://127.0.0.1:$port';

  /// Reads the settings from [environment].
  ///
  /// Returns null, so the server reports nothing, unless [runMode] is
  /// `development` and `ATODE_SENTRY_LOCAL` is `1`. A bad
  /// `ATODE_SENTRY_LOCAL_PORT` also returns null, and gives [warn] the
  /// reason.
  static SentryLocalConfig? fromEnvironment(
    Map<String, String> environment, {
    required String runMode,
    void Function(String message)? warn,
  }) {
    if (runMode != 'development' || environment['ATODE_SENTRY_LOCAL'] != '1') {
      return null;
    }
    final raw = environment['ATODE_SENTRY_LOCAL_PORT'];
    if (raw == null) return const SentryLocalConfig();
    final port = int.tryParse(raw);
    if (port == null || port < 1 || port > 65535) {
      warn?.call(
        'WARNING Error reports are off: ATODE_SENTRY_LOCAL_PORT must be a '
        'port from 1 to 65535, not "$raw".',
      );
      return null;
    }
    return SentryLocalConfig(port: port);
  }
}

/// The CSP of the web app's files: the M10-AC4 policy, and in development
/// with [sentryLocal] also the receiver's origin in `connect-src`
/// (GH36-AC10).
String webAppPolicy(SentryLocalConfig? sentryLocal) => sentryLocal == null
    ? webContentSecurityPolicy
    : webContentSecurityPolicy.replaceFirst(
        "connect-src 'self';",
        "connect-src 'self' ${sentryLocal.origin};",
      );

/// Posts [body] to [uri].
typedef EnvelopePost = Future<void> Function(Uri uri, String body);

/// The Serverpod diagnostic handler that turns each [ExceptionEvent] into
/// one envelope (GH36-AC4).
final class SentryLocalReporter implements DiagnosticEventHandler {
  SentryLocalReporter(
    this.config, {
    EnvelopePost? post,
    void Function(String message)? warn,
  }) : _post = post ?? postEnvelope,
       _warn = warn ?? stderr.writeln;

  final SentryLocalConfig config;
  final EnvelopePost _post;
  final void Function(String message) _warn;
  final _pending = <Future<void>>{};
  var _warned = false;

  @override
  void handleEvent(
    DiagnosticEvent event, {
    required OriginSpace space,
    required DiagnosticEventContext context,
  }) {
    if (event is! ExceptionEvent) return;
    // A refused token or session is normal (401 or 403), not an error. The
    // M9 guard already logs failed authentication.
    if (event.exception is NotAuthorizedException) return;
    final tags = <String, String>{
      if (context is MethodCallOpContext) ...{
        'endpoint': context.endpoint,
        'method': context.methodName,
      },
      if (context is ClientCallOpContext) 'path': context.uri.path,
      'space': space.name,
    };
    final envelope = errorEnvelope(
      error: event.exception,
      stackTrace: event.stackTrace,
      platform: 'dart',
      logger: 'atode_server',
      tags: tags,
      port: config.port,
    );
    late final Future<void> sent;
    sent = _send(envelope).whenComplete(() => _pending.remove(sent));
    _pending.add(sent);
  }

  Future<void> _send(String envelope) async {
    try {
      await _post(config.receiver, envelope);
    } on Object catch (error) {
      if (_warned) return;
      _warned = true;
      _warn(
        'WARNING Could not send an error to sentry local at '
        '${config.origin} (${error.runtimeType}). Start it with '
        '`mise run sentry-local`. Later failures are not reported.',
      );
    }
  }

  /// Waits for the posts in flight. For tests and shutdown.
  Future<void> flush() => Future.wait(_pending.toList());
}

/// Posts an envelope with `dart:io`, with a 2-second limit. Refuses a
/// receiver that is not on this machine (GH36-AC9).
Future<void> postEnvelope(Uri uri, String body) async {
  if (!isLoopbackReceiver(uri)) {
    throw ArgumentError.value(uri, 'uri', 'is not a loopback receiver');
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2)
    ..findProxy = (_) => 'DIRECT';
  try {
    final request = await client.postUrl(uri);
    request.headers.contentType = ContentType(
      'application',
      'x-sentry-envelope',
    );
    request.write(body);
    final response = await request.close().timeout(const Duration(seconds: 2));
    await response.drain<void>();
    if (response.statusCode >= 300) {
      throw HttpException('sentry local answered ${response.statusCode}');
    }
  } finally {
    client.close(force: true);
  }
}
