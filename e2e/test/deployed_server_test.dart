/// Unit tests for the deployed-server mode of the M5 E2E (M7-AC11).
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:test/test.dart';

final token = 'd' * 64;

void main() {
  group('the deployed harness', deployedHarnessTests);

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

  group('GH69-AC16: the web session of the test account', () {
    final session = 's' * 43;

    test('reads ATODE_E2E_WEB_SESSION, or null without it', () {
      final env = {
        'ATODE_E2E_SERVER_URL': 'https://atode.nakamadevs.com',
        'ATODE_E2E_TOKEN': token,
      };
      expect(DeployedServer.fromEnvironment(env)!.webSession, isNull);
      expect(
        DeployedServer.fromEnvironment({
          ...env,
          'ATODE_E2E_WEB_SESSION': session,
        })!.webSession,
        session,
      );
    });

    test('refuses a short value, and the error never shows it', () {
      try {
        DeployedServer.fromEnvironment({
          'ATODE_E2E_SERVER_URL': 'https://atode.nakamadevs.com',
          'ATODE_E2E_TOKEN': token,
          'ATODE_E2E_WEB_SESSION': 'short-session-value',
        });
        fail('expected an ArgumentError');
      } on ArgumentError catch (e) {
        expect('$e', isNot(contains('short-session-value')));
      }
    });
  });

  group('deleteLinksUnder', () {
    test('GH61-AC5: deletes only links of the test account under one E2E '
        'page server', () {
      expect(
        deleteLinksUnder('http://127.0.0.1:53123/'),
        'DELETE FROM link '
        "WHERE \"accountId\" = '00000000-0000-4000-8000-000000006101' "
        "AND url LIKE 'http://127.0.0.1:53123/%'",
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
          final command = arguments.last;
          final output = command.contains('FROM api_token')
              ? '$e2eAccountId\n'
              : command.contains('SELECT count(*)')
              ? '0\n'
              : '';
          return ProcessResult(0, 0, output, '');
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
        expect(commands, hasLength(4));
        expect(commands[0], contains('DELETE FROM link'));
        expect(commands[1], contains('SELECT count(*) FROM link'));
        // The start asks for the account of the token first (GH61-AC4).
        expect(commands[2], contains('FROM api_token'));
        expect(
          commands[3],
          'ssh 127.0.0.1 cd atode/current && docker compose start server',
        );
      },
    );

    test('GH61-AC6: a failed cleanup still starts a stopped server', () async {
      await harness.stop();
      commands.clear();
      await expectLater(
        harness.tearDown(savedUnder: 'https://example.com/'),
        throwsA(anything),
      );
      expect(commands.last, endsWith('docker compose start server'));
    });

    test('M7-AC11: tearDown of a running server only deletes', () async {
      await harness.tearDown(savedUnder: 'http://127.0.0.1:53123/');
      expect(commands, hasLength(2));
      expect(commands[0], contains('DELETE FROM link'));
      expect(commands[1], contains('SELECT count(*) FROM link'));
    });
  });
}

/// A fake `ssh <host> <command>` for the deployed harness: it records each
/// remote command and answers the `psql` calls.
final class FakeVm {
  /// The account that the database gives for the token hash.
  String tokenAccount = e2eAccountId;

  /// How many links of the run the database still has after the cleanup.
  int linksLeft = 0;

  final commands = <String>[];

  Future<ProcessResult> run(String executable, List<String> arguments) async {
    expect(executable, 'ssh');
    expect(arguments.first, 'vm.example');
    final command = arguments.last;
    commands.add(command);
    if (command.contains('FROM api_token')) {
      return ProcessResult(0, 0, '$tokenAccount\n', '');
    }
    if (command.contains('SELECT count(*) FROM link')) {
      return ProcessResult(0, 0, '$linksLeft\n', '');
    }
    return ProcessResult(0, 0, '', '');
  }
}

void deployedHarnessTests() {
  const testToken = 'atode_0123456789abcdefghijklmnopqrstuvwxyzABCDEFG';
  // sha256 of testToken, as the server stores it.
  late FakeVm vm;

  AtodeServerHarness harness() => AtodeServerHarness(
    '/repo',
    environment: {
      'ATODE_E2E_SERVER_URL': 'https://127.0.0.1:1/',
      'ATODE_E2E_TOKEN': testToken,
      'ATODE_E2E_SSH_HOST': 'vm.example',
    },
    runCommand: (executable, arguments) => vm.run(executable, arguments),
  );

  setUp(() => vm = FakeVm());

  test(
    'GH61-AC4: asks which account has the hash of the token, once',
    () async {
      final deployed = harness();
      await deployed.setUp();
      await deployed.setUp();
      expect(vm.commands, hasLength(1));
      expect(vm.commands.single, contains('FROM api_token'));
      expect(vm.commands.single, contains(tokenHash(testToken)));
      expect(vm.commands.single, isNot(contains(testToken)));
    },
  );

  test('GH61-AC4: refuses the token of another account before any '
      'scenario runs', () async {
    vm.tokenAccount = '00000000-0000-4000-8000-000000000001';
    for (final call in [harness().setUp, harness().start]) {
      try {
        await call();
        fail('expected a StateError');
      } on StateError catch (e) {
        expect(e.message, contains('is not the token of the E2E test account'));
        expect(e.message, contains(e2eAccountId));
        expect(e.message, isNot(contains(testToken)));
      }
    }
    // Nothing but the question went to the VM.
    expect(vm.commands.every((c) => c.contains('FROM api_token')), isTrue);
  });

  test('GH61-AC4: refuses when the database knows no such token', () async {
    vm.tokenAccount = '';
    await expectLater(harness().setUp(), throwsStateError);
  });

  test('GH61-AC5 and AC6: the cleanup deletes in the test account, then '
      'counts what every account still has', () async {
    final deployed = harness();
    await deployed.setUp();
    vm.commands.clear();
    await deployed.tearDown(savedUnder: 'http://127.0.0.1:53123/');
    expect(vm.commands, hasLength(2));
    expect(vm.commands[0], contains('DELETE FROM link'));
    expect(vm.commands[0], contains(e2eAccountId));
    expect(vm.commands[0], contains("LIKE 'http://127.0.0.1:53123/%'"));
    expect(vm.commands[1], contains('SELECT count(*) FROM link'));
    expect(vm.commands[1], contains("LIKE 'http://127.0.0.1:53123/%'"));
    expect(vm.commands[1], isNot(contains(e2eAccountId)));
  });

  test(
    'GH61-AC6: a link of the run in another account fails the run',
    () async {
      final deployed = harness();
      await deployed.setUp();
      vm.linksLeft = 2;
      try {
        await deployed.tearDown(savedUnder: 'http://127.0.0.1:53123/');
        fail('expected a StateError');
      } on StateError catch (e) {
        expect(e.message, contains('2 links'));
        expect(e.message, contains('http://127.0.0.1:53123/'));
      }
    },
  );
}
