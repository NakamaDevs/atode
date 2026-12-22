/// GH-34 end-to-end check: the compiled `atode` binary against a real local
/// Atode server (GH34-AC23), and the search time of GH34-AC14.
///
/// Every link is synthetic (`https://atode-e2e.example/...`). The server is
/// the local one of the harness, with a new database and a random token.
/// The check never runs against a deployed server: with
/// `ATODE_E2E_SERVER_URL` set, it is skipped.
///
/// On macOS the token goes to the real login Keychain, under a profile name
/// made for this run, and `atode logout` deletes it at the end. Only the
/// `atode` binary reads that entry. This test process never does: macOS
/// asks the person for the login password when another program reads an
/// entry, and that prompt blocks the test.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
final profile = 'e2e-$run';
final base = 'https://atode-e2e.example/cli/$run';

late Directory temp;
late String binary;

/// True when this system has a vault that the check can use. Without one,
/// the CLI gets the token from ATODE_TOKEN (GH34-AC7).
var hasVault = false;

typedef Result = ({int code, String out, String err, Duration time});

/// Runs the binary. Fails when its output holds the token.
Future<Result> atode(List<String> arguments, {String? input}) async {
  final environment = {
    for (final entry in Platform.environment.entries)
      if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
    'ATODE_HOME': p.join(temp.path, 'home'),
    'ATODE_PROFILE': profile,
    if (!hasVault) 'ATODE_TOKEN': server.token,
  };
  final watch = Stopwatch()..start();
  final process = await Process.start(
    binary,
    arguments,
    environment: environment,
    includeParentEnvironment: false,
  );
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  if (input != null) process.stdin.write(input);
  await process.stdin.close();
  final code = await process.exitCode;
  watch.stop();
  final result = (
    code: code,
    out: await out,
    err: await err,
    time: watch.elapsed,
  );
  expect(result.out, isNot(contains(server.token)));
  expect(result.err, isNot(contains(server.token)));
  return result;
}

/// Sends [states] with `update`, as another client would.
Future<void> otherClientUpdates(List<LinkState> states) async {
  final client = server.client();
  try {
    await ServerpodSyncBackend(client.link).pushStates(states);
  } finally {
    client.close();
  }
}

/// Every state the server has, by normalized url.
Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    client.close();
  }
}

Link synthetic(String path, String title, {int minute = 0}) => Link.capture(
  url: '$base/$path',
  title: title,
  savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: minute)),
  source: LinkSource.chromeExtension,
);

