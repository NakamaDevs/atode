/// GH-29 end-to-end check: the compiled `atode` binary as a local MCP
/// server, a `dart_mcp` client on its standard input and output, a real
/// local Atode server, and the built Chrome extension (GH29-AC7,
/// GH29-AC10).
///
/// Every link is synthetic (`https://atode-e2e.example/...`). The server is
/// the local one of the harness, with a new database and a random token.
/// The check never runs against a deployed server: with
/// `ATODE_E2E_SERVER_URL` set, it is skipped.
///
/// On macOS the token goes to the real login Keychain, under a profile name
/// made for this run, and `atode logout` deletes it at the end. Only the
/// `atode` binary reads that entry, as in the GH-34 check.
@Timeout(Duration(minutes: 8))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart' show Key;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
final profile = 'e2e-mcp-$run';
final base = 'https://atode-e2e.example/mcp/$run';

late Directory temp;
late String binary;

/// True when this system has a vault that the check can use. Without one,
/// the binary gets the token from ATODE_TOKEN (GH34-AC7).
var hasVault = false;

Map<String, String> get environment => {
  for (final entry in Platform.environment.entries)
    if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
  'ATODE_HOME': p.join(temp.path, 'home'),
  // The MCP server must not use the profile of the terminal.
  'ATODE_PROFILE': 'not-the-mcp-profile',
  if (!hasVault) 'ATODE_TOKEN': server.token,
};

/// Runs one `atode` command to its end. Fails when its output holds the
/// token.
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
  expect(result.out, isNot(contains(server.token)));
  expect(result.err, isNot(contains(server.token)));
  return result;
}

/// The `atode mcp serve` process and the client on its streams.
late Process mcp;
late MCPClient client;
late ServerConnection connection;
late InitializedServer initialized;
final mcpErr = StringBuffer();

/// Every byte that the server wrote on standard output.
final mcpOut = StringBuffer();

