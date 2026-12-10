/// The Atode admin app, compiled with dart2js to main.dart.js (#13).
library;

import 'dart:js_interop';

import 'package:atode_admin/src/address.dart';
import 'package:atode_admin/src/admin_api.dart';
import 'package:atode_admin/src/admin_controller.dart';
import 'package:atode_admin/src/admin_view.dart';
import 'package:jaspr/client.dart';

extension type _Response._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

@JS('fetch')
external JSPromise<_Response> _fetch(String url, JSObject init);

@JS('location.search')
external String get _search;

@JS('location.pathname')
external String get _path;

@JS('location.hash')
external String get _hash;

@JS('history.replaceState')
external void _replaceState(JSAny? data, String unused, String url);

/// One same-origin request. The browser sends the admin session cookie, and
/// the `Origin` header on a POST, which the revoke route checks (GH13-AC8).
Future<({int status, String body})> _send(String method, String path) async {
  final init = {'method': method, 'credentials': 'same-origin'}.jsify();
  final response = await _fetch(path, init! as JSObject).toDart;
  final body = (await response.text().toDart).toDart;
  return (status: response.status, body: body);
}

void main() {
  final signin = Uri.splitQueryString(
    _search.startsWith('?') ? _search.substring(1) : _search,
  )['signin'];
  // Read the sign-in result once, then drop it from the address (GH13-AC15).
  final clean = withoutSignIn(_path, _search, _hash);
  if (clean != null) _replaceState(null, '', clean);
  runApp(
    AdminView(AdminController(HttpAdminApi(_send)), signin: signin),
    attachTo: '#app',
  );
}
