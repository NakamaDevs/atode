/// The browser side of `sentry local` (GH36-AC5, AC6).
///
/// Development builds of the web app and the extension call
/// [installSentryLocal] behind the compile-time flag
/// `ATODE_SENTRY_LOCAL`. It reports uncaught `error` and
/// `unhandledrejection` events, and returns an [ErrorReporter] for Dart
/// errors of a guarded zone.
///
/// The post is a `fetch` with `mode: 'no-cors'` and `text/plain`, a simple
/// request with no CORS preflight. `sentry local` 4.0.0 accepts
/// `text/plain`. A failed post is dropped.
///
/// `atode_core.dart` does not export this library. Import it only from
/// development code.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'sentry_envelope.dart';

export 'sentry_envelope.dart' show ErrorReporter, EnvelopeSend;

@JS('fetch')
external JSPromise<JSAny?> _fetch(String url, JSObject init);

@JS('addEventListener')
external void _addEventListener(String type, JSFunction listener);

@JS('removeEventListener')
external void _removeEventListener(String type, JSFunction listener);

/// Posts [body] to [receiver] with `fetch`. Only loopback receivers.
void fetchSend(Uri receiver, String body) {
  if (!isLoopbackReceiver(receiver)) return;
  final init =
      {
            'method': 'POST',
            'mode': 'no-cors',
            'keepalive': true,
            'credentials': 'omit',
            'headers': {'content-type': 'text/plain'},
            'body': body,
          }.jsify()!
          as JSObject;
  unawaited(
    _fetch('$receiver', init).toDart.then<void>((_) {}, onError: (_) {}),
  );
}

/// Listens for uncaught errors and reports them as [logger]. Returns a
/// function that removes the listeners. [reporter] receives the
/// [ErrorReporter], for Dart errors of a guarded zone.
void Function() installSentryLocal({
  required String logger,
  int port = sentryLocalDefaultPort,
  EnvelopeSend send = fetchSend,
  void Function(ErrorReporter reporter)? reporter,
}) {
  final errors = ErrorReporter(
    logger: logger,
    platform: 'javascript',
    port: port,
    send: send,
  );
  reporter?.call(errors);
  // Reading an error can run page code, such as a getter that throws. A
  // throw here would come back as a new error event, so it is caught and
  // reported as one fixed message.
  void guarded(void Function() read) {
    try {
      read();
    } on Object {
      errors.reportJs('Error', 'The error could not be read.', null);
    }
  }

  void onError(JSObject event) => guarded(() {
    final error = event['error'];
    final message = event['message'];
    if (error.isA<JSObject>()) {
      _reportJs(errors, error! as JSObject, fallback: _text(message));
    } else {
      errors.reportJs('Error', _text(message), null);
    }
  });

  void onRejection(JSObject event) => guarded(() {
    final reason = event['reason'];
    if (reason.isA<JSObject>()) {
      _reportJs(errors, reason! as JSObject, fallback: 'Unhandled rejection');
    } else {
      errors.reportJs('UnhandledRejection', _text(reason), null);
    }
  });

  final errorListener = onError.toJS;
  final rejectionListener = onRejection.toJS;
  _addEventListener('error', errorListener);
  _addEventListener('unhandledrejection', rejectionListener);
  return () {
    _removeEventListener('error', errorListener);
    _removeEventListener('unhandledrejection', rejectionListener);
  };
}

void _reportJs(
  ErrorReporter errors,
  JSObject error, {
  required String fallback,
}) {
  final name = _text(error['name']);
  final message = _text(error['message']);
  final stack = error['stack'];
  errors.reportJs(
    name.isEmpty ? 'Error' : name,
    message.isEmpty ? fallback : message,
    stack.isA<JSString>() ? (stack! as JSString).toDart : null,
  );
}

String _text(JSAny? value) => switch (value) {
  null => '',
  final JSString text when text.isA<JSString>() => text.toDart,
  final other => other.dartify()?.toString() ?? '',
};

/// Runs [body] in a zone that reports each uncaught Dart error as [logger]
/// on [port], and listens for uncaught JavaScript errors too. Each Dart
/// error is still printed to the console.
void runWithSentryLocal(String logger, int port, void Function() body) {
  late final ErrorReporter errors;
  installSentryLocal(
    logger: logger,
    port: port,
    reporter: (reporter) => errors = reporter,
  );
  runZonedGuarded(body, (error, stackTrace) {
    errors.report(error, stackTrace);
    // ignore: avoid_print
    print('Uncaught error: $error\n$stackTrace');
  });
}
