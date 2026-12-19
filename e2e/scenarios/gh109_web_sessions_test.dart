/// GH-109: the Sessions page of the web app, in a headless Chrome with a
/// local server (GH109-AC19 to AC24). It needs the stub GitHub sign-in, so
/// a deployed run skips it.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

void main() {
  group(
    'GH-109 web sessions',
    skip: deployedRun ? 'needs the stub GitHub sign-in' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late Browser browser;

      setUpAll(() async {
        final web = p.join(root, 'build', 'web');
        if (!File(p.join(web, 'main.dart.js')).existsSync()) {
          fail('Run `mise run web:build` first: $web has no main.dart.js.');
        }
        github = await StubGitHub.start()
          ..userId = 1
          ..login = 'atode-e2e-owner';
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            'ATODE_ALLOWED_GITHUB_IDS': '1',
            'ATODE_WEB_DIR': web,
          },
        );
        await server.setUp();
        await server.start();
        browser = await puppeteer.launch(
          executablePath: ExtensionHarness.chromePath(),
          headless: true,
          defaultViewport: const DeviceViewport(width: 1000, height: 900),
        );
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      test('GH109-AC22 to AC24: list, open, rename, and remove a '
          'session', () async {
        LinkData link(int i, String session) => LinkData(
          url: 'https://example.com/gh109/$i',
          normalizedUrl: 'https://example.com/gh109/$i',
          title: 'Page $i',
          savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: i)),
          tags: ['session:$session'],
          favorite: false,
          source: 'chromeExtension',
        );
        final client = server.client();
        addTearDown(client.close);
        await client.link.save([for (var i = 0; i < 60; i++) link(i, 'Big')]);
        await client.link.save([link(100, 'Späť & 2')]);

        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();

        Future<String> text(String selector) async =>
            await page.evaluate<String?>(
              '(s) => document.querySelector(s)?.textContent ?? ""',
              args: [selector],
            ) ??
            '';
        Future<void> waitFor(String selector, String expected) =>
            ExtensionHarness.eventually(
              () async => (await text(selector)).contains(expected),
              reason: 'Expected "$expected" in $selector.',
            );
        Future<List<String>> sessions() async => [
          ...(await page.evaluate<List<dynamic>>(
            '''() => [...document.querySelectorAll('[data-test="session"]')]
                .map((e) => e.getAttribute('data-tag'))''',
          )).cast<String>(),
        ];

        await page.goto(server.url, wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await page.waitForSelector('[data-test="link"]');

        // The fragment alone, as "Open Atode" of the extension sets it.
        await page.evaluate<void>('() => { location.hash = "#sessions" }');
        await page.waitForSelector('[data-test="sessions"]');
        await waitFor('[data-tag="session:Big"]', '60 tabs');
        expect(await sessions(), ['session:Späť & 2', 'session:Big']);

        // The address of "Open session", after a full load.
        final base = server.url.replaceFirst(RegExp(r'/*$'), '/');
        await page.goto(
          '$base?tag=${Uri.encodeQueryComponent('session:Big')}#sessions',
          wait: Until.networkIdle,
        );
        await waitFor('[data-test="session-title"]', 'Big');
        Future<int> links() async =>
            (await page.$$('[data-test="link"]')).length;
        expect(await links(), 50);
        await page.click('[data-action="more-session-links"]');
        await ExtensionHarness.eventually(
          () async => await links() == 60,
          reason: 'The second page did not show.',
        );

        await page.click('[data-action="rename-session"]');
        await page.waitForSelector('[data-test="session-name"]');
        await page.click('[data-test="session-name"]', clickCount: 3);
        await page.type('[data-test="session-name"]', 'Taxes 2026');
        await page.click('[data-action="save-session-name"]');
        await waitFor('[data-test="session-title"]', 'Taxes 2026');
        expect(
          await page.evaluate<String>('() => location.search + location.hash'),
          '?tag=session%3ATaxes+2026#sessions',
        );

        await page.click('[data-action="remove-session"]');
        await waitFor(
          '[data-test="remove-question"]',
          'The 60 links stay in Atode',
        );
        await page.click('[data-action="confirm-remove-session"]');
        await waitFor('[data-test="notice"]', 'Its 60 links stay in Atode.');
        expect(await sessions(), ['session:Späť & 2']);
        final left = await client.link.find(LinkQuery(), 100);
        expect(left.states, hasLength(61));
      });
    },
  );
}
