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
/// With `github` as the second argument, a stub GitHub runs too, and the JSON
/// line has its port as `stubPort` (GH22-AC16). The public host is then
/// `127.0.0.1`: Android takes an IP address as the host of an App Link, but
/// not `localhost`. These commands work, each with a web session of the
/// synthetic owner:
///
/// - `devices`: answers the labels of the device list as JSON.
/// - `revoke <label>`: revokes the device with that label, answers `ok`.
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
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  final withGitHub = arguments.length == 2 && arguments.last == 'github';
  if (arguments.length != 1 && !withGitHub) {
    stderr.writeln('usage: mobile_sync_server.dart <token-file> [github]');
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
  final github = withGitHub ? await StubGitHub.start() : null;
  final server = AtodeServerHarness(
    root,
    environment: const {},
    serverEnvironment: {
      ...?github?.serverEnvironment,
      if (github != null) ...{
        'ATODE_ALLOWED_GITHUB_IDS': '1',
        'SERVERPOD_API_SERVER_PUBLIC_HOST': _signInHost,
      },
    },
  );
  var stopped = false;
  Future<void> stop() async {
    if (stopped) return;
    stopped = true;
    await server.tearDown();
    await github?.close();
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
    final file = File(arguments.first);
    file.writeAsStringSync('');
    if (!Platform.isWindows) {
      await Process.run('chmod', ['600', file.path]);
    }
    file.writeAsStringSync(server.token);
    stdout.writeln(
      jsonEncode({
        'url': github == null ? server.url : '${_publicUrl(server)}',
        'port': server.port,
        if (github != null) 'stubPort': Uri.parse(github.url).port,
      }),
    );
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
        'devices' when github != null => jsonEncode([
          for (final device in await _devices(server)) device['label'],
        ]),
        'revoke' when github != null && parts.length >= 2 => await _revoke(
          server,
          parts.skip(1).join(' '),
        ),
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

const _signInHost = '127.0.0.1';

/// The public URL of the server with the stub GitHub.
Uri _publicUrl(AtodeServerHarness server) =>
    Uri.parse(server.url).replace(host: _signInHost);

/// The value of a new web session: the GitHub sign-in of the web app, with
/// the redirects followed by hand to keep the cookies. Never print it.
Future<String> _webSession(HttpClient http, AtodeServerHarness server) async {
  final cookies = <String, String>{};
  var next = _publicUrl(server).resolve('auth/github/start');
  for (var hop = 0; hop < 5; hop++) {
    final request = await http.getUrl(next);
    request.followRedirects = false;
    // The cookies of the server never go to the stub GitHub.
    if (next.port == server.port) {
      request.cookies.addAll([
        for (final MapEntry(:key, :value) in cookies.entries)
          Cookie(key, value),
      ]);
    }
    final response = await request.close();
    await response.drain<void>();
    for (final cookie in response.cookies) {
      cookies[cookie.name] = cookie.value;
    }
    final session = cookies['atode_session'];
    if (session != null && session.isNotEmpty) return session;
    final location = response.headers.value(HttpHeaders.locationHeader);
    if (location == null) break;
    next = next.resolve(location);
  }
  throw StateError('The web sign-in gave no session.');
}

/// Calls the account endpoint as the web app does.
Future<String> _account(
  AtodeServerHarness server,
  Map<String, Object?> body,
) async {
  final http = HttpClient();
  try {
    final session = await _webSession(http, server);
    final root = _publicUrl(server);
    final request = await http.postUrl(root.resolve('account'));
    request.headers
      ..contentType = ContentType.json
      ..set('origin', root.origin)
      ..set('cookie', 'atode_session=$session');
    request.write(jsonEncode(body));
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    if (response.statusCode != HttpStatus.ok) {
      throw StateError('/account answered ${response.statusCode}.');
    }
    return text;
  } finally {
    http.close(force: true);
  }
}

/// The devices of the account, as the web app lists them.
Future<List<Map<String, Object?>>> _devices(
  AtodeServerHarness server,
) async => [
  for (final device
      in jsonDecode(await _account(server, {'method': 'listClients'})) as List)
    (device as Map).cast<String, Object?>(),
];

Future<String> _revoke(AtodeServerHarness server, String label) async {
  final ids = [
    for (final device in await _devices(server))
      if (device['label'] == label) device['id'],
  ];
  if (ids.length != 1) return 'error: ${ids.length} devices have that label';
  await _account(server, {'method': 'revokeClient', 'clientId': ids.single});
  return 'ok';
}
