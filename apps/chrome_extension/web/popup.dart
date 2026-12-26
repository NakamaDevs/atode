/// The Atode popup, compiled with dart2js to popup.dart.js.
library;

import 'dart:js_interop';

import 'package:atode_chrome_extension/src/chrome_api.dart';
import 'package:atode_chrome_extension/src/chrome_popup_backend.dart';
import 'package:atode_chrome_extension/src/popup_controller.dart';
import 'package:atode_chrome_extension/src/popup_view.dart';
import 'package:atode_core/sentry_browser.dart';
import 'package:jaspr/client.dart';

// GH-36: a development build (`-DATODE_SENTRY_LOCAL=true`) reports
// uncaught errors to `sentry local` on 127.0.0.1. A release build has the
// constant false, so dart2js drops the reporter (GH36-AC7).
const _sentryLocal = bool.fromEnvironment('ATODE_SENTRY_LOCAL');
const _sentryLocalPort = int.fromEnvironment(
  'ATODE_SENTRY_LOCAL_PORT',
  defaultValue: 8969,
);

@JS('document.querySelector')
external _Element? _querySelector(String selector);

extension type _Element(JSObject _) implements JSObject {
  external void focus();
}

void main() {
  if (_sentryLocal) {
    runWithSentryLocal('atode_extension_popup', _sentryLocalPort, _start);
  } else {
    _start();
  }
}

void _start() {
  runApp(
    PopupView(
      PopupController(ChromePopupBackend()),
      identity: chromeIdentity(),
      onFocus: (action) => _querySelector('[data-action="$action"]')?.focus(),
    ),
    attachTo: '#app',
  );
}
