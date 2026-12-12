/// GH-30 end-to-end check (GH30-AC15) on macOS: the desktop app against a
/// real local Atode server, then the `atode` binary that the release build
/// bundles, as the local MCP server.
///
/// It runs only from `mise run desktop:e2e`, which builds the app first
/// and sets ATODE_E2E_DESKTOP=1. `mise run e2e` skips it: it needs the
/// Flutter pin and a macOS build.
///
/// 1. `flutter test integration_test -d macos` drives the app: it signs in
///    with a token of the local server, saves three synthetic links, marks
///    one read, archives one, syncs, turns the MCP switch off, and signs out.
/// 2. The server has the three links in their new state.
/// 3. The bundled `atode mcp serve` of the run's MCP profile exits with
///    `mcp_off`. After the switch is on again, a `dart_mcp` client finds a
///    link of the app with `search_links`.
///
/// Every link is synthetic (`https://atode-e2e.example/desktop/...`). The
/// tokens are random tokens of a throwaway database, and the app and the
/// binary keep them in the login Keychain under profile names of this run.
/// Both sign out at the end.
@Timeout(Duration(minutes: 20))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart' show FileStorageArea, ProfileSettings;
import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:crypto/crypto.dart';
import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
final appProfile = 'e2e-desktop-$run';
final mcpProfile = 'e2e-desktop-mcp-$run';
final base = 'https://atode-e2e.example/desktop/$run';
final binary = p.join(
  root,
  'apps/desktop/build/macos/Build/Products/Release/Atode.app',
  'Contents/Resources/bin/atode',
);

late Directory temp;
String get home => p.join(temp.path, 'home');

Map<String, String> get environment => {
  for (final entry in Platform.environment.entries)
    if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
  'ATODE_HOME': home,
};

/// Every line that a check printed, so a token in any of them fails it.
final seen = <String>[];
final tokens = <String>[];

void say(String text) {
  for (final token in tokens) {
    expect(text, isNot(contains(token)));
  }
  seen.add(text);
  print(text);
}

Future<({int code, String out, String err})> atode(
  List<String> arguments, {
  String? input,
}) async {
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
  final result = (code: await process.exitCode, out: await out, err: await err);
  for (final token in tokens) {
    expect(result.out, isNot(contains(token)));
    expect(result.err, isNot(contains(token)));
  }
  return result;
}

String _random43() => base64Url
    .encode([for (var i = 0; i < 32; i++) Random.secure().nextInt(256)])
    .replaceAll('=', '');

/// A second device of the owner's account with a new token, as the web app
/// makes one: the app trades the harness token, so the MCP profile needs
/// its own. The database gets only the hash.
Future<String> newDeviceToken(String label) async {
  final token = 'atode_${_random43()}';
  final hash = sha256.convert(utf8.encode(token)).toString();
  final id = await server.sql(
    'WITH c AS (INSERT INTO client (id, "accountId", label, "createdAt") '
    "SELECT gen_random_uuid(), id, '$label', now() FROM account "
    'WHERE "githubUserId" = 1 RETURNING id), '
    't AS (INSERT INTO api_token ("tokenHash", "clientId", "createdAt") '
    "SELECT '$hash', id, now() FROM c) "
    'SELECT id FROM c',
  );
  expect(id, hasLength(36), reason: 'no client id: $id');
  return token;
}

Future<Map<String, LinkState>> serverStates() async {
  final api = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(api.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    api.close();
  }
}

