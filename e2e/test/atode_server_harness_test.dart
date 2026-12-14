/// Unit tests for the database of a local E2E server (GH-37): one database
/// for each harness, and a sweep of the databases that dead runs left.
@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:test/test.dart';

/// A fake `docker exec atode-postgres`: it records each command and keeps a
/// list of database names, like the real container.
final class FakePostgres {
  FakePostgres([Iterable<String> names = const []]) : names = [...names];

  final List<String> names;
  final List<String> commands = [];

  /// The database names that `dropdb` got, in order.
  final List<String> dropped = [];

  /// The database names that `createdb` got, in order.
  final List<String> created = [];

  /// When set, every command fails with this error output.
  String? failure;

  Future<ProcessResult> run(String executable, List<String> arguments) async {
    commands.add([executable, ...arguments].join(' '));
    if (failure case final failure?) return ProcessResult(0, 1, '', failure);
    if (executable != 'docker' || arguments.first != 'exec') {
      throw StateError('Unexpected command: ${commands.last}');
    }
    expect(arguments[1], AtodeServerHarness.container);
    expect(arguments.sublist(3, 5), ['--username', 'postgres']);
    switch (arguments[2]) {
      case 'psql':
        return ProcessResult(0, 0, '${names.join('\n')}\n', '');
      case 'createdb':
        created.add(arguments.last);
        names.add(arguments.last);
      case 'dropdb':
        dropped.add(arguments.last);
        names.remove(arguments.last);
      default:
        throw StateError('Unexpected command: ${commands.last}');
    }
    return ProcessResult(0, 0, '', '');
  }
}

final runName = RegExp(r'^atode_e2e_([0-9]+)_[0-9a-f]{8}$');

