/// The Atode web app, compiled with dart2js to main.dart.js (M10).
library;

import 'dart:js_interop';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/address.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/app_view.dart';
import 'package:atode_web/src/browser_passkeys.dart';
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

void main() {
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
  runApp(
    AppView(
      AppController(
        ServerAccountApi(client),
        copyText: (text) => _writeText(text).toDart,
        passkeys: ServerPasskeyApi(
          client,
          PasskeyFlow(const BrowserAuthenticator(), postJson),
        ),
        email: ServerEmailApi(postJson),
        // Replaces the address, so the code of an invite link is not in
        // the address bar or the history (GH53-AC11).
        go: (to) => _replaceState(null, '', to),
      ),
      signin: signin,
      github: github,
      path: path,
      fragment: fragment,
    ),
    attachTo: '#app',
  );
}
