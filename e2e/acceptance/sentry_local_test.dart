/// GH36-AC4 to AC6: errors of the server, the web app, and the extension
/// reach a real `sentry local`.
///
/// `mise run acceptance:sentry-local` builds the development web app and
/// extension, then runs this file. It is not in `scenarios/`, so
/// `mise run e2e` does not run it, and it is not in verify.
///
/// It starts the pinned `sentry local` on 127.0.0.1:8969 with telemetry and
/// update checks off and reads its NDJSON output. Port 8969 must be free,
/// because the development builds have it compiled in.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
const port = 8969;

/// The lines that `sentry local` printed, for the evidence file.
final output = <String>[];
final _lines = StreamController<String>.broadcast();

/// Raises an uncaught-error event in a page. A `throw` from a DevTools
/// evaluation has no script origin, so Chrome mutes it to "Script error.".
/// The apps' own scripts are same-origin and are not muted, so the check
/// dispatches the event that such a script would raise.
String raise(String message) =>
    "() => { dispatchEvent(new ErrorEvent('error', "
    "{error: new Error('$message'), message: 'Uncaught Error: $message'})); }";

Future<String> eventWith(String text) => _lines.stream
    .firstWhere((line) => line.contains(text))
    .timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw StateError(
        'sentry local printed no event with "$text":\n${output.join('\n')}',
      ),
    );

void main() {
  late Process sentry;
  final server = AtodeServerHarness(
    root,
    serverEnvironment: {
      'ATODE_SENTRY_LOCAL': '1',
      'ATODE_WEB_DIR': p.join(root, 'build', 'web-dev'),
    },
  );
  final chrome = ExtensionHarness(
    root,
    buildDir: p.join(root, 'build', 'extension-dev'),
  );

  setUpAll(() async {
    for (final dir in ['web-dev', 'extension-dev']) {
      if (!Directory(p.join(root, 'build', dir)).existsSync()) {
        throw StateError(
          'build/$dir is missing. Run mise run acceptance:sentry-local.',
        );
      }
    }
    sentry = await Process.start(
      'sentry',
      [
        'local',
        'serve',
        '--host',
        '127.0.0.1',
        '--port',
        '$port',
        '--format',
        'json',
      ],
      environment: {
        'SENTRY_CLI_NO_TELEMETRY': '1',
        'DO_NOT_TRACK': '1',
        'SENTRY_CLI_NO_UPDATE_CHECK': '1',
      },
    );
    for (final stream in [sentry.stdout, sentry.stderr]) {
      stream.transform(utf8.decoder).transform(const LineSplitter()).listen((
        line,
      ) {
        // The banner names the hosted viewer. Owner decision 1: terminal
        // only, so the evidence leaves that line out.
        if (line.contains('local.sentry.dev')) return;
        output.add(line);
        _lines.add(line);
      });
    }
    final health = Uri.parse('http://127.0.0.1:$port/health');
    final http = HttpClient();
    for (var i = 0; ; i++) {
      try {
        final response = await (await http.getUrl(health)).close();
        await response.drain<void>();
        if (response.statusCode == 200) break;
      } on SocketException {
        if (i > 50) rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    http.close();
    await server.setUp();
    await server.start();
    await chrome.setUp();
  });

  tearDownAll(() async {
    await chrome.tearDown();
    await server.tearDown();
    sentry.kill(ProcessSignal.sigint);
    await sentry.exitCode.timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        sentry.kill(ProcessSignal.sigkill);
        return sentry.exitCode;
      },
    );
    final evidence = File(
      p.join(root, 'build', 'evidence', 'sentry-local-check.txt'),
    );
    await evidence.parent.create(recursive: true);
    await evidence.writeAsString('${output.join('\n')}\n');
    await _lines.close();
  });

  test('GH36-AC4: a server endpoint error', () async {
    final event = eventWith('InvalidListRequest');
    final client = server.client();
    try {
      await expectLater(
        client.link.list(null, 0, build: 'e2e/1.0.0'),
        throwsA(isA<InvalidListRequest>()),
      );
    } finally {
      client.close();
    }
    final line = await event;
    expect(line, contains('atode_server'));
    expect(line, isNot(contains(server.token)));
  });

  test('GH36-AC5, AC10: a web app error, under the development CSP', () async {
    final page = await chrome.browser.newPage();
    final response = await page.goto(server.url);
    expect(
      response.headers['content-security-policy'],
      contains("connect-src 'self' http://127.0.0.1:$port;"),
    );
    final event = eventWith('GH36 web check');
    await page.evaluate<Object?>(raise('GH36 web check'));
    expect(await event, contains('atode_web'));
    await page.close();
  });

  test('GH36-AC6: an error in the extension service worker', () async {
    final event = eventWith('GH36 worker check');
    await chrome.inWorker<Object?>(
      "() => { setTimeout(() => { throw new Error('GH36 worker check'); }); }",
    );
    expect(await event, contains('atode_extension_worker'));
  });

  test('GH36-AC6: an error in the extension popup page', () async {
    final page = await chrome.browser.newPage();
    await page.goto('chrome-extension://${chrome.extensionId}/index.html');
    final event = eventWith('GH36 popup check');
    await page.evaluate<Object?>(raise('GH36 popup check'));
    expect(await event, contains('atode_extension_popup'));
    await page.close();
  });
}
