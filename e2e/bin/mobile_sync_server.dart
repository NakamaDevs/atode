/// Runs a local Atode server for the mobile sync E2E (GH20-AC7).
///
/// `scripts/mobile_sync_e2e.py` starts it with the path of a token file.
/// It always runs a local server: a new database and a random token, never
/// the deployed server. It writes the token to that file with mode 0600,
/// and prints only the URL. Then it reads one command a line on stdin and
/// answers one line on stdout:
///
/// - `save <url> <title>`: saves a link as another client, answers `ok`.
/// - `has <url>`: answers `yes` when the server has the link, else `no`.
/// - `archived <base> <count> <title>`: saves `<count>` archived links
///   `<base>/1` to `<base>/<count>`, titled `<title> 1` and up, as another
///   client, answers `ok` (GH69-AC17).
/// - `tombstones <base>`: answers the number of deleted links under
///   `<base>/` (GH69-AC17).
///
/// At the end of stdin, or on SIGINT or SIGTERM, it stops the server and
/// drops the database.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('usage: mobile_sync_server.dart <token-file>');
    exitCode = 64;
    return;
  }
  // It runs from the repository root, as the mise task does.
  final root = Directory.current.path;
  if (!Directory(p.join(root, 'packages', 'atode_server')).existsSync()) {
    stderr.writeln('Run it from the repository root.');
    exitCode = 64;
    return;
  }
  // An empty environment: the harness then never picks the deployed server.
  final server = AtodeServerHarness(root, environment: const {});
  var stopped = false;
  Future<void> stop() async {
    if (stopped) return;
    stopped = true;
    await server.tearDown();
  }

  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) async {
      await stop();
      exit(1);
    });
  }
  try {
    await server.setUp();
    await server.start();
    final file = File(arguments.single);
    file.writeAsStringSync('');
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', file.path]);
    }
    file.writeAsStringSync(server.token);
    stdout.writeln(jsonEncode({'url': server.url, 'port': server.port}));
    await for (final line
        in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
      final parts = line.split(' ');
      stdout.writeln(switch (parts.first) {
        'save' when parts.length >= 3 => await _save(
          server,
          parts[1],
          parts.skip(2).join(' '),
        ),
        'has' when parts.length == 2 =>
          (await server.serverUrls()).contains(parts[1]) ? 'yes' : 'no',
        'archived' when parts.length >= 4 && int.tryParse(parts[2]) != null =>
          await _saveArchived(
            server,
            parts[1],
            int.parse(parts[2]),
            parts.skip(3).join(' '),
          ),
        'tombstones' when parts.length == 2 =>
          '${await _tombstones(server, parts[1])}',
        _ => 'error: unknown command',
      });
    }
  } finally {
    await stop();
  }
  // The signal listeners keep the program alive: end it here.
  exit(exitCode);
}

Future<String> _save(
  AtodeServerHarness server,
  String url,
  String title,
) async {
  final client = server.client();
  try {
    await client.link.save([
      LinkData(
        url: url,
        normalizedUrl: normalizeUrl(url),
        title: title,
        savedAt: DateTime.now().toUtc(),
        tags: [],
        favorite: false,
        source: LinkSource.manual.name,
      ),
    ]);
    return 'ok';
  } finally {
    client.close();
  }
}

Future<String> _saveArchived(
  AtodeServerHarness server,
  String base,
  int count,
  String title,
) async {
  final client = server.client();
  try {
    final savedAt = DateTime.now().toUtc();
    await client.link.save([
      for (var i = 1; i <= count; i++)
        LinkData(
          url: '$base/$i',
          normalizedUrl: normalizeUrl('$base/$i'),
          title: '$title $i',
          savedAt: savedAt.subtract(Duration(minutes: i)),
          tags: [],
          favorite: false,
          archivedAt: savedAt,
          source: LinkSource.manual.name,
        ),
    ]);
    return 'ok';
  } finally {
    client.close();
  }
}

Future<int> _tombstones(AtodeServerHarness server, String base) async {
  final client = server.client();
  try {
    final deleted = <String>{};
    String? cursor;
    var more = true;
    while (more) {
      final changes = await client.link.changes(
        cursor,
        500,
        build: 'e2e/1.0.0',
      );
      for (final state in changes.states) {
        if (state.deletedAt != null && state.link.url.startsWith('$base/')) {
          deleted.add(state.link.url);
        }
      }
      cursor = changes.cursor;
      more = changes.hasMore;
    }
    return deleted.length;
  } finally {
    client.close();
  }
}