void main() {
  if (server.deployed != null) {
    test(
      'GH34-AC23: the CLI E2E',
      () {},
      skip: 'It runs against a local server only, never a deployed one.',
    );
    return;
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-cli-e2e-');
    // ATODE_E2E_CLI_BINARY names a binary that is built already, such as
    // the one of a release (GH50-AC7). Without it, the check compiles one.
    final given = Platform.environment['ATODE_E2E_CLI_BINARY'] ?? '';
    if (given.isNotEmpty) {
      expect(p.isAbsolute(given), isTrue, reason: 'Give an absolute path.');
      expect(File(given).existsSync(), isTrue, reason: 'No file at $given.');
      binary = given;
      print('binary: given by ATODE_E2E_CLI_BINARY');
    } else {
      binary = p.join(temp.path, 'atode');
      final compiled = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'exe',
        '--output',
        binary,
        p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
      ]);
      expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
    }
    if (Platform.isMacOS) {
      hasVault = true;
    } else {
      final probe = await Process.run('sh', [
        '-c',
        'command -v secret-tool >/dev/null && '
            'secret-tool lookup service dev.nakamadevs.atode.probe account x; '
            'test \$? -le 1',
      ]);
      hasVault =
          probe.exitCode == 0 &&
          Platform.environment.containsKey('DBUS_SESSION_BUS_ADDRESS');
    }
    await server.setUp();
    await server.start();
    print('atode: ${(await atode(['--version'])).out.trim()}');
    print('vault: ${hasVault ? 'of the system' : 'none; ATODE_TOKEN'}');
  });

  tearDownAll(() async {
    // The binary that stored the token deletes it, also after a failure.
    if (hasVault) await atode(['logout']);
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH34-AC23: login --token stores the token in the vault of the '
      'system, and in no file', () async {
    final refused = await atode([
      'login',
      '--token',
      '--server',
      server.url,
    ], input: hasVault ? 'atode_not-the-token-of-this-server-0000\n' : null);
    if (hasVault) {
      expect(refused.code, 2, reason: refused.err);
      expect(refused.err, 'The server refused the token.\n');
      // Nothing was stored: the CLI finds no token.
      expect((await atode(['whoami'])).code, 2);
    }

    final login = await atode([
      'login',
      '--token',
      '--server',
      server.url,
    ], input: '${server.token}\n');
    expect(login.code, 0, reason: login.err);
    expect(login.out, startsWith('Signed in on ${server.url}. '));
    print(login.out.trim());

    // No ATODE_TOKEN is set, and no file holds the token (see below), so
    // this answer proves that the token is in the vault.
    final who = await atode(['whoami', '--json']);
    expect(who.code, 0, reason: who.err);
    expect((jsonDecode(who.out) as Map)['serverUrl'], server.url);

    final folder = Directory(p.join(temp.path, 'home', profile));
    expect(folder.statSync().mode & 0x1ff, 0x1c0);
    for (final file in folder.listSync().whereType<File>()) {
      expect(file.statSync().mode & 0x1ff, 0x180, reason: file.path);
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains(server.token)),
        reason: file.path,
      );
    }
  });

  test('GH34-AC23: save stores two links and the server gets both', () async {
    final first = await atode(['save', '$base/a', '--title', 'Alpha page']);
    expect(first.code, 0, reason: first.err);
    expect(first.out, matches(RegExp(r'^Saved [0-9a-f]{8} and synced\.\n$')));
    final second = await atode(['save', '$base/b?utm_source=x', '--json']);
    expect(second.code, 0, reason: second.err);
    final document = jsonDecode(second.out) as Map;
    expect(document['schema'], 'atode.cli.v1');
    expect((document['sync'] as Map)['status'], 'synced');
    print(first.out.trim());

    final states = await serverStates();
    expect(states.keys, containsAll(['$base/a', '$base/b']));
    expect(states['$base/a']!.link.title, 'Alpha page');
    expect(states['$base/a']!.link.source, LinkSource.manual);
  });

  test('GH34-AC23: sync brings down a link of another client, and list '
      '--json is valid atode.cli.v1', () async {
    await otherClientUpdates([
      LinkState.created(synthetic('c', 'Gamma from the extension')),
    ]);
    final sync = await atode(['sync']);
    expect(sync.code, 0, reason: sync.err);
    expect(sync.out, matches(RegExp(r'^Synced: 0 sent, \d+ received\.\n$')));
    print(sync.out.trim());

    final list = await atode(['list', '--json']);
    expect(list.code, 0, reason: list.err);
    final document = jsonDecode(list.out) as Map;
    expect(document['schema'], 'atode.cli.v1');
    expect(document['command'], 'list');
    final links = (document['links'] as List).cast<Map<String, Object?>>();
    expect(links.map((link) => link['url']), [
      '$base/b?utm_source=x',
      '$base/a',
      '$base/c',
    ]);
    for (final link in links) {
      expect(link.keys, {
        'ref',
        'url',
        'normalizedUrl',
        'title',
        'savedAt',
        'readAt',
        'archivedAt',
        'favorite',
        'tags',
        'source',
        // GH41-AC17: always there, also when empty.
        'customAttributes',
      });
      expect(link['ref'], matches(RegExp(r'^[0-9a-f]{8}$')));
      expect(link['customAttributes'], <String, Object?>{});
    }
  });

  test('GH34-AC14: with 10,000 links in the local copy, search answers in '
      'under 200 ms', () async {
    // 10,000 synthetic links from "another client", in update calls of 100.
    await otherClientUpdates([
      for (var i = 0; i < 10000; i++)
        LinkState.created(
          synthetic(
            'bulk/$i',
            'Synthetic article $i about ${i.isEven ? 'dart' : 'postgres'}',
            minute: -1 - i,
          ),
        ),
    ]);
    final sync = await atode(['sync']);
    expect(sync.code, 0, reason: sync.err);
    expect(sync.out, 'Synced: 0 sent, 10000 received.\n');
    print('sync of 10,000 links: ${sync.time.inMilliseconds} ms');

    final times = <int>[];
    for (var i = 0; i < 5; i++) {
      final search = await atode([
        'search',
        'ARTICLE',
        'dart',
        '--limit',
        '20',
      ]);
      expect(search.code, 0, reason: search.err);
      expect(const LineSplitter().convert(search.out), hasLength(20));
      times.add(search.time.inMilliseconds);
    }
    times.sort();
    print('search of 10,003 links, 5 runs, ms: $times');
    // The median, with the start of the process: a first run can be slow
    // while the system loads the binary.
    expect(times[2], lessThan(200));
  });

  test('GH34-AC23: with the server stopped, search reads the local copy, '
      'and save keeps the link for later', () async {
    await server.stop();

    final search = await atode(['search', 'gamma', 'EXTENSION']);
    expect(search.code, 0, reason: search.err);
    expect(search.out, endsWith('  Gamma from the extension  $base/c\n'));
    expect(const LineSplitter().convert(search.out), hasLength(1));

    final save = await atode(['save', '$base/offline', '--title', 'Offline']);
    expect(save.code, 0, reason: save.err);
    expect(
      save.out,
      matches(
        RegExp(
          r'^Saved [0-9a-f]{8}; will sync later '
          r'\(could not reach the server\)\.\n$',
        ),
      ),
    );
    print(save.out.trim());
    final sync = await atode(['sync']);
    expect(sync.code, 3);
    expect(sync.err, 'Sync failed: could not reach the server.\n');

    await server.start();
  });

  test('GH34-AC23: read changes a link, and the server gets the change '
      'and the link that was saved offline', () async {
    final ref = linkRef(synthetic('a', ''));
    final read = await atode(['read', ref]);
    expect(read.code, 0, reason: read.err);
    expect(read.out, 'Marked read: $ref  Alpha page. Synced.\n');
    print(read.out.trim());

    final states = await serverStates();
    expect(states['$base/a']!.link.isRead, isTrue);
    expect(states['$base/offline']!.link.title, 'Offline');

    final missing = await atode(['read', 'ffffffff', '--json']);
    expect(missing.code, 4);
    expect((jsonDecode(missing.err) as Map)['code'], 'not_found');
  });

  test('GH34-AC23: logout removes the token from the vault and keeps the '
      'local copy', () async {
    final logout = await atode(['logout']);
    expect(logout.code, 0, reason: logout.err);
    print(logout.out.trim());
    if (hasVault) {
      final who = await atode(['whoami']);
      expect(who.code, 2);
      final sync = await atode(['sync']);
      expect(sync.code, 2);
    }
    final list = await atode(['list', '--limit', '1']);
    expect(list.code, 0);
    expect(list.out, contains('$base/offline'));
  });
}
