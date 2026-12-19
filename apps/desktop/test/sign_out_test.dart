/// GH110-AC12: a sign-out of the desktop app ends the device session on
/// the server, and keeps no token.
library;

import 'dart:async';

import 'package:atode_client/atode_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  final refresh = 'atode_rt_${'f' * 32}${'h' * 43}';

  Future<TestApp> signedIn(String token) async {
    final app = TestApp();
    await app.signInBefore();
    app.vault.tokens['desktop'] = DeviceCredential(token: token).encode();
    await app.controller.load();
    return app;
  }

  test('GH110-AC12 revokes the device session and deletes it', () async {
    final app = await signedIn(refresh);
    await app.controller.signOut();
    expect(app.posts, hasLength(1));
    expect('${app.posts.single.$1}', '${serverUrl}oauth/revoke');
    expect(app.posts.single.$2, {'token': refresh});
    expect(app.vault.tokens, isEmpty);
    expect(app.controller.signedIn, isFalse);
  });

  test('GH110-AC12 deletes the session when the server fails', () async {
    final app = await signedIn(refresh);
    app.answerPost = () async => throw StateError('no network');
    await app.controller.signOut();
    expect(app.posts, hasLength(1));
    expect(app.vault.tokens, isEmpty);
    expect(app.controller.signedIn, isFalse);
  });

  test('GH110-AC12 deletes the session before a server that does not '
      'answer', () async {
    final app = await signedIn(refresh);
    final gate = Completer<({int status, String body})>();
    app.answerPost = () => gate.future;
    final done = app.controller.signOut();
    await pumpEventQueue();
    expect(app.posts, hasLength(1));
    expect(app.vault.tokens, isEmpty);
    expect(app.controller.signedIn, isFalse);
    gate.complete((status: 200, body: '{}'));
    await done;
  });

  test('GH110-AC12 a pasted token is deleted and not sent', () async {
    final app = await signedIn('atode_${'x' * 43}');
    await app.controller.signOut();
    expect(app.posts, isEmpty);
    expect(app.vault.tokens, isEmpty);
  });
}
