/// The Atode web app, compiled with dart2js to main.dart.js (M10).
library;

import 'dart:js_interop';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/sentry_browser.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/account_data_api.dart';
import 'package:atode_web/src/account_data_controller.dart';
import 'package:atode_web/src/account_data_view.dart';
import 'package:atode_web/src/address.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/app_view.dart';
import 'package:atode_web/src/browser_navigation.dart';
import 'package:atode_web/src/browser_passkeys.dart';
import 'package:atode_web/src/browser_viewport.dart';
import 'package:atode_web/src/email_api.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:jaspr/client.dart';
import 'package:web/web.dart' as web;

@JS('navigator.clipboard.writeText')
external JSPromise<JSAny?> _writeText(String text);

// GH-36: a development build (`-DATODE_SENTRY_LOCAL=true`) reports
// uncaught errors to `sentry local` on 127.0.0.1. A release build has the
// constant false, so dart2js drops the reporter (GH36-AC7).
const _sentryLocal = bool.fromEnvironment('ATODE_SENTRY_LOCAL');
const _sentryLocalPort = int.fromEnvironment(
  'ATODE_SENTRY_LOCAL_PORT',
  defaultValue: 8969,
);

void main() {
  if (_sentryLocal) {
    runWithSentryLocal('atode_web', _sentryLocalPort, _start);
  } else {
    _start();
  }
}

void _start() {
  // Same origin as the page, so the browser sends the session cookie and
  // the Origin header that the account endpoint checks.
  final location = web.window.location;
  final client = Client('${location.origin}/');
  final query = web.URLSearchParams(location.search.toJS);
  final signin = query.get('signin');
  final github = query.get('github');
  final path = location.pathname;
  final fragment = location.hash;
  // Read the sign-in result once, then drop it from the address (#43).
  final clean = withoutSignIn(path, location.search, fragment);
  if (clean != null) web.window.history.replaceState(null, '', clean);
  final passkeys = ServerPasskeyApi(
    client,
    PasskeyFlow(const BrowserAuthenticator(), postJson),
  );
  if (path == deleteAccountPath) {
    runApp(
      AccountDataView(
        AccountDataController(
          ServerAccountDataApi(client),
          passkeys,
          forget: BrowserNavigation.clearPrivateState,
        ),
        signin: signin,
      ),
      attachTo: '#app',
    );
    return;
  }
  final navigation = BrowserNavigation();
  final controller = AppController(
    ServerAccountApi(client),
    viewport: BrowserViewport(),
    copyText: (text) => _writeText(text).toDart,
    passkeys: passkeys,
    email: ServerEmailApi(postJson),
    go: navigation.replace,
    push: navigation.push,
    returnSearch: navigation.returnSearch,
  );
  navigation.listen(controller);
  runApp(
    AppView(
      controller,
      navigation,
      signin: signin,
      github: github,
      path: path,
      fragment: fragment,
      // The search of a shared address (GH99-AC10). The sign-in
      // parameters are not part of a search.
      search: location.search,
    ),
    attachTo: '#app',
  );
}
