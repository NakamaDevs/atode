import 'dart:async';
import 'dart:convert';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_mcp/atode_mcp.dart' show atodeMcpVersion;
import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:test/test.dart';

import '../cli/harness.dart';

void main() {
  late Harness h;
  late StringBuffer out;
  late StringBuffer err;

  setUp(() {
    h = Harness();
    out = StringBuffer();
    err = StringBuffer();
  });

  /// Starts `atode <arguments>` with byte streams in memory, as the binary
  /// does with standard input and output.
  ({
    Future<int> code,
    StreamController<List<int>> input,
    Stream<List<int>> output,
  })
  start(List<String> arguments) {
    final input = StreamController<List<int>>();
    final output = StreamController<List<int>>();
    final code = runAtode(
      arguments,
      io: CliIo(
        out: out,
        err: err,
        readSecret: (prompt) async => null,
        environment: h.environment,
        input: input.stream,
        output: output.sink,
        clock: () => h.now,
      ),
      services: h.service,
    );
    return (code: code, input: input, output: output.stream);
  }

  Future<void> signIn(String profile) async {
    expect(
      await h.run(['login', '--token', '--profile', profile]),
      0,
      reason: '${h.err}',
    );
  }

  Future<ServerConnection> connect(
    StreamController<List<int>> input,
    Stream<List<int>> output,
  ) async {
    final client = MCPClient(Implementation(name: 'test', version: '0'));
    final connection = client.connectServer(
      stdioChannel(input: output, output: input.sink),
    );
    await connection.initializeAcrossVersions(
      MCPServerInitialization(
        protocolVersion: ProtocolVersion.v2025_11_25,
        clientCapabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    return connection;
  }

  String textOf(CallToolResult result) =>
      result.content.map((content) => (content as TextContent).text).join();

  test('GH29-AC7: atode mcp serve answers on its input and output, uses '
      'the profile mcp, and stops with 0 when the client closes', () async {
    await signIn('mcp');
    // The profile of the terminal is not the profile of the MCP server.
    h.environment['ATODE_PROFILE'] = 'default';
    final run = start(['mcp', 'serve']);
    final connection = await connect(run.input, run.output);

    final tools = (await connection.listTools(ListToolsRequest())).tools;
    expect(tools, hasLength(5));
    final saved = await connection.callTool(
      CallToolRequest(
        name: 'save_link',
        arguments: {'url': 'https://atode-test.example/a', 'title': 'Alpha'},
      ),
    );
    expect(saved.isError, isNot(true), reason: textOf(saved));
    expect(saved.structuredContent!['sync'], 'synced');
    expect(h.server.states.keys, ['https://atode-test.example/a']);
    expect(h.areas.keys, contains('mcp'));
    expect(h.area('default').values, isEmpty);

    await run.input.close();
    expect(await run.code.timeout(const Duration(seconds: 5)), 0);
    // Standard output is the protocol only. Notes go to standard error.
    expect('$out', isEmpty);
    expect('$err', 'atode mcp: serving the profile "mcp".\n');
    expect('$err', isNot(contains(token)));
  });

  test(
    'GH29-AC7: the server gives its name and the version of the MCP server',
    () async {
      final run = start(['mcp', 'serve']);
      final lines = run.output
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      run.input.add(
        utf8.encode(
          '${jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'initialize',
            'params': {
              'protocolVersion': '2025-11-25',
              'capabilities': <String, Object?>{},
              'clientInfo': {'name': 'test', 'version': '0'},
            },
          })}\n',
        ),
      );
      final answer = jsonDecode(await lines.first) as Map;
      expect(((answer['result'] as Map)['serverInfo'] as Map), {
        'name': 'atode',
        'version': atodeMcpVersion,
      });
      await run.input.close();
      expect(await run.code, 0);
    },
  );

  test('GH29-AC7: --profile names another profile', () async {
    await signIn('work');
    final run = start(['mcp', 'serve', '--profile', 'work']);
    final connection = await connect(run.input, run.output);
    final listed = await connection.callTool(
      CallToolRequest(name: 'list_links'),
    );
    expect(listed.isError, isNot(true), reason: textOf(listed));
    await run.input.close();
    expect(await run.code, 0);
    expect('$err', 'atode mcp: serving the profile "work".\n');
  });

  test('GH29-AC8: with no token the server still starts, and each tool '
      'says how to sign in', () async {
    final run = start(['mcp', 'serve']);
    final connection = await connect(run.input, run.output);
    final result = await connection.callTool(
      CallToolRequest(
        name: 'save_link',
        arguments: {'url': 'https://atode-test.example/a'},
      ),
    );
    expect(result.isError, isTrue);
    expect(
      textOf(result),
      'Atode is not signed in. Run "atode login --token --profile mcp" in '
      'a terminal, then try again.',
    );
    expect(h.opened, isEmpty);
    expect(h.area('mcp').values, isEmpty);
    await run.input.close();
    expect(await run.code, 0);
  });

  test('GH29-AC7: atode mcp with no word, or another word, is a usage '
      'error', () async {
    for (final arguments in [
      ['mcp'],
      ['mcp', 'run'],
      ['mcp', 'serve', 'now'],
    ]) {
      expect(await h.run(arguments), 1, reason: '$arguments');
      expect('${h.err}', 'atode mcp takes one argument: serve.\n');
      expect('${h.out}', isEmpty);
    }
  });

  test(
    'GH29-AC7: without byte streams, mcp serve fails and does not hang',
    () async {
      expect(await h.run(['mcp', 'serve']), 70);
    },
  );

  test('GH29-AC7: the help lists mcp', () async {
    expect(await h.run(['--help']), 0);
    expect('${h.out}', contains('  mcp '));
  });

  group('GH30-AC14b: the switch of the desktop app', () {
    const off =
        'The Atode desktop app turned the MCP server off. Turn it on '
        'in the settings of the app.\n';

    test('off: atode mcp serve exits with 1 and opens no protocol', () async {
      await signIn('mcp');
      await ProfileSettings(h.area('mcp')).setMcpEnabled(false);
      final run = start(['mcp', 'serve']);
      final sent = <List<int>>[];
      final listening = run.output.listen(sent.add);
      expect(await run.code.timeout(const Duration(seconds: 5)), 1);
      // Nothing reads the input of a server that did not start, so the
      // close never completes.
      unawaited(run.input.close());
      await listening.cancel();
      expect(sent, isEmpty);
      expect('$out', isEmpty);
      expect('$err', off);
    });

    test('off: --json gives the code mcp_off', () async {
      await ProfileSettings(h.area('mcp')).setMcpEnabled(false);
      expect(await h.run(['mcp', 'serve', '--json']), 1);
      expect(h.errorJson['code'], 'mcp_off');
    });

    test('off in another profile does not stop the mcp profile', () async {
      await ProfileSettings(h.area('default')).setMcpEnabled(false);
      final run = start(['mcp', 'serve']);
      final connection = await connect(run.input, run.output);
      expect(
        (await connection.listTools(ListToolsRequest())).tools,
        isNotEmpty,
      );
      await run.input.close();
      expect(await run.code.timeout(const Duration(seconds: 5)), 0);
    });

    test('on again: the server starts', () async {
      final settings = ProfileSettings(h.area('mcp'));
      await settings.setMcpEnabled(false);
      await settings.setMcpEnabled(true);
      final run = start(['mcp', 'serve']);
      final connection = await connect(run.input, run.output);
      expect(
        (await connection.listTools(ListToolsRequest())).tools,
        isNotEmpty,
      );
      await run.input.close();
      expect(await run.code.timeout(const Duration(seconds: 5)), 0);
    });
  });
}
