@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:test/test.dart';

void main() {
  group('callServer', () {
    test('M10-AC11: a refused client call shows the server message', () {
      expect(
        callServer<void>(
          () async =>
              throw InvalidClientRequest(message: 'The client is revoked.'),
        ),
        throwsA(
          isA<ApiRefused>().having(
            (e) => e.message,
            'message',
            'The client is revoked.',
          ),
        ),
      );
    });

    test('M10-AC11: a refused list call shows the server message', () {
      expect(
        callServer<void>(
          () async => throw InvalidListRequest(message: 'Bad limit.'),
        ),
        throwsA(
          isA<ApiRefused>().having((e) => e.message, 'message', 'Bad limit.'),
        ),
      );
    });

    test('M10-AC13: a 401 ends the session', () {
      expect(
        callServer<void>(
          () async =>
              throw ServerpodClientUnknownHttpException('Unauthorized', 401),
        ),
        throwsA(isA<SessionEnded>()),
      );
    });

    test('M10-AC13: another failure stays as it is', () {
      expect(
        callServer<void>(
          () async => throw ServerpodClientUnknownHttpException('Down', 503),
        ),
        throwsA(
          isA<ServerpodClientHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
    });

    test('a successful call returns its value', () async {
      expect(await callServer(() async => 7), 7);
    });
  });
}
