/// Unit tests for the deployed-server mode of the M5 E2E (M7-AC11).
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:test/test.dart';

final token = 'd' * 64;

void main() {
  group('DeployedServer.fromEnvironment', () {
    test('M7-AC11: no server URL means the local server', () {
      expect(DeployedServer.fromEnvironment(const {}), isNull);
    });

    test('M7-AC11: reads the URL, the token, and the ssh host', () {
      final server = DeployedServer.fromEnvironment({
        'ATODE_E2E_SERVER_URL': 'https://atode-hdd.exe.xyz',
        'ATODE_E2E_TOKEN': token,
      })!;
      expect(server.url, 'https://atode-hdd.exe.xyz/');
      expect(server.token, token);
      expect(server.sshHost, 'atode-hdd.exe.xyz');
    });

    test('M7-AC11: ATODE_E2E_SSH_HOST overrides the ssh host', () {
      final server = DeployedServer.fromEnvironment({
        'ATODE_E2E_SERVER_URL': 'https://atode-hdd.exe.xyz/',
        'ATODE_E2E_TOKEN': token,
        'ATODE_E2E_SSH_HOST': 'other.exe.xyz',
      })!;
      expect(server.sshHost, 'other.exe.xyz');
    });

    test('M7-AC11: refuses a missing or short token, or a non-https URL', () {
      for (final env in [
        {'ATODE_E2E_SERVER_URL': 'https://atode-hdd.exe.xyz/'},
        {
          'ATODE_E2E_SERVER_URL': 'https://atode-hdd.exe.xyz/',
          'ATODE_E2E_TOKEN': 'short',
        },
        {
          'ATODE_E2E_SERVER_URL': 'http://atode-hdd.exe.xyz/',
          'ATODE_E2E_TOKEN': token,
        },
      ]) {
        expect(() => DeployedServer.fromEnvironment(env), throwsArgumentError);
      }
    });

    test('M7-AC11: an error never shows the token', () {
      try {
        DeployedServer.fromEnvironment({
          'ATODE_E2E_SERVER_URL': 'http://atode-hdd.exe.xyz/',
          'ATODE_E2E_TOKEN': token,
        });
        fail('expected an ArgumentError');
      } on ArgumentError catch (e) {
        expect('$e', isNot(contains(token)));
      }
    });
  });

  group('deleteLinksUnder', () {
    test('M7-AC11: deletes only links under one E2E page server', () {
      expect(
        deleteLinksUnder('http://127.0.0.1:53123/'),
        "DELETE FROM link WHERE url LIKE 'http://127.0.0.1:53123/%'",
      );
    });

    test('M7-AC11: refuses any other prefix', () {
      for (final prefix in [
        'http://127.0.0.1:/',
        'http://127.0.0.1:53123',
        'https://example.com/',
        "http://127.0.0.1:1/' OR 1=1 --",
        'http://127.0.0.1:53123/%',
      ]) {
        expect(
          () => deleteLinksUnder(prefix),
          throwsArgumentError,
          reason: prefix,
        );
      }
    });
  });

  group('deployed lifecycle', () {
    late List<String> commands;
    late AtodeServerHarness harness;

    setUp(() {
      commands = [];
      harness = AtodeServerHarness(
        '/repo',
        environment: {
          'ATODE_E2E_SERVER_URL': 'https://127.0.0.1:1/',
          'ATODE_E2E_TOKEN': token,
        },
        runCommand: (executable, arguments) async {
          commands.add([executable, ...arguments].join(' '));
          return ProcessResult(0, 0, '', '');
        },
        startTimeout: Duration.zero,
      );
    });

    test('M7-AC11: stop stops the server service over ssh', () async {
      await harness.stop();
      expect(commands, [
        'ssh 127.0.0.1 cd atode/current && docker compose stop server',
      ]);
    });

    test(
      'M7-AC11: tearDown deletes the run links, then starts a stopped server',
      () async {
        await harness.stop();
        commands.clear();
        // The server at 127.0.0.1:1 never answers, so the start times out
        // after the ssh calls.
        await expectLater(
          harness.tearDown(savedUnder: 'http://127.0.0.1:53123/'),
          throwsStateError,
        );
        expect(commands, [
          'ssh 127.0.0.1 cd atode/current && docker compose exec -T postgres '
              'psql --username atode --dbname atode --quiet --command '
              '"DELETE FROM link WHERE url LIKE \'http://127.0.0.1:53123/%\'"',
          'ssh 127.0.0.1 cd atode/current && docker compose start server',
        ]);
      },
    );

    test('M7-AC11: tearDown of a running server only deletes', () async {
      await harness.tearDown(savedUnder: 'http://127.0.0.1:53123/');
      expect(commands, hasLength(1));
      expect(commands.single, contains('DELETE FROM link'));
    });
  });
}
