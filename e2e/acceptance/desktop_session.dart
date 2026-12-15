/// Starts a headed Chrome with the built extension for the agent-desktop
/// acceptance: M3-AC14 (`scripts/acceptance_desktop.py`) and, with
/// `--server`, M5-AC10 (`scripts/acceptance_desktop_sync.py`).
///
/// It uses a fresh temporary profile, so no real profile changes. It serves
/// `/article` (with a link to `/linked`), opens it, and writes the extension
/// storage to `<state dir>/storage.json` every second. It prints
/// `READY <extension id> <article url>` once the page is open, and quits when
/// `<state dir>/stop` exists.
///
/// With `--server`, it also starts the real Atode server on a fresh database
/// (see `lib/atode_server_harness.dart`), writes its URL and token to
/// `<state dir>/server.json`, and writes the urls the server holds to
/// `<state dir>/server-links.json` every second. The token is random for
/// each run; the state dir is not part of the released evidence.
///
///     dart run acceptance/desktop_session.dart [--server] <state dir>
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/protocol/target.dart' show TargetInfo;
import 'package:puppeteer/puppeteer.dart';

/// The start of the storage key of each link (GH-76).
const linkKeyPrefix = 'atode.link/';

Future<void> main(List<String> args) async {
  final withServer = args.contains('--server');
  final rest = [
    for (final a in args)
      if (a != '--server') a,
  ];
  if (rest.length != 1) {
    stderr.writeln(
      'Usage: dart run acceptance/desktop_session.dart [--server] <state dir>',
    );
    exit(2);
  }
  final state = Directory(rest.single)..createSync(recursive: true);
  final root = p.normalize(p.join(Directory.current.path, '..'));
  final atode = withServer ? AtodeServerHarness(root) : null;
  try {
    if (atode != null) {
      await atode.setUp();
      await atode.start();
      File(
        p.join(state.path, 'server.json'),
      ).writeAsStringSync(jsonEncode({'url': atode.url, 'token': atode.token}));
    }
    await _session(state, root, atode);
  } finally {
    // Stops the server and drops its database on every path, also when
    // Chrome fails to start.
    await atode?.tearDown();
  }
}

Future<void> _session(
  Directory state,
  String root,
  AtodeServerHarness? atode,
) async {
  final build = p.join(root, 'apps', 'chrome_extension', 'build');
  final profile = Directory.systemTemp.createTempSync('atode-desktop-');

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    final name = request.uri.path.replaceAll('/', '');
    final body = name == 'article'
        ? '<p>An article.</p><p><a href="/linked">Linked page</a></p>'
        : '<p>$name</p>';
    request.response
      ..headers.contentType = ContentType.html
      ..write('<!doctype html><title>Atode desktop $name</title>$body')
      ..close();
  });
  final article = 'http://127.0.0.1:${server.port}/article';

  final browser = await puppeteer.launch(
    executablePath:
        Platform.environment['CHROME_EXECUTABLE'] ??
        '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    headless: false,
    enableExtensions: true,
    userDataDir: profile.path,
    defaultViewport: null,
    args: [
      '--no-first-run',
      '--no-default-browser-check',
      '--window-size=1100,800',
    ],
  );
  try {
    final id = await browser.installExtension(build);
    await browser.waitForTarget(
      (t) =>
          t.type == 'service_worker' &&
          t.url.startsWith('chrome-extension://$id/'),
    );
    final pages = await browser.pages;
    final page = pages.isEmpty ? await browser.newPage() : pages.first;
    await page.goto(article);
    stdout.writeln('READY $id $article');

    final stop = File(p.join(state.path, 'stop'));
    final out = File(p.join(state.path, 'storage.json'));
    while (!stop.existsSync()) {
      try {
        final value = await readStorage(browser, id);
        if (value != null) {
          out.writeAsStringSync(
            const JsonEncoder.withIndent('  ').convert(value),
          );
        }
      } on Object catch (error) {
        // The worker may be stopped or restarting. Try again next round.
        stderr.writeln('storage read skipped: $error');
      }
      if (atode != null) {
        try {
          File(p.join(state.path, 'server-links.json'))
              .writeAsStringSync(jsonEncode(await atode.serverUrls()));
        } on Object catch (error) {
          stderr.writeln('server read skipped: $error');
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  } finally {
    await browser.close();
    await server.close(force: true);
    profile.deleteSync(recursive: true);
  }
}

/// Reads the extension storage through a short DevTools session on the
/// worker, or returns null when no worker runs.
///
/// The session is detached at once. A session held on the worker keeps Chrome
/// from starting it again after an idle stop, and then the popup hangs.
Future<Object?> readStorage(Browser browser, String id) async {
  final reply = await browser.connection.send('Target.getTargets', {});
  final workers = (reply['targetInfos'] as List)
      .cast<Map<String, dynamic>>()
      .where(
        (t) =>
            t['type'] == 'service_worker' &&
            (t['url'] as String).startsWith('chrome-extension://$id/'),
      );
  if (workers.isEmpty) return null;
  final session = await browser.connection.createSession(
    TargetInfo.fromJson(workers.first),
    isAutoAttachEmulated: false,
  );
  try {
    final result = await session
        .send('Runtime.evaluate', {
          'expression':
              '(async () => Object.fromEntries(Object.entries('
              'await chrome.storage.local.get(null)).filter(([key]) => '
              'key.startsWith("$linkKeyPrefix")).map(([key, value]) => '
              '[key.slice(${linkKeyPrefix.length}), value])))()',
          'awaitPromise': true,
          'returnByValue': true,
        })
        .timeout(const Duration(seconds: 5));
    return (result['result'] as Map)['value'];
  } finally {
    await session.detach();
  }
}
