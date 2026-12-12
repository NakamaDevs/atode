@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/github_sign_in.dart' show sessionCookie;
import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

void main() {
  late Serverpod pod;
  late HttpClient http;

  setUpAll(() async {
    pod = await startServer([
      '--mode',
      'test',
      '--apply-migrations',
    ], environment: Platform.environment);
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  Future<({int status, Map<String, Object?> body})> post(
    String path,
    Map<String, Object?> json, {
    String? session,
  }) async {
    final request = await http.postUrl(serverUri(pod, '').resolve(path));
    if (session != null) request.cookies.add(Cookie(sessionCookie, session));
    request.headers.set('origin', 'http://localhost:${pod.server.port}');
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(json)));
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    return (
      status: response.statusCode,
      body: jsonDecode(text) as Map<String, Object?>,
    );
  }

  test('GH55-AC14 with no sender settings, email is off', () async {
    final session = await pod.createSession();
    final String cookie;
    try {
      final account = await AccountRow.db.insertRow(
        session,
        AccountRow(createdAt: DateTime.now().toUtc()),
      );
      cookie = await WebSessions(session).create(account.id!);
    } finally {
      await session.close();
    }
    final status = await post('/auth/email/status', {}, session: cookie);
    expect(status.status, HttpStatus.ok);
    expect(status.body, {'available': false, 'email': null, 'pending': null});

    final set = await post('/auth/email/set', {
      'email': 'ada@example.test',
    }, session: cookie);
    expect(set.status, HttpStatus.serviceUnavailable);
    expect(set.body, {'error': 'email_off'});
    for (final (path, body, session) in [
      ('/auth/email/verify', {'code': 'x' * 43}, cookie),
      ('/auth/email/recover', {'email': 'ada@example.test'}, null),
    ]) {
      final reply = await post(path, body, session: session);
      expect(reply.status, HttpStatus.serviceUnavailable, reason: path);
      expect(reply.body, {'error': 'email_off'});
    }
  });
}
