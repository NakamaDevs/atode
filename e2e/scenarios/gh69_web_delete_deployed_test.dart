/// GH69-AC16: the web app deletes archived links, and a second client
/// drops them. It runs against the local server in `mise run e2e`, and
/// against production in `mise run e2e:deployed`.
///
/// The web app signs in with a web session of the account of the run
/// token, not through GitHub. Locally the scenario makes that session with
/// SQL. Against production, `scripts/e2e-deployed.sh` makes it for the
/// synthetic test account and gives the value in `ATODE_E2E_WEB_SESSION`;
/// the scenario writes nothing to the production database. Client B is the
/// compiled `atode` binary. Every link is synthetic
/// (`https://atode-e2e.example/gh69-web/<run>/...`).
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// Where the screenshots go, for the evidence.
final evidence = p.join(root, 'build', 'evidence');

/// The archived links of the run: 1 deleted alone, then 120 in one bulk
/// delete, which takes two calls of at most 100.
const archived = 121;

void main() {
  late AtodeServerHarness server;
  late Browser browser;
  late Directory temp;
  late String binary;
  late String session;
  final run = [for (var i = 0; i < 4; i++) Random.secure().nextInt(256)]
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  final base = 'https://atode-e2e.example/gh69-web/$run';

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-gh69-web-');
    final given = Platform.environment['ATODE_E2E_CLI_BINARY'] ?? '';
    if (given.isNotEmpty) {
      binary = given;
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
    final web = p.join(root, 'build', 'web');
    server = AtodeServerHarness(
      root,
      serverEnvironment: {'ATODE_WEB_DIR': web},
    );
    await server.setUp();
    await server.start();
    final deployed = server.deployed;
    if (deployed != null) {
      final value = deployed.webSession;
      if (value == null) {
        fail(
          'ATODE_E2E_WEB_SESSION is not set. Run the deployed E2E with '
          '`mise run e2e:deployed`, which makes the session.',
        );
      }
      session = value;
    } else {
      if (!File(p.join(web, 'main.dart.js')).existsSync()) {
        fail('Run `mise run web:build` first: $web has no main.dart.js.');
      }
      session = base64Url
          .encode([for (var i = 0; i < 32; i++) Random.secure().nextInt(256)])
          .replaceAll('=', '');
      final tokenHash = sha256.convert(utf8.encode(server.token)).toString();
      final account = (await server.sql(accountOfTokenHash(tokenHash))).trim();
      final sessionHash = sha256.convert(utf8.encode(session)).toString();
      await server.sql(
        'INSERT INTO web_session ("sessionHash", "accountId", "createdAt") '
        "VALUES ('$sessionHash', '$account', now())",
      );
    }
    browser = await puppeteer.launch(
      executablePath: ExtensionHarness.chromePath(),
      headless: true,
      defaultViewport: const DeviceViewport(width: 1000, height: 800),
    );
    Directory(evidence).createSync(recursive: true);
  });

  tearDownAll(() async {
    await browser.close();
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  /// Runs the CLI as client B. Fails when its output holds a secret.
  Future<({int code, String out, String err})> atode(
    List<String> arguments,
  ) async {
    final result = await Process.run(
      binary,
      arguments,
      environment: {
        for (final entry in Platform.environment.entries)
          if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
        'ATODE_HOME': p.join(temp.path, 'home'),
        'ATODE_PROFILE': 'gh69-web',
        'ATODE_TOKEN': server.token,
      },
      includeParentEnvironment: false,
    );
    final out = '${result.stdout}';
    final err = '${result.stderr}';
    for (final secret in [server.token, session]) {
      expect(out, isNot(contains(secret)));
      expect(err, isNot(contains(secret)));
    }
    return (code: result.exitCode, out: out, err: err);
  }

  /// The URLs of the run that client B has, archived ones included.
  Future<Set<String>> clientBUrls() async {
    final synced = await atode(['sync']);
    expect(synced.code, 0, reason: synced.err);
    final listed = await atode(['list', '--all', '--limit', '0', '--json']);
    expect(listed.code, 0, reason: listed.err);
    final document = jsonDecode(listed.out) as Map<String, Object?>;
    final urls = [
      for (final link in document['links']! as List<Object?>)
        (link! as Map<String, Object?>)['url']! as String,
    ];
    return {
      for (final url in urls)
        if (url.startsWith(base)) url,
    };
  }

  LinkData synthetic(String path, int minute, {bool isArchived = true}) {
    final savedAt = DateTime.utc(2026, 12, 2).add(Duration(minutes: minute));
    return LinkData(
      url: '$base/$path',
      normalizedUrl: '$base/$path',
      title: 'GH69 web $path',
      savedAt: savedAt,
      tags: const [],
      favorite: false,
      archivedAt: isArchived ? savedAt.add(const Duration(hours: 1)) : null,
      source: 'chromeExtension',
    );
  }

  Future<void> screenshot(Page page, String name) async {
    await page.evaluate<void>('() => window.scrollTo(0, 0)');
    final bytes = await page.screenshot(clip: const Rectangle(0, 0, 1000, 800));
    File(p.join(evidence, name)).writeAsBytesSync(bytes);
  }

  Future<int> rowsOfRun(Page page) async => (await page.$$eval<int>(
    '[data-test="archived-link"]',
    '(rows, base) => rows.filter((r) => r.innerHTML.includes(base)).length',
    args: [base],
  ))!;

  Future<String> text(Page page, String selector) async =>
      (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

  test('GH69-AC16: the web app deletes archived links on '
      '${Platform.environment['ATODE_E2E_SERVER_URL'] ?? 'the local server'}, '
      'and the CLI drops them', () async {
    final links = [
      for (var i = 0; i < archived; i++) synthetic('archived/$i', i),
      synthetic('live', 500, isArchived: false),
    ];
    final seeding = server.client();
    try {
      for (var start = 0; start < links.length; start += 100) {
        final end = min(start + 100, links.length);
        await seeding.link.save(links.sublist(start, end));
      }
    } finally {
      seeding.close();
    }

    // Client B gets every link of the run.
    final login = await atode(['login', '--token', '--server', server.url]);
    expect(login.code, 0, reason: login.err);
    expect(await clientBUrls(), hasLength(links.length));
    print('client B before: ${links.length} links of the run');

    // Client A: the web app, signed in with the web session.
    final context = await browser.createIncognitoBrowserContext();
    addTearDown(context.close);
    final page = await context.newPage();
    final deleteCalls = <String>[];
    page.onRequest.listen((request) {
      final body = request.postData ?? '';
      if (request.url.contains('deleteArchivedLinks') ||
          body.contains('deleteArchivedLinks')) {
        deleteCalls.add(request.url);
      }
    });
    await page.goto(server.url, wait: Until.networkIdle);
    await page.setCookies([
      CookieParam(
        name: 'atode_session',
        value: session,
        // puppeteer 3.29.0 drops a given url, and uses the page URL
        // (server.url) when none is given.
        httpOnly: true,
      ),
    ]);
    await page.goto(server.url, wait: Until.networkIdle);
    await page.waitForSelector('[data-action="open-archive"]');
    await page.click('[data-action="open-archive"]');
    await page.waitForSelector('[data-test="archived-link"]');
    // The synthetic account holds only this run. Locally, the owner
    // account holds only this run too.
    expect(await rowsOfRun(page), archived);
    await screenshot(page, 'gh69-web-deployed-archive.png');

    // Delete one link.
    await page.click('[data-test="archived-link"] [data-action="delete-one"]');
    await page.waitForSelector('[data-test="delete-question"]');
    expect(
      await text(page, '[data-test="delete-question"]'),
      contains('Delete 1 archived link?'),
    );
    await page.click('[data-action="confirm-delete"]');
    await page.waitForFunction(
      '(n) => document.querySelectorAll(\'[data-test="archived-link"]\')'
      '.length === n',
      args: [archived - 1],
    );
    expect(deleteCalls, hasLength(1));

    // Select all, then delete the other 120.
    await page.waitForSelector('[data-action="select-all"]:not([disabled])');
    await page.click('[data-action="select-all"]');
    await page.waitForFunction(
      '() => document.querySelector(\'[data-action="delete-selected"]\')'
      '.textContent !== "Delete selected (0)"',
    );
    expect(
      await text(page, '[data-action="delete-selected"]'),
      'Delete selected (${archived - 1})',
    );
    await page.click('[data-action="delete-selected"]');
    await page.waitForSelector('[data-test="delete-question"]');
    expect(
      await text(page, '[data-test="delete-question"]'),
      contains('Delete ${archived - 1} archived links?'),
    );
    await page.click('[data-action="confirm-delete"]');
    await page.waitForSelector(
      '[data-test="no-archived"]',
      timeout: const Duration(minutes: 2),
    );
    expect(deleteCalls, hasLength(3));
    await screenshot(page, 'gh69-web-deployed-empty.png');
    print('web: ${deleteCalls.length} deleteArchivedLinks calls');

    // Client B drops the deleted links at its next sync.
    expect(await clientBUrls(), {'$base/live'});
    print('client B after: 1 link of the run');

    // The server keeps each deleted link as a tombstone.
    final reader = server.client();
    try {
      final tombstones = <String>{};
      String? cursor;
      var more = true;
      while (more) {
        final changes = await reader.link.changes(
          cursor,
          500,
          build: 'e2e/1.0.0',
        );
        for (final state in changes.states) {
          if (state.deletedAt != null && state.link.url.startsWith(base)) {
            tombstones.add(state.link.url);
          }
        }
        cursor = changes.cursor;
        more = changes.hasMore;
      }
      expect(tombstones, hasLength(archived));
      print('server: ${tombstones.length} tombstones of the run');
    } finally {
      reader.close();
    }
  });
}