void main() {
  late FakePostgres postgres;

  AtodeServerHarness local({Set<int> alive = const {}, int? processId}) =>
      AtodeServerHarness(
        '/repo',
        environment: const {},
        runCommand: postgres.run,
        processAlive: (pid) async => alive.contains(pid),
        processId: processId,
      );

  setUp(() => postgres = FakePostgres(['postgres', 'atode', 'atode_test']));

  test('GH37-AC1: setUp creates a new database named for the pid', () async {
    final harness = local();
    await harness.setUp();
    expect(postgres.created, [harness.database]);
    final match = runName.firstMatch(harness.database);
    expect(match, isNotNull, reason: harness.database);
    expect(match!.group(1), '$pid');
    expect(harness.database.length, lessThanOrEqualTo(63));
  });

  test('GH37-AC1: two harnesses in one process get two names', () async {
    final first = local();
    final second = local();
    await first.setUp();
    await second.setUp();
    expect(first.database, isNot(second.database));
    expect(postgres.created, [first.database, second.database]);
    // The second setUp does not drop the database of the first one: its
    // process, this one, is alive.
    expect(postgres.dropped, isEmpty);
  });

  test('GH37-AC1: the database has no name before setUp', () {
    expect(() => local().database, throwsStateError);
  });

  test('GH37-AC2: the server gets the name of its own database', () async {
    final harness = local();
    final other = local();
    await harness.setUp();
    await other.setUp();
    final environment = harness.localServerEnvironment();
    expect(environment['SERVERPOD_DATABASE_NAME'], harness.database);
    expect(environment['SERVERPOD_API_SERVER_PORT'], '${harness.port}');
    expect(environment.values, isNot(contains(other.database)));
    expect(environment.values, isNot(contains('atode_e2e')));
  });

  test('GH13: each local server gets its own free admin port', () async {
    final harness = local();
    final other = local();
    await harness.setUp();
    await other.setUp();
    final environment = harness.localServerEnvironment();
    expect(environment['SERVERPOD_WEB_SERVER_PORT'], '${harness.adminPort}');
    expect(
      environment['SERVERPOD_WEB_SERVER_PUBLIC_PORT'],
      '${harness.adminPort}',
    );
    expect(harness.adminPort, isNot(harness.port));
    expect(harness.adminPort, isNot(other.adminPort));
    expect(harness.adminUrl, 'http://localhost:${harness.adminPort}/');
  });

  test('GH37-AC2: serverEnvironment cannot change the database', () async {
    final harness = AtodeServerHarness(
      '/repo',
      environment: const {},
      runCommand: postgres.run,
      processAlive: (pid) async => false,
      serverEnvironment: const {
        'SERVERPOD_DATABASE_NAME': 'atode',
        'ATODE_GITHUB_URL': 'http://127.0.0.1:1/',
      },
    );
    await harness.setUp();
    final environment = harness.localServerEnvironment();
    expect(environment['SERVERPOD_DATABASE_NAME'], harness.database);
    expect(environment['ATODE_GITHUB_URL'], 'http://127.0.0.1:1/');
  });

  test('GH37-AC3: tearDown drops its own database, and no other', () async {
    final harness = local();
    final other = local();
    await harness.setUp();
    await other.setUp();
    await harness.tearDown();
    expect(postgres.dropped, [harness.database]);
    expect(postgres.names, contains(other.database));
    expect(postgres.names, containsAll(['postgres', 'atode', 'atode_test']));
    expect(postgres.commands.last, contains('dropdb'));
    expect(postgres.commands.last, contains('--if-exists'));
    expect(postgres.commands.last, contains('--force'));
  });

  test('GH37-AC3: tearDown before setUp drops nothing', () async {
    await local().tearDown();
    expect(postgres.commands, isEmpty);
  });

  test('GH37-AC4: setUp drops the databases of dead runs first', () async {
    postgres.names.addAll([
      'atode_e2e_111_0123abcd',
      'atode_e2e_111_89abcdef',
      'atode_e2e_222_0123abcd',
    ]);
    final harness = local(alive: {222}, processId: 333);
    await harness.setUp();
    expect(postgres.dropped, [
      'atode_e2e_111_0123abcd',
      'atode_e2e_111_89abcdef',
    ]);
    expect(postgres.names, contains('atode_e2e_222_0123abcd'));
    final sweep = postgres.commands.indexWhere((c) => c.contains(' dropdb '));
    final create = postgres.commands.indexWhere(
      (c) => c.contains(' createdb '),
    );
    expect(sweep, lessThan(create));
    expect(harness.database, startsWith('atode_e2e_333_'));
  });

  test('GH37-AC4: the sweep keeps every other database', () async {
    const others = [
      // The old fixed database: a run of an older checkout can still use it.
      'atode_e2e',
      // GH-23 run databases.
      'atode_test_111_0123abcd',
      'atode_test_111_0123abcd_migration',
      'atode_test_migration',
      // Names that only look like a run database.
      'atode_e2e_',
      'atode_e2e_111',
      'atode_e2e_111_0123abc',
      'atode_e2e_111_0123abcde',
      'atode_e2e_111_0123ABCD',
      'atode_e2e_111_0123abcg',
      'atode_e2e_abc_0123abcd',
      'atode_e2e_111_0123abcd_migration',
      'xatode_e2e_111_0123abcd',
      'atode_e2e_-1_0123abcd',
      'template1',
    ];
    postgres.names.addAll(others);
    // No process is alive, so only the name protects these databases.
    await local().setUp();
    expect(postgres.dropped, isEmpty);
    expect(postgres.names, containsAll(others));
    expect(postgres.names, containsAll(['postgres', 'atode', 'atode_test']));
  });

  test('GH37-AC4: the sweep keeps the databases of its own process', () async {
    postgres.names.add('atode_e2e_333_0123abcd');
    // The process check says "dead" for every pid. The harness's own pid is
    // alive by definition, so it must not ask.
    await local(processId: 333).setUp();
    expect(postgres.dropped, isEmpty);
  });

  test('GH37-AC4: staleRunDatabases picks only dead run databases', () async {
    final stale = await staleRunDatabases([
      'atode',
      'atode_e2e',
      'atode_e2e_1_00000000',
      'atode_e2e_2_00000000',
      'atode_test_1_00000000',
      '',
    ], (pid) async => pid == 2);
    expect(stale, ['atode_e2e_1_00000000']);
  });

  group('processAliveByKill', () {
    Future<bool> check(int exitCode, String stderr) => processAliveByKill(
      4242,
      runCommand: (executable, arguments) async {
        expect([executable, ...arguments], ['kill', '-0', '4242']);
        return ProcessResult(0, exitCode, '', stderr);
      },
    );

    test('GH37-AC4: exit 0 means alive', () async {
      expect(await check(0, ''), isTrue);
    });

    test('GH37-AC4: "No such process" means not alive', () async {
      expect(await check(1, 'kill: 4242: No such process'), isFalse);
    });

    test('GH37-AC4: "Operation not permitted" means alive', () async {
      expect(await check(1, 'kill: 4242: Operation not permitted'), isTrue);
    });

    test(
      'GH37-AC4: the real check knows this process and a dead one',
      () async {
        expect(await processAliveByKill(pid), isTrue);
        final dead = await Process.start('true', const []);
        await dead.exitCode;
        expect(await processAliveByKill(dead.pid), isFalse);
      },
    );
  });

  test('GH37-AC5: a deployed harness creates and drops no database', () async {
    final harness = AtodeServerHarness(
      '/repo',
      environment: {
        'ATODE_E2E_SERVER_URL': 'https://127.0.0.1:1/',
        'ATODE_E2E_TOKEN': 'd' * 64,
      },
      // The one command of a deployed setUp asks for the account of the
      // token (GH61-AC4).
      runCommand: (executable, arguments) async {
        if (executable == 'ssh') {
          return ProcessResult(0, 0, '$e2eAccountId\n', '');
        }
        return postgres.run(executable, arguments);
      },
      processAlive: (pid) async => fail('A deployed run checks no process.'),
    );
    postgres.names.add('atode_e2e_111_0123abcd');
    await harness.setUp();
    await harness.tearDown();
    expect(postgres.commands, isEmpty);
    expect(() => harness.database, throwsStateError);
  });

  test('GH37-AC6: a docker failure names the command and the fix', () async {
    postgres.failure = 'Error: No such container: atode-postgres';
    final harness = local();
    try {
      await harness.setUp();
      fail('expected a StateError');
    } on StateError catch (e) {
      expect(e.message, contains('docker exec atode-postgres psql'));
      expect(e.message, contains('mise run server:db:up'));
      expect(e.message, contains('No such container'));
      expect(e.message, isNot(contains(harness.token)));
    }
  });

  test('GH37-AC6: a failed drop in tearDown names the command', () async {
    final harness = local();
    await harness.setUp();
    postgres.failure = 'dropdb: error: connection refused';
    try {
      await harness.tearDown();
      fail('expected a StateError');
    } on StateError catch (e) {
      expect(
        e.message,
        contains(
          'docker exec atode-postgres dropdb --if-exists --force '
          '${harness.database}',
        ),
      );
      expect(e.message, contains('mise run server:db:up'));
      expect(e.message, isNot(contains(harness.token)));
    }
  });
}