void main() {
  if (Platform.environment['ATODE_E2E_DESKTOP'] != '1' ||
      Platform.environment['ATODE_E2E_SERVER_URL'] != null) {
    test(
      'GH30-AC15',
      () {},
      skip:
          'Runs from mise run desktop:e2e only, never against a deployed '
          'server.',
    );
    return;
  }

  setUpAll(() async {
    expect(Platform.isMacOS, isTrue, reason: 'the check is for macOS');
    expect(
      File(binary).existsSync(),
      isTrue,
      reason: 'run mise run desktop:package:macos first',
    );
    temp = Directory.systemTemp.createTempSync('atode-desktop-e2e-');
    await server.setUp();
    await server.start();
    tokens.add(server.token);
    say('bundled binary: ${(await atode(['--version'])).out.trim()}');
  });

  tearDownAll(() async {
    // The binary that stored its token deletes it, also after a failure.
    await atode(['logout', '--profile', mcpProfile]);
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH30-AC15 the app signs in, saves, changes, and syncs links on '
      'the local server', () async {
    final tokenFile = File(p.join(temp.path, 'token'));
    tokenFile.writeAsStringSync(server.token);
    await Process.run('chmod', ['600', tokenFile.path]);
    final shots = p.join(root, 'build', 'evidence', 'desktop');
    // The debug build of the test has no bundled binary. A copy of the
    // release one in the temporary folder also keeps the home folder out
    // of the screenshots.
    final copy = p.join(temp.path, 'bin', 'atode');
    Directory(p.dirname(copy)).createSync();
    File(binary).copySync(copy);
    await Process.run('chmod', ['755', copy]);
    final process = await Process.start(
      'mise',
      [
        'exec',
        '--',
        'flutter',
        'test',
        '--suppress-analytics',
        'integration_test/desktop_e2e_test.dart',
        '-d',
        'macos',
        '--dart-define=ATODE_E2E_SERVER=${server.url}',
        '--dart-define=ATODE_E2E_TOKEN_FILE=${tokenFile.path}',
        '--dart-define=ATODE_E2E_HOME=$home',
        '--dart-define=ATODE_E2E_PROFILE=$appProfile',
        '--dart-define=ATODE_E2E_MCP_PROFILE=$mcpProfile',
        '--dart-define=ATODE_E2E_BASE=$base',
        '--dart-define=ATODE_E2E_SHOTS=$shots',
        '--dart-define=ATODE_E2E_BINARY=$copy',
      ],
      workingDirectory: p.join(root, 'apps', 'desktop'),
      environment: {'FLUTTER_SUPPRESS_ANALYTICS': 'true'},
    );
    final output = StringBuffer();
    await Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream.transform(utf8.decoder).transform(const LineSplitter()).forEach((
          line,
        ) {
          output.writeln(line);
          if (RegExp(r'^(signed|saved|sync|marked|MCP|screenshot|\d\d:\d\d \+)')
              .hasMatch(line.trim())) {
            say('  app: ${line.trim()}');
          }
        }),
    ]);
    final code = await process.exitCode;
    expect(code, 0, reason: '$output');
    tokenFile.deleteSync();

    final states = await serverStates();
    final mine = {
      for (final entry in states.entries)
        if (entry.key.startsWith(base)) entry.key: entry.value.link,
    };
    expect(mine.keys.toSet(), {
      '$base/dart-desktop',
      '$base/flutter-linux',
      '$base/offline-first',
    });
    expect(mine['$base/dart-desktop']!.isRead, isTrue);
    expect(mine['$base/offline-first']!.isArchived, isTrue);
    expect(mine['$base/flutter-linux']!.isRead, isFalse);
    for (final link in mine.values) {
      say(
        'server has ${link.url} read=${link.isRead} '
        'archived=${link.isArchived} source=${link.source.name}',
      );
    }
  });

  test('GH30-AC14 with the switch off, the bundled atode mcp serve exits '
      'with mcp_off', () async {
    final token = await newDeviceToken('MCP server (e2e)');
    tokens.add(token);
    final login = await atode([
      'login',
      '--token',
      '--profile',
      mcpProfile,
      '--server',
      server.url,
    ], input: '$token\n');
    expect(login.code, 0, reason: login.err);
    say('bundled atode login --profile $mcpProfile: exit ${login.code}');

    final off = await atode([
      'mcp',
      'serve',
      '--profile',
      mcpProfile,
      '--json',
    ]);
    expect(off.code, 1);
    expect(jsonDecode(off.err)['code'], 'mcp_off');
    say(
      'atode mcp serve with the switch off: exit ${off.code}, '
      '${jsonDecode(off.err)['code']}',
    );
  });

  test('GH30-AC15 with the switch on, the bundled MCP server finds a link '
      'that the app saved', () async {
    final settings = ProfileSettings(
      FileStorageArea(Directory(p.join(home, mcpProfile))),
    );
    await settings.setMcpEnabled(true);
    final mcp = await Process.start(
      binary,
      ['mcp', 'serve', '--profile', mcpProfile],
      environment: environment,
      includeParentEnvironment: false,
    );
    final errors = StringBuffer();
    mcp.stderr.transform(utf8.decoder).listen(errors.write);
    final client = MCPClient(Implementation(name: 'atode-e2e', version: '0'));
    final connection = client.connectServer(
      stdioChannel(input: mcp.stdout, output: mcp.stdin),
    );
    try {
      await connection.initializeAcrossVersions(
        MCPServerInitialization(
          protocolVersion: ProtocolVersion.v2025_11_25,
          clientCapabilities: client.capabilities,
          clientInfo: client.implementation,
        ),
      );
      final result = await connection.callTool(
        CallToolRequest(
          name: 'search_links',
          arguments: {'query': 'flutter-linux $run'},
        ),
      );
      expect(result.isError, isNot(true), reason: '$errors');
      final links = (result.structuredContent!['links'] as List)
          .cast<Map<String, Object?>>();
      expect(links.map((link) => link['url']), ['$base/flutter-linux']);
      say(
        'search_links "flutter-linux $run": ${links.single['ref']} '
        '${links.single['url']}',
      );
    } finally {
      await client.shutdown();
      await mcp.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          mcp.kill();
          return -1;
        },
      );
    }
  });
}
