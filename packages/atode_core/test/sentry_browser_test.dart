@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:atode_core/sentry_browser.dart';
import 'package:test/test.dart';

@JS('dispatchEvent')
external bool _dispatch(JSObject event);

@JS('ErrorEvent')
extension type _ErrorEvent._(JSObject _) implements JSObject {
  external _ErrorEvent(String type, JSObject init);
}

@JS('Error')
extension type _JsError._(JSObject _) implements JSObject {
  external _JsError(String message);
}

@JS('eval')
external JSObject _eval(String code);

void main() {
  test('GH36-AC5: an uncaught JavaScript error event is reported', () {
    final sent = <String>[];
    final remove = installSentryLocal(
      logger: 'atode_web',
      send: (uri, body) => sent.add(body),
    );
    addTearDown(remove);
    _dispatch(
      _ErrorEvent(
        'error',
        {
              'message': 'Uncaught Error: page boom',
              'error': _JsError('page boom'),
            }.jsify()!
            as JSObject,
      ),
    );
    expect(sent, hasLength(1));
    expect(sent.single, contains('page boom'));
    expect(sent.single, contains('"type":"Error"'));
  });

  test('GH36-AC5: an error whose fields throw is still reported', () {
    final sent = <String>[];
    final remove = installSentryLocal(
      logger: 'atode_web',
      send: (uri, body) => sent.add(body),
    );
    addTearDown(remove);
    final hostile = _eval(
      "({get name() { throw new Error('n'); }, "
      "get message() { throw new Error('m'); }})",
    );
    _dispatch(
      _ErrorEvent(
        'error',
        {'message': 'Uncaught', 'error': hostile}.jsify()! as JSObject,
      ),
    );
    expect(sent, hasLength(1));
    expect(sent.single, contains('could not be read'));
  });

  test('GH36-AC5: after remove, nothing is reported', () {
    final sent = <String>[];
    installSentryLocal(
      logger: 'atode_web',
      send: (uri, body) => sent.add(body),
    )();
    _dispatch(_ErrorEvent('error', {'message': 'late'}.jsify()! as JSObject));
    expect(sent, isEmpty);
  });
}