Future<Map<String, Object?>> call(
  String name, [
  Map<String, Object?>? arguments,
]) async {
  final result = await connection.callTool(
    CallToolRequest(name: name, arguments: arguments),
  );
  final text = result.content
      .map((content) => (content as TextContent).text)
      .join('\n');
  expect(result.isError, isNot(true), reason: '$name: $text');
  return result.structuredContent!;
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

/// A TCP relay in front of the local server. When [silent], it takes a new
/// connection and never answers, as a server that hangs does.
final class Relay {
  late final ServerSocket _listener;
  final _open = <Socket>[];
  var silent = false;

  String get url => 'http://127.0.0.1:${_listener.port}/';

  Future<void> start(int targetPort) async {
    _listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _listener.listen((client) async {
      _open.add(client);
      if (silent) {
        client.listen((_) {}, onError: (_) {});
        return;
      }
      final target = await Socket.connect(
        InternetAddress.loopbackIPv4,
        targetPort,
      );
      _open.add(target);
      client.listen(target.add, onDone: target.destroy, onError: (_) {});
      target.listen(client.add, onDone: client.destroy, onError: (_) {});
    });
  }

  Future<void> stop() async {
    await _listener.close();
    for (final socket in _open) {
      socket.destroy();
    }
  }
}

void main() {
  if (server.deployed != null) {
    test(
      'GH29-AC10: the MCP E2E',
      () {},
      skip: 'It runs against a local server only, never a deployed one.',
    );
    return;
  }

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-mcp-e2e-');
    binary = p.join(temp.path, 'atode');
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '--output',
      binary,
      p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
    ]);
    expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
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
    await chrome.setUp();
    print('atode: ${(await atode(['--version'])).out.trim()}');
    print('vault: ${hasVault ? 'of the system' : 'none; ATODE_TOKEN'}');
  });

  tearDownAll(() async {
    // The binary that stored the token deletes it, also after a failure.
    if (hasVault) await atode(['logout', '--profile', profile]);
    await chrome.tearDown();
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  test('GH29-AC8: before the sign-in, the server starts and a tool says '
      'how to sign in', () async {
    if (!hasVault) {
      markTestSkipped('ATODE_TOKEN signs every profile in on this system.');
      return;
    }
    final process = await Process.start(
      binary,
      ['mcp', 'serve', '--profile', profile],
      environment: environment,
      includeParentEnvironment: false,
    );
    final local = MCPClient(Implementation(name: 'atode-e2e', version: '0'));
    final link = local.connectServer(
      stdioChannel(input: process.stdout, output: process.stdin),
    );
    await link.initializeAcrossVersions(
      MCPServerInitialization(
        protocolVersion: ProtocolVersion.v2025_11_25,
        clientCapabilities: local.capabilities,
        clientInfo: local.implementation,
      ),
    );
    final result = await link.callTool(
      CallToolRequest(name: 'save_link', arguments: {'url': '$base/early'}),
    );
    expect(result.isError, isTrue);
    final text = (result.content.single as TextContent).text;
    expect(
      text,
      'Atode is not signed in. Run "atode login --profile $profile" '
      'in a terminal, then try again.',
    );
    print('tool error before the sign-in: $text');
    await local.shutdown();
    expect(await process.exitCode.timeout(const Duration(seconds: 10)), 0);
    expect(await serverStates(), isEmpty);
  });

  test('GH29-AC7: with a signed-in profile, atode mcp serve answers a '
      'dart_mcp client on stdio', () async {
    final login = await atode([
      'login',
      '--token',
      '--profile',
      profile,
      '--server',
      server.url,
    ], input: '${server.token}\n');
    expect(login.code, 0, reason: login.err);

    mcp = await Process.start(
      binary,
      ['mcp', 'serve', '--profile', profile],
      environment: environment,
      includeParentEnvironment: false,
    );
    mcp.stderr.transform(utf8.decoder).listen(mcpErr.write);
    client = MCPClient(Implementation(name: 'atode-e2e', version: '0'));
    connection = client.connectServer(
      stdioChannel(
        input: mcp.stdout.map((bytes) {
          mcpOut.write(utf8.decode(bytes));
          return bytes;
        }),
        output: mcp.stdin,
      ),
    );
    initialized = await connection.initializeAcrossVersions(
      MCPServerInitialization(
        protocolVersion: ProtocolVersion.v2025_11_25,
        clientCapabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    expect(initialized.serverInfo!.name, 'atode');
    print(
      'server: ${initialized.serverInfo!.name} '
      '${initialized.serverInfo!.version}, MCP revision '
      '${initialized.protocolVersion.versionString}',
    );
    final tools = (await connection.listTools(ListToolsRequest())).tools;
    expect(tools.map((tool) => tool.name), [
      'save_link',
      'search_links',
      'list_links',
      'get_link',
      'set_link_state',
    ]);
    print('tools: ${tools.map((tool) => tool.name).join(', ')}');
  });

  test('GH29-AC10: search_links finds a link that another client '
      'saved', () async {
    final api = server.client();
    try {
      await ServerpodSyncBackend(api.link).pushStates([
        LinkState.created(
          Link.capture(
            url: '$base/from-extension',
            title: 'Gamma from another client',
            savedAt: DateTime.utc(2026, 12, 1),
            source: LinkSource.chromeExtension,
          ),
        ),
      ]);
    } finally {
      api.close();
    }
    final found = await call('search_links', {'query': 'gamma CLIENT'});
    final links = (found['links'] as List).cast<Map<String, Object?>>();
    expect(links.map((link) => link['url']), ['$base/from-extension']);
    expect(links.single['source'], 'chromeExtension');
    print(
      'search_links "gamma CLIENT": ${links.single['ref']} '
      '${links.single['title']}',
    );
  });

  test('GH29-AC10: save_link saves a link, the server has it, and the '
      'extension shows it', () async {
    final saved = await call('save_link', {
      'url': '$base/saved-by-mcp?utm_source=assistant',
      'title': 'Saved by an assistant',
    });
    expect(saved['created'], isTrue);
    expect(saved['sync'], 'synced');
    final link = saved['link']! as Map;
    expect(link['normalizedUrl'], '$base/saved-by-mcp');
    expect(link['ref'], matches(RegExp(r'^[0-9a-f]{8}$')));
    print('save_link: ${link['ref']} created, sync ${saved['sync']}');

    final states = await serverStates();
    expect(states['$base/saved-by-mcp']!.link.title, 'Saved by an assistant');
    expect(states['$base/saved-by-mcp']!.link.source, LinkSource.manual);

    // The extension connects to the same server with the same account.
    final options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    await options.bringToFront();
    await ExtensionHarness.openTokenSection(options);
    for (final (selector, value) in [
      ('[data-test="server-url"]', server.url),
      ('[data-test="token"]', server.token),
    ]) {
      await options.click(selector, clickCount: 3);
      await options.keyboard.press(Key.backspace);
      await options.type(selector, value);
    }
    await options.click('[data-action="save"]');
    await ExtensionHarness.eventually(
      () async =>
          (await options.evaluate<String?>(
            '() => document.querySelector(\'[data-test="notice"]\')'
            '?.textContent ?? null',
          ))?.contains('Connected.') ??
          false,
      reason: 'The options page never said "Connected."',
    );
    await options.close();
    final popup = await chrome.openPopup();
    await popup.bringToFront();
    await popup.waitForSelector(
      '[data-test="link-row"][data-url="$base/saved-by-mcp?utm_source=assistant"]',
    );
    final row = await popup.evaluate<String>(
      '(url) => document.querySelector('
      '`[data-test="link-row"][data-url="\${url}"]`).textContent',
      args: ['$base/saved-by-mcp?utm_source=assistant'],
    );
    expect(row, contains('Saved by an assistant'));
    print('the extension popup shows: Saved by an assistant');
    await popup.close();
  });

  test('GH29-AC10: set_link_state marks the link read, and the server '
      'gets the change', () async {
    final listed = await call('list_links', {'state': 'unread'});
    expect((listed['links'] as List), hasLength(2));
    final changed = await call('set_link_state', {
      'ref_or_url': '$base/saved-by-mcp',
      'state': 'read',
    });
    expect((changed['link']! as Map)['state'], 'read');
    expect(changed['sync'], 'synced');
    expect((await serverStates())['$base/saved-by-mcp']!.link.isRead, isTrue);
    final got = await call('get_link', {
      'ref_or_url': (changed['link']! as Map)['ref'],
    });
    expect((got['link']! as Map)['readAt'], isNotNull);
    print('set_link_state read: sync ${changed['sync']}');
  });

  test('GH29-AC7: the server stops with 0 when the client closes, wrote '
      'only the protocol on standard output, and no token anywhere', () async {
    await client.shutdown();
    expect(await mcp.exitCode.timeout(const Duration(seconds: 10)), 0);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    for (final line in const LineSplitter().convert('$mcpOut')) {
      expect((jsonDecode(line) as Map)['jsonrpc'], '2.0', reason: line);
    }
    expect('$mcpErr', 'atode mcp: serving the profile "$profile".\n');
    expect('$mcpOut', isNot(contains(server.token)));
    print('standard error of the server: ${'$mcpErr'.trim()}');

    final folder = Directory(p.join(temp.path, 'home', profile));
    for (final file in folder.listSync().whereType<File>()) {
      expect(file.statSync().mode & 0x1ff, 0x180, reason: file.path);
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains(server.token)),
        reason: file.path,
      );
    }
    expect(
      Directory(p.join(temp.path, 'home', 'not-the-mcp-profile')).existsSync(),
      isFalse,
    );
  });

  test('GH29-AC7: the server stops within 5 seconds when the client closes '
      'while a sync waits for a server that does not answer', () async {
    final relay = Relay();
    await relay.start(Uri.parse(server.url).port);
    final slow = '$profile-s';
    addTearDown(() async {
      if (hasVault) await atode(['logout', '--profile', slow]);
      await relay.stop();
    });
    final login = await atode([
      'login',
      '--token',
      '--profile',
      slow,
      '--server',
      relay.url,
    ], input: '${server.token}\n');
    expect(login.code, 0, reason: login.err);

    final process = await Process.start(
      binary,
      ['mcp', 'serve', '--profile', slow],
      environment: environment,
      includeParentEnvironment: false,
    );
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    unawaited(process.stderr.drain<void>());
    void send(Map<String, Object?> message) =>
        process.stdin.writeln(jsonEncode({'jsonrpc': '2.0', ...message}));
    send({
      'id': 1,
      'method': 'initialize',
      'params': {
        'protocolVersion': '2025-11-25',
        'capabilities': <String, Object?>{},
        'clientInfo': {'name': 'atode-e2e', 'version': '0'},
      },
    });
    expect(await lines.moveNext(), isTrue);
    send({'method': 'notifications/initialized'});

    relay.silent = true;
    send({
      'id': 2,
      'method': 'tools/call',
      'params': {
        'name': 'save_link',
        'arguments': {'url': '$base/while-the-server-hangs'},
      },
    });
    // The save is local and fast; its sync now waits for the relay.
    await Future<void>.delayed(const Duration(seconds: 2));
    final watch = Stopwatch()..start();
    await process.stdin.close();
    expect(await process.exitCode.timeout(const Duration(seconds: 5)), 0);
    print('exit after ${watch.elapsedMilliseconds} ms with a sync in flight');

    // The link is in the local copy, for the next sync.
    final list = await atode(['list', '--profile', slow]);
    expect(list.out, contains('$base/while-the-server-hangs'));
  });
}
