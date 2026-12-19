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
import 'package:atode_web/src/browser_passkeys.dart';
import 'package:atode_web/src/browser_viewport.dart';
import 'package:atode_web/src/email_api.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:jaspr/client.dart';

@JS('navigator.clipboard.writeText')
external JSPromise<JSAny?> _writeText(String text);

@JS('location.origin')
external String get _origin;

@JS('location.search')
external String get _search;

@JS('location.pathname')
external String get _path;

@JS('location.hash')
external String get _hash;

@JS('history.replaceState')
external void _replaceState(JSAny? data, String unused, String url);

@JS('addEventListener')
external void _listen(String event, JSFunction listener);

@JS('document.visibilityState')
external String get _visibility;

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
  final client = Client('$_origin/');
  final query = Uri.splitQueryString(
    _search.startsWith('?') ? _search.substring(1) : _search,
  );
  final signin = query['signin'];
  final github = query['github'];
  final path = _path;
  final fragment = _hash;
  // Read the sign-in result once, then drop it from the address (#43).
  final clean = withoutSignIn(path, _search, fragment);
  if (clean != null) _replaceState(null, '', clean);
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
          forget: () => BrowserViewport().store(null),
        ),
        signin: signin,
      ),
      attachTo: '#app',
    );
    return;
  }
  final controller = AppController(
    ServerAccountApi(client),
    viewport: BrowserViewport(),
    copyText: (text) => _writeText(text).toDart,
    passkeys: passkeys,
    email: ServerEmailApi(postJson),
    // Replaces the address, so the code of an invite link is not in
    // the address bar or the history (GH53-AC11).
    go: (to) => _replaceState(null, '', to),
  );
  // The extension can change only the fragment, or save a session while
  // the page is hidden (GH-109).
  _listen(
    'hashchange',
    (() {
      controller.showAddress(_search, _hash);
    }).toJS,
  );
  _listen(
    'visibilitychange',
    (() {
      if (_visibility == 'visible') controller.sessions.refresh();
    }).toJS,
  );
  runApp(
    AppView(
      controller,
      signin: signin,
      github: github,
      path: path,
      fragment: fragment,
      // The search of a shared address (GH99-AC10). The sign-in
      // parameters are not part of a search.
      search: _search,
    ),
    attachTo: '#app',
  );
}
