/// Runs the real Atode Serverpod server for the M5 E2E.
///
/// The server runs as its own process (`dart run bin/main.dart`), in the
/// development run mode, on a free port, against a fresh `atode_e2e`
/// database in the local `atode-postgres` container. Each run gets a random
/// token. `mise run server:db:up` must run first; `scripts/e2e.sh` does it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:path/path.dart' as p;

final class AtodeServerHarness {
  AtodeServerHarness(this.root);

  /// The repository root.
  final String root;

  static const container = 'atode-postgres';
  static const database = 'atode_e2e';

  /// A random token of 64 hex characters, new for each harness.
  final String token = [
    for (var i = 0; i < 32; i++)
      Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  late final int port;
  Process? _process;
  final _log = StringBuffer();

  /// The server URL as the options page takes it.
  String get url => 'http://localhost:$port/';

  /// The server output so far, for a failure message.
  String get log => '$_log';

  /// Drops and creates [database], and picks a free port.
  Future<void> setUp() async {
    await _docker(['dropdb', '--if-exists', '--force', database]);
    await _docker(['createdb', database]);
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = socket.port;
    await socket.close();
  }

  /// Starts the server and returns when `list` answers with the token.
  Future<void> start() async {
    if (_process != null) throw StateError('The server is already running.');
    final process = await Process.start(
      Platform.resolvedExecutable,
      ['run', 'bin/main.dart', '--mode', 'development', '--apply-migrations'],
      workingDirectory: p.join(root, 'packages', 'atode_server'),
      environment: {
        'SERVERPOD_DATABASE_NAME': database,
        'SERVERPOD_API_SERVER_PORT': '$port',
        'SERVERPOD_API_SERVER_PUBLIC_PORT': '$port',
        'SERVERPOD_PASSWORD_atodeApiToken': token,
      },
    );
    _process = process;
    for (final stream in [process.stdout, process.stderr]) {
      stream.transform(utf8.decoder).listen(_log.write);
    }
    final deadline = DateTime.now().add(const Duration(minutes: 2));
    while (true) {
      final client = this.client();
      try {
        await client.link.list(null, 1);
        return;
      } on Object {
        if (DateTime.now().isAfter(deadline)) {
          await stop();
          throw StateError('The server did not start in 2 minutes:\n$log');
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      } finally {
        client.close();
      }
    }
  }

  /// Stops the server process and waits for it to exit.
  Future<void> stop() async {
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

  /// Stops the server and drops [database].
  Future<void> tearDown() async {
    await stop();
    await _docker(['dropdb', '--if-exists', '--force', database]);
  }

  /// A client with the right token. Close it after use.
  Client client() => Client(url)..authKeyProvider = ApiTokenAuth(token);

  /// Every link url the server has, oldest first.
  Future<List<String>> serverUrls() async {
    final client = this.client();
    try {
      final page = await client.link.list(null, 500);
      return [for (final link in page.links) link.url];
    } finally {
      client.close();
    }
  }

  Future<void> _docker(List<String> command) async {
    final result = await Process.run('docker', [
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
  }
}
