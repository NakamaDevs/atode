/// A manual check of GH29-AC10 with the real Claude Code: Claude Code
/// starts the compiled `atode mcp serve`, saves one synthetic link, and
/// finds it again. The local server of the E2E harness must then have the
/// link.
///
/// Run it from `e2e/` on a Mac: `dart run tool/claude_code_mcp_check.dart`.
/// It is not part of `verify` or of `mise run e2e`, because it needs a
/// signed-in `claude` and uses the Claude account of the person.
///
/// It never uses a deployed server. The token of the local server goes to
/// the login Keychain under a profile made for this run, and `atode logout`
/// deletes it at the end. The MCP configuration file holds no token.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;

Future<void> main() async {
  final root = p.normalize(p.join(Directory.current.path, '..'));
  final server = AtodeServerHarness(root, environment: const {});
  if (!Platform.isMacOS) {
    stderr.writeln('This check needs the macOS Keychain.');
    exit(2);
  }
  final run = [
    for (var i = 0; i < 4; i++)
      Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  final profile = 'e2e-claude-$run';
  final url = 'https://atode-e2e.example/claude/$run';
  final temp = Directory.systemTemp.createTempSync('atode-claude-check-');
  final binary = p.join(temp.path, 'atode');
  final home = p.join(temp.path, 'home');
  final environment = {
    for (final entry in Platform.environment.entries)
      if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
    'ATODE_HOME': home,
  };

  Future<ProcessResult> atode(List<String> arguments, {String? input}) async {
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
    return ProcessResult(
      process.pid,
      await process.exitCode,
      await out,
      await err,
    );
  }

  var code = 1;
  var signedIn = false;
  try {
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '--output',
      binary,
      p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
    ]);
    if (compiled.exitCode != 0) throw StateError('${compiled.stderr}');
    await server.setUp();
    await server.start();
    final login = await atode([
      'login',
      '--token',
      '--profile',
      profile,
      '--server',
      server.url,
    ], input: '${server.token}\n');
    if (login.exitCode != 0) throw StateError('login failed: ${login.stderr}');
    signedIn = true;

    final config = File(p.join(temp.path, 'mcp.json'))
      ..writeAsStringSync(
        jsonEncode({
          'mcpServers': {
            'atode': {
              'command': binary,
              'args': ['mcp', 'serve', '--profile', profile],
              'env': {'ATODE_HOME': home},
            },
          },
        }),
      );
    final version = await Process.run('claude', ['--version']);
    print('claude:  ${'${version.stdout}'.trim()}');
    print('atode:   ${'${(await atode(['--version'])).stdout}'.trim()}');
    print('server:  local (packages/atode_server), synthetic data');
    final prompt =
        'Use the atode tools. First save the URL $url with the title '
        '"Saved by Claude Code". Then search Atode for "claude code". '
        'Answer with one line: the ref of the link, its state, and the '
        'sync status of the save.';
    print('prompt:  $prompt');
    final claude = await Process.start('claude', [
      '-p',
      prompt,
      '--mcp-config',
      config.path,
      '--strict-mcp-config',
      '--allowedTools',
      'mcp__atode__save_link,mcp__atode__search_links',
    ], workingDirectory: temp.path);
    await claude.stdin.close();
    final answer = await claude.stdout.transform(utf8.decoder).join();
    final claudeCode = await claude.exitCode;
    if (answer.contains(server.token)) {
      throw StateError('The answer holds the token.');
    }
    print('answer:  ${answer.trim()}');

    final api = server.client();
    try {
      final states = await pullAllChanges(ServerpodSyncBackend(api.link));
      final saved = [
        for (final state in states.states)
          if (state.key == url) state.link,
      ];
      if (claudeCode == 0 &&
          saved.length == 1 &&
          saved.single.title == 'Saved by Claude Code') {
        print('server:  has $url with the title "${saved.single.title}"');
        print('result:  pass');
        code = 0;
      } else {
        print('result:  FAIL (claude exit $claudeCode, ${saved.length} links)');
      }
    } finally {
      api.close();
    }
  } finally {
    if (signedIn) await atode(['logout', '--profile', profile]);
    await server.tearDown();
    temp.deleteSync(recursive: true);
  }
  exit(code);
}
