@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';

const testToken = committedTestToken;

void main() {
  late Serverpod pod;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
  });

  tearDownAll(() async {
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() => resetLinks(pod));

  Client client(String? token) {
    final c = Client('http://localhost:${pod.server.port}/')
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(c.close);
    return c;
  }

  Future<T> withSession<T>(Future<T> Function(Accounts accounts) body) async {
    final session = await pod.createSession();
    try {
      return await body(Accounts(session));
    } finally {
      await session.close();
    }
  }

  Future<NewClient> newClient(int githubUserId, String label) =>
      withSession((accounts) async {
        final account = await accounts.findOrCreate(
          githubUserId: githubUserId,
          githubLogin: 'user$githubUserId',
        );
        return accounts.createClient(account.id!, label);
      });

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

  group('M4-AC12: the API needs a token', () {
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

    test('the migrated test token works', () async {
      final outcomes = await client(testToken).link.save([link('a')]);
      expect(outcomes.single.created, isTrue);
      final page = await client(testToken).link.list(null, 10);
      expect([for (final l in page.links) l.url], ['https://example.com/a']);
    });
  });

  test('M8-AC4: each account sees only its own links', () async {
    final ada = await newClient(201, 'Ada laptop');
    final bob = await newClient(202, 'Bob laptop');
    final adaSave = await client(ada.token).link.save([link('same')]);
    final bobSave = await client(bob.token).link.save([link('same')]);
    expect(adaSave.single.created, isTrue);
    expect(bobSave.single.created, isTrue);
    await client(bob.token).link.save([link('bob-only')]);

    final adaList = await client(ada.token).link.list(null, 500);
    final bobList = await client(bob.token).link.list(null, 500);
    expect(
      [for (final l in adaList.links) l.url],
      ['https://example.com/same'],
    );
    expect(
      [for (final l in bobList.links) l.url],
      ['https://example.com/same', 'https://example.com/bob-only'],
    );

    final session = await pod.createSession();
    try {
      final row = await server.LinkRow.db.findFirstRow(
        session,
        where: (t) =>
            t.accountId.equals(ada.client.accountId) &
            t.normalizedUrl.equals('https://example.com/same'),
      );
      expect(row?.clientId, ada.client.id);
    } finally {
      await session.close();
    }
  });

  test(
    'M8-AC6: a cursor of one account never returns links of another',
    () async {
      final ada = await newClient(203, 'Ada');
      final bob = await newClient(204, 'Bob');
      await client(ada.token).link.save([link('a1')]);
      final adaPage = await client(ada.token).link.list(null, 500);
      await client(bob.token).link.save([link('b1'), link('b2')]);
      final after = await client(ada.token).link.list(adaPage.cursor, 500);
      expect(after.links, isEmpty);
      expect(after.hasMore, isFalse);
    },
  );

  group('M8-AC5: tokens that do not authenticate over HTTP', () {
    test('an unknown well-formed token', () async {
      final token = generateToken();
      await expectLater(client(token).link.save([link('x')]), unauthenticated);
      await expectLater(client(token).link.list(null, 10), unauthenticated);
    });

    test('a token on a revoked client', () async {
      final created = await newClient(205, 'Old phone');
      await withSession(
        (accounts) =>
            accounts.revokeClient(created.client.accountId, created.client.id!),
      );
      await expectLater(
        client(created.token).link.save([link('x')]),
        unauthenticated,
      );
      await expectLater(
        client(created.token).link.list(null, 10),
        unauthenticated,
      );
    });
  });

  test('M8-AC12: with no OAuth App, sign-in answers 503', () async {
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final request = await http.getUrl(
      Uri.parse('http://localhost:${pod.server.port}/auth/github/start'),
    );
    request.followRedirects = false;
    final response = await request.close();
    final body = await systemEncoding.decoder.bind(response).join();
    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(body, contains('Sign-in is not configured'));
    // The rest of the server works.
    expect((await client(testToken).link.list(null, 1)).links, isEmpty);
  });

  test('M10-AC5: with no web directory, GET / goes on to Serverpod', () async {
    // This server starts with no ATODE_WEB_DIR, and the test directory
    // has no `web` folder.
    expect(Platform.environment['ATODE_WEB_DIR'], isNull);
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final request = await http.getUrl(
      Uri.parse('http://localhost:${pod.server.port}/'),
    );
    request.followRedirects = false;
    final response = await request.close();
    final body = await systemEncoding.decoder.bind(response).join();
    expect(response.headers.value('content-security-policy'), isNull);
    expect(body, isNot(contains('<title>Atode</title>')));
  });

  Future<(int, String)> runMain(
    Map<String, String> environment, {
    String mode = 'test',
  }) async {
    final process = await Process.start(
      Platform.resolvedExecutable,
      ['run', 'bin/main.dart', '--mode', mode],
      environment: environment,
      includeParentEnvironment: false,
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
    return (exitCode, output.toString());
  }

  Map<String, String> baseEnvironment() => {
    'PATH': Platform.environment['PATH'] ?? '',
    'HOME': Platform.environment['HOME'] ?? '',
    'PUB_CACHE': ?Platform.environment['PUB_CACHE'],
  };

  test('M4-AC13: bin/main.dart exits and names a short token', () async {
    final (exitCode, output) = await runMain({
      ...baseEnvironment(),
      'SERVERPOD_PASSWORD_atodeApiToken': 'too-short',
    });
    expect(exitCode, isNot(anyOf(0, -1)), reason: 'it must exit by itself');
    expect(output, contains('atodeApiToken'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('M8-AC11: a bad allowlist stops the server', () async {
    final (exitCode, output) = await runMain({
      ...baseEnvironment(),
      'ATODE_ALLOWED_GITHUB_IDS': 'ada',
    });
    expect(exitCode, isNot(anyOf(0, -1)), reason: 'it must exit by itself');
    expect(output, contains('ATODE_ALLOWED_GITHUB_IDS'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('M8-AC18: a token without the owner stops the server', () async {
    // Development has no test owner to fall back on.
    final (exitCode, output) = await runMain({
      ...baseEnvironment(),
      'SERVERPOD_PASSWORD_atodeApiToken': 'x' * 64,
    }, mode: 'development');
    expect(exitCode, isNot(anyOf(0, -1)), reason: 'it must exit by itself');
    expect(output, contains('ATODE_OWNER_GITHUB_ID'));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
