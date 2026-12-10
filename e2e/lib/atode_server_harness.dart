/// Runs the real Atode Serverpod server for the M5 E2E.
///
/// By default the server runs as its own process (`dart run bin/main.dart`),
/// in the development run mode, on a free port, against its own new
/// database in the local `atode-postgres` container. The database is named
/// `atode_e2e_<pid>_<hex>` (GH-37), so runs in two worktrees at the same time
/// do not share one. Each run gets a random token. `mise run server:db:up`
/// must run first; `scripts/e2e.sh` does it.
///
/// With `ATODE_E2E_SERVER_URL` set, the harness uses that deployed server
/// instead (M7-AC11, `mise run e2e:deployed`). It stops and starts the
/// `server` Compose service over ssh, and deletes the links the run saved.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:path/path.dart' as p;

/// A deployed Atode server that the M5 E2E runs against (M7-AC11).
final class DeployedServer {
  DeployedServer._(this.url, this.token, this.sshHost);

  /// The server URL with a trailing slash, as the options page stores it.
  final String url;

  /// The API token. Never print it.
  final String token;

  /// The ssh host of the VM, for stopping and starting the server.
  final String sshHost;

  /// Reads `ATODE_E2E_SERVER_URL`, `ATODE_E2E_TOKEN`, and the optional
  /// `ATODE_E2E_SSH_HOST` (default: the URL's host). Returns null when no
  /// server URL is set. Throws [ArgumentError] for a URL that is not https
  /// or a token shorter than 32 characters; the message never holds the
  /// token.
  static DeployedServer? fromEnvironment(Map<String, String> environment) {
    final raw = environment['ATODE_E2E_SERVER_URL'];
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw ArgumentError(
        'ATODE_E2E_SERVER_URL must be an https URL, not $raw.',
      );
    }
    final token = environment['ATODE_E2E_TOKEN'] ?? '';
    if (token.length < 32) {
      throw ArgumentError(
        'ATODE_E2E_TOKEN must hold the API token of $raw '
        '(at least 32 characters, got ${token.length}).',
      );
    }
    final url = raw.endsWith('/') ? raw : '$raw/';
    final sshHost = environment['ATODE_E2E_SSH_HOST'] ?? uri.host;
    return DeployedServer._(url, token, sshHost);
  }
}

/// The SQL that deletes the links one E2E run saved under [prefix], the
/// root URL of its local page server, such as `http://127.0.0.1:53123/`.
/// Throws [ArgumentError] for any other prefix, so a cleanup can never
/// delete other links.
String deleteLinksUnder(String prefix) {
  if (!RegExp(r'^http://127\.0\.0\.1:[0-9]{1,5}/$').hasMatch(prefix)) {
    throw ArgumentError.value(
      prefix,
      'prefix',
      'is not an E2E page server root',
    );
  }
  return "DELETE FROM link WHERE url LIKE '$prefix%'";
}

/// Runs a command, like [Process.run]. Tests pass a fake.
typedef CommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Says if a process with this ID exists. Tests pass a fake.
typedef ProcessAlive = Future<bool> Function(int pid);

/// The name of a database that one local harness made (GH37-AC1). Group 1
/// is the process ID of its `dart test` process. The GH-23 run databases
/// (`atode_test_<pid>_<hex>`) and the old fixed `atode_e2e` do not match.
final _runDatabase = RegExp(r'^atode_e2e_([0-9]+)_[0-9a-f]{8}$');

