/// The passkey prompt and the JSON POST of a real browser (GH-53). Only
/// web/main.dart imports this file: it needs `dart:js_interop`.
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'passkey_api.dart';

@JS('navigator.credentials')
external _Credentials? get _credentials;

@JS('PublicKeyCredential')
external JSAny? get _publicKeyCredential;

@JS('fetch')
external JSPromise<_Response> _fetch(String url, JSObject init);

extension type _Credentials(JSObject _) implements JSObject {
  external JSPromise<JSObject?> create(JSObject options);
  external JSPromise<JSObject?> get(JSObject options);
}

extension type _Response(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

String _encode(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

JSUint8Array _decode(String text) =>
    base64Url.decode(base64Url.normalize(text)).toJS;

String _bytesOf(JSObject response, String name) {
  final value = response.getProperty<JSArrayBuffer?>(name.toJS);
  return value == null ? '' : _encode(value.toDart.asUint8List());
}

/// The server sends bytes as base64url text. The browser needs buffers.
JSObject _publicKey(Map<String, Object?> options) {
  final publicKey = options.jsify()! as JSObject;
  publicKey['challenge'] = _decode(options['challenge']! as String);
  final user = options['user'];
  if (user is Map<String, Object?>) {
    (publicKey['user']! as JSObject)['id'] = _decode(user['id']! as String);
  }
  for (final list in ['excludeCredentials', 'allowCredentials']) {
    final entries = options[list];
    if (entries is! List<Object?>) continue;
    final converted = publicKey[list]! as JSArray<JSObject>;
    for (var i = 0; i < entries.length; i++) {
      final id = (entries[i]! as Map<String, Object?>)['id']! as String;
      converted.toDart[i]['id'] = _decode(id);
    }
  }
  return JSObject()..['publicKey'] = publicKey;
}

/// [Authenticator] over `navigator.credentials`.
class BrowserAuthenticator implements Authenticator {
  const BrowserAuthenticator();

  @override
  bool get supported => _credentials != null && _publicKeyCredential != null;

  @override
  Future<Map<String, Object?>> create(Map<String, Object?> options) async {
    final response = await _prompt(
      () => _credentials!.create(_publicKey(options)),
    );
    return {
      'clientDataJSON': _bytesOf(response.$2, 'clientDataJSON'),
      'attestationObject': _bytesOf(response.$2, 'attestationObject'),
    };
  }

  @override
  Future<Map<String, Object?>> get(Map<String, Object?> options) async {
    final (credential, response) = await _prompt(
      () => _credentials!.get(_publicKey(options)),
    );
    return {
      'id': (credential['id']! as JSString).toDart,
      'clientDataJSON': _bytesOf(response, 'clientDataJSON'),
      'authenticatorData': _bytesOf(response, 'authenticatorData'),
      'signature': _bytesOf(response, 'signature'),
      'userHandle': _bytesOf(response, 'userHandle'),
    };
  }

  /// The browser rejects the promise when the person closes the prompt,
  /// when the time ends, and when this authenticator has the passkey
  /// already. The app treats each as "nothing changed".
  Future<(JSObject, JSObject)> _prompt(
    JSPromise<JSObject?> Function() call,
  ) async {
    final JSObject? credential;
    try {
      credential = await call().toDart;
    } catch (_) {
      throw const PasskeyCanceled();
    }
    if (credential == null) throw const PasskeyCanceled();
    return (credential, credential['response']! as JSObject);
  }
}

/// Sends [body] as JSON to [path] of the page's origin. The browser adds
/// the session cookie and the `Origin` header.
Future<PostAnswer> postJson(String path, Map<String, Object?> body) async {
  final init = JSObject()
    ..['method'] = 'POST'.toJS
    ..['credentials'] = 'same-origin'.toJS
    ..['headers'] = {'content-type': 'application/json'}.jsify()
    ..['body'] = jsonEncode(body).toJS;
  final response = await _fetch(path, init).toDart;
  final text = (await response.text().toDart).toDart;
  Map<String, Object?> json = const {};
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map<String, Object?>) json = decoded;
  } on FormatException {
    // An answer that is not JSON has only its status.
  }
  return (status: response.status, body: json);
}
