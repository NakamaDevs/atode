@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

/// The token in config/passwords.yaml for the test run mode.
const testToken = 'atode-test-token-for-local-tests-only';

void main() {
  late Serverpod pod;

  Future<void> clearLinks() async {
    final session = await pod.createSession();
    try {
      await server.LinkRow.db.deleteWhere(
        session,
        where: (t) => t.id.notEquals(null),
      );
    } finally {
      await session.close();
    }
  }

  setUpAll(() async {
    pod = buildServer(['--mode', 'test', '--apply-migrations']);
    await pod.start();
    await clearLinks();
  });

  tearDownAll(() async {
    await clearLinks();
    await pod.shutdown(exitProcess: false);
  });

  Client client(String? token) {
    final c = Client('http://localhost:${pod.server.port}/')
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(c.close);
    return c;
  }

  LinkData link(String path) => LinkData(
    url: 'https://example.com/$path',
    normalizedUrl: 'https://example.com/$path',
    title: path,
    savedAt: DateTime.utc(2026, 12, 7),
    tags: [],
    favorite: false,
    source: 'chromeExtension',
  );

  final unauthenticated = throwsA(
    isA<ServerpodClientException>().having(
      (e) => e.statusCode,
      'statusCode',
      HttpStatus.unauthorized,
    ),
  );

  group('M4-AC12: the API needs the token', () {
    for (final (name, token) in [
      ('no token', null),
      ('a wrong token', 'atode-wrong-token-of-the-right-length-0'),
      ('a prefix of the token', testToken.substring(0, 32)),
    ]) {
      test('$name is refused and stores nothing', () async {
        await expectLater(
          client(token).link.save([link(name)]),
          unauthenticated,
        );
        await expectLater(client(token).link.list(null, 10), unauthenticated);
        final stored = await client(testToken).link.list(null, 500);
        expect(stored.links, isEmpty);
      });
    }

    test('the right token works', () async {
      final outcomes = await client(testToken).link.save([link('a')]);
      expect(outcomes.single.created, isTrue);
      final page = await client(testToken).link.list(null, 10);
      expect([for (final l in page.links) l.url], ['https://example.com/a']);
    });
  });

  test('M4-AC13: bin/main.dart exits and names the password', () async {
    final process = await Process.start(
      Platform.resolvedExecutable,
      ['run', 'bin/main.dart', '--mode', 'test'],
      environment: {'SERVERPOD_PASSWORD_atodeApiToken': 'too-short'},
    );
    final output = StringBuffer();
    final done = Future.wait([
      process.stdout.transform(systemEncoding.decoder).forEach(output.write),
      process.stderr.transform(systemEncoding.decoder).forEach(output.write),
    ]);
    final exitCode = await process.exitCode.timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        process.kill();
        return -1;
      },
    );
    await done;
    expect(exitCode, isNot(anyOf(0, -1)), reason: 'it must exit by itself');
    expect(output.toString(), contains('atodeApiToken'));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
