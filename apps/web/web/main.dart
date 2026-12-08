/// The Atode web app, compiled with dart2js to main.dart.js (M10).
library;

import 'dart:js_interop';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/app_view.dart';
import 'package:jaspr/client.dart';

@JS('navigator.clipboard.writeText')
external JSPromise<JSAny?> _writeText(String text);

@JS('location.origin')
external String get _origin;

@JS('location.search')
external String get _search;

void main() {
  // Same origin as the page, so the browser sends the session cookie and
  // the Origin header that the account endpoint checks.
  final client = Client('$_origin/');
  final signin = Uri.splitQueryString(
    _search.startsWith('?') ? _search.substring(1) : _search,
  )['signin'];
  runApp(
    AppView(
      AppController(
        ServerAccountApi(client),
        copyText: (text) => _writeText(text).toDart,
      ),
      signin: signin,
    ),
    attachTo: '#app',
  );
}