/// A new database name for a harness in the process [processId]:
/// `atode_e2e_<pid>_<hex>`, with 8 random hexadecimal characters.
String runDatabaseName(int processId) {
  final random = Random.secure();
  final hex = [
    for (var i = 0; i < 4; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return 'atode_e2e_${processId}_$hex';
}

/// The run databases in [names] whose process no longer exists (GH37-AC4).
/// Never returns a name that is not a run database, and never one of the
/// process [self], which is alive.
Future<List<String>> staleRunDatabases(
  Iterable<String> names,
  ProcessAlive alive, {
  int? self,
}) async {
  final stale = <String>[];
  for (final name in names) {
    final match = _runDatabase.firstMatch(name);
    if (match == null) continue;
    final processId = int.tryParse(match.group(1)!);
    // A number too large for an int is no process ID. Keep the database.
    if (processId == null || processId <= 0 || processId == self) continue;
    if (!await alive(processId)) stale.add(name);
  }
  return stale;
}

/// Says if the process [processId] exists, with `kill -0`. Dart has no
/// signal 0, so `Process.killPid` cannot do this check. A process that
/// belongs to another user gives "Operation not permitted": it exists.
/// Any other error than "No such process" also counts as alive, so an
/// error never causes a drop.
Future<bool> processAliveByKill(
  int processId, {
  CommandRunner runCommand = Process.run,
}) async {
  final result = await runCommand('kill', ['-0', '$processId']);
  if (result.exitCode == 0) return true;
  return !'${result.stderr}'.contains('No such process');
}

final class AtodeServerHarness {
  AtodeServerHarness(
    this.root, {
    Map<String, String>? environment,
    CommandRunner? runCommand,
    ProcessAlive? processAlive,
    int? processId,
    this.startTimeout = const Duration(minutes: 2),
    this.serverEnvironment = const {},
  }) : deployed = DeployedServer.fromEnvironment(
         environment ?? Platform.environment,
       ),
       _run = runCommand ?? Process.run,
       _alive = processAlive ?? processAliveByKill,
       _processId = processId ?? pid;

  final CommandRunner _run;
  final ProcessAlive _alive;

  /// The process ID in the database name: the Dart test process.
  final int _processId;

  /// More environment for a local server, such as the stub GitHub of the
  /// M8 sign-in E2E. A deployed server ignores it.
  final Map<String, String> serverEnvironment;

  /// How long [start] waits until `list` answers.
  final Duration startTimeout;

  /// The repository root.
  final String root;

  /// The deployed server, or null for a local one.
  final DeployedServer? deployed;

  static const container = 'atode-postgres';

  String? _database;

  /// The database of this local harness, `atode_e2e_<pid>_<hex>`. [setUp]
  /// makes the name. A deployed server has none.
  String get database =>
      _database ??
      (throw StateError('The harness has no database before setUp.'));

  final String _localToken = [
    for (var i = 0; i < 32; i++)
      Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The API token: the deployed one, or a random local one of 64 hex
  /// characters, new for each harness.
  String get token => deployed?.token ?? _localToken;

  late final int port;

  /// The admin port of a local server (#13). Development mode names 8191,
  /// so a fixed port would clash between runs.
  late final int adminPort;
  Process? _process;
  bool _deployedStopped = false;
  final _log = StringBuffer();

  /// The server URL as the options page takes it.
  String get url => deployed?.url ?? 'http://localhost:$port/';

  /// The admin site of a local server (#13).
  String get adminUrl => 'http://localhost:$adminPort/';

  /// The server output so far, for a failure message.
  String get log => '$_log';

  /// Drops the databases that dead runs left, creates [database], and picks
  /// a free port. Does nothing for a deployed server.
  Future<void> setUp() async {
    if (deployed != null) return;
    if (_database != null) throw StateError('setUp already ran.');
    final listing = await _docker([
      'psql',
      '--tuples-only',
      '--no-align',
      '--command',
      'SELECT datname FROM pg_database',
    ]);
    final names = const LineSplitter().convert(listing).map((n) => n.trim());
    for (final name in await staleRunDatabases(
      names,
      _alive,
      self: _processId,
    )) {
      // --if-exists: a run in another worktree can drop it at the same time.
      await _docker(['dropdb', '--if-exists', '--force', name]);
    }
    final database = _database = runDatabaseName(_processId);
    await _docker(['createdb', database]);
    // Both sockets stay open until both ports are known, so they differ.
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final admin = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = socket.port;
    adminPort = admin.port;
    await socket.close();
    await admin.close();
  }

  /// Starts the server and returns when `list` answers with the token.
  Future<void> start() async {
    if (deployed != null) {
      if (_deployedStopped) {
        await _ssh('docker compose start server');
        _deployedStopped = false;
      }
      return _waitForList();
    }
    if (_process != null) throw StateError('The server is already running.');
    final process = await Process.start(
      Platform.resolvedExecutable,
      ['run', 'bin/main.dart', '--mode', 'development', '--apply-migrations'],
      workingDirectory: p.join(root, 'packages', 'atode_server'),
      environment: localServerEnvironment(),
    );
    _process = process;
    for (final stream in [process.stdout, process.stderr]) {
      stream.transform(utf8.decoder).listen(_log.write);
    }
    return _waitForList();
  }

  /// The environment of the local server process. It holds the token, so
  /// never print it. [serverEnvironment] cannot change the database
  /// (GH37-AC2).
  Map<String, String> localServerEnvironment() => {
    'SERVERPOD_API_SERVER_PORT': '$port',
    'SERVERPOD_API_SERVER_PUBLIC_PORT': '$port',
    'SERVERPOD_WEB_SERVER_PORT': '$adminPort',
    'SERVERPOD_WEB_SERVER_PUBLIC_PORT': '$adminPort',
    'SERVERPOD_PASSWORD_atodeApiToken': token,
    // M8: the token becomes the "Migrated client" of this owner.
    'ATODE_OWNER_GITHUB_ID': '1',
    'ATODE_OWNER_GITHUB_LOGIN': 'atode-e2e-owner',
    ...serverEnvironment,
    'SERVERPOD_DATABASE_NAME': database,
  };

  Future<void> _waitForList() async {
    final deadline = DateTime.now().add(startTimeout);
    while (true) {
      final client = this.client();
      try {
        await client.link.list(null, 1);
        return;
      } on Object {
        if (DateTime.now().isAfter(deadline)) {
          // Never stop a deployed server here: it serves real clients.
          if (deployed == null) await stop();
          throw StateError(
            'The server did not answer in ${startTimeout.inSeconds} s:\n$log',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      } finally {
        client.close();
      }
    }
  }

  /// Stops the server process and waits for it to exit.
  Future<void> stop() async {
    if (deployed != null) {
      await _ssh('docker compose stop server');
      _deployedStopped = true;
      return;
    }
    final process = _process;
    if (process == null) return;
    _process = null;
    process.kill(ProcessSignal.sigterm);
    await process.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return process.exitCode;
      },
    );
  }

  /// Stops the server and drops [database], and no other database. For a deployed server, starts
  /// it again if a test stopped it, and deletes the links saved under
  /// [savedUnder], the root URL of the run's page server.
  Future<void> tearDown({String? savedUnder}) async {
    if (deployed != null) {
      // Delete first: psql runs in the Postgres container, so the cleanup
      // works even when the server does not start again.
      if (savedUnder != null) {
        final sql = deleteLinksUnder(savedUnder);
        await _ssh(
          'docker compose exec -T postgres psql --username atode '
          '--dbname atode --quiet --command "$sql"',
        );
      }
      if (_deployedStopped) await start();
      return;
    }
    await stop();
    final database = _database;
    // No name means that setUp did not run: there is nothing to drop.
    if (database == null) return;
    await _docker(['dropdb', '--if-exists', '--force', database]);
  }

  /// Runs [command] in the active release directory on the deployed VM.
  Future<void> _ssh(String command) async {
    final host = deployed!.sshHost;
    final result = await _run('ssh', [host, 'cd atode/current && $command']);
    if (result.exitCode != 0) {
      throw StateError('ssh $host "$command" failed:\n${result.stderr}');
    }
  }

  /// A client with the right token. Close it after use.
  Client client() => Client(url)..authKeyProvider = ApiTokenAuth(token);

  /// Every link url the server has, oldest first. A deployed server can
  /// hold more than one page, so this follows the cursor.
  Future<List<String>> serverUrls() async {
    final client = this.client();
    try {
      final urls = <String>[];
      String? cursor;
      while (true) {
        final page = await client.link.list(cursor, 500);
        urls.addAll([for (final link in page.links) link.url]);
        if (!page.hasMore) return urls;
        cursor = page.cursor;
      }
    } finally {
      client.close();
    }
  }

  /// Runs the SQL [command] in the database of this local run and returns
  /// the output of `psql`: one line a row, with `|` between the columns.
  /// A scenario uses it to move the time of a row, in place of a wait of
  /// days (GH54-AC43). Never give it a token: a failure prints [command].
  Future<String> sql(String command) async {
    if (deployed != null) {
      throw StateError('A scenario never changes a deployed database.');
    }
    final output = await _docker([
      'psql',
      '--dbname',
      database,
      '--tuples-only',
      '--no-align',
      '--quiet',
      '--set',
      'ON_ERROR_STOP=1',
      '--command',
      command,
    ]);
    return output.trim();
  }

  /// Runs a Postgres tool in [container] and returns its output.
  Future<String> _docker(List<String> command) async {
    final result = await _run('docker', [
      'exec',
      container,
      command.first,
      '--username',
      'postgres',
      ...command.skip(1),
    ]);
    if (result.exitCode != 0) {
      throw StateError(
        'docker exec $container ${command.join(' ')} failed. '
        'Run mise run server:db:up first.\n${result.stderr}',
      );
    }
    return '${result.stdout}';
  }
}
