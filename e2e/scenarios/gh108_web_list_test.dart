/// GH-108: the list of the web app in Chrome with 150,000 links on the
/// server ([spec](../../docs/specs/gh-108-large-lists.md), GH108-AC12 and
/// AC13). It seeds a local database, so a deployed run skips it.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// The size of the owner's GoodLinks library, rounded up (#77).
const libraryLinks = 150000;

const prefix = 'https://example.com/gh108/';

void main() {
  group(
    'GH-108 web list',
    skip: deployedRun ? 'seeds a local database' : false,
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
          defaultViewport: const DeviceViewport(width: 1000, height: 800),
        );
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      test('GH108-AC12, AC13: the list loads pages, keeps a window of rows, '
          'and restores its place', () async {
        await server.seedLibrary(libraryLinks, prefix);
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        await page.goto(server.url, wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await page.waitForSelector('[data-test="link"]');

        // Scrolls [step] pixels each frame until the list has [links]. Each
        // frame notes its time, the rows in the page, and whether a row on
        // the screen is empty. `waits` counts the frames at the end of the
        // known rows.
        Future<Map<dynamic, dynamic>> scroll(int links, int step) =>
            page.evaluate<Map<dynamic, dynamic>>(
              """async (links, step) => {
            const list = () => document.querySelector('[data-window="links"]');
            const frame = () => new Promise(requestAnimationFrame);
            const times = [];
            let rows = 0, empty = 0, frames = 0, waits = 0;
            let last = await frame();
            const start = last;
            while (Number(list().dataset.count) < links &&
                last - start < 30000) {
              window.scrollBy(0, step);
              if (list().getBoundingClientRect().bottom < innerHeight) waits++;
              const now = await frame();
              times.push(now - last);
              last = now;
              frames++;
              const items = [...list().querySelectorAll('li')];
              rows = Math.max(rows, items.length);
              if (items.some((row) => {
                const at = row.getBoundingClientRect();
                return row.ariaBusy === 'true' &&
                  at.bottom > 0 && at.top < innerHeight;
              })) empty++;
            }
            times.sort((a, b) => a - b);
            const calls = performance.getEntriesByType('resource')
              .filter((e) => e.initiatorType === 'fetch' ||
                e.initiatorType === 'xmlhttprequest')
              .map((e) => Math.round(e.responseEnd - e.requestStart))
              .sort((a, b) => a - b);
            return {
              rows, empty, frames, waits,
              seconds: (last - start) / 1000,
              count: Number(list().dataset.count),
              median: times[times.length >> 1],
              p95: times[Math.floor(times.length * 0.95)],
              max: times[times.length - 1],
              elements: document.querySelectorAll('*').length,
              callMedian: calls[calls.length >> 1],
              callMax: calls[calls.length - 1],
            };
          }""",
              args: [links, step],
            );

        // 3,000 pixels, or 54 links, a second.
        final read = await scroll(800, 50);
        print('a fast scroll to 800 links: $read');
        expect(read['count'], greaterThanOrEqualTo(800));
        expect(read['rows'], lessThanOrEqualTo(100));
        expect(read['empty'], 0);
        expect(read['waits'], 0, reason: 'Each page loads before its rows.');

        // As fast as the pages come.
        final far = await scroll(3200, 600);
        print('a scroll at the speed of the pages to 3,200 links: $far');
        expect(far['count'], greaterThanOrEqualTo(3200));
        expect(far['rows'], lessThanOrEqualTo(100));

        // The first visible row and its pixel.
        Future<String> place() => page.evaluate<String>("""() => {
          const row = [...document.querySelectorAll('[data-test="link"]')]
            .find((e) => e.getBoundingClientRect().bottom > 0);
          return row.dataset.url + ' ' +
            Math.round(row.getBoundingClientRect().top);
        }""");
        await page.evaluate<void>("""() => {
          const list = document.querySelector('[data-window="links"]');
          const top = list.getBoundingClientRect().top + window.scrollY;
          const row = list.querySelector('li').getBoundingClientRect().height;
          window.scrollTo(0, top + 3000 * row + 17);
        }""");
        await page.waitForFunction(
          "(url) => document.querySelector(`[data-url='\${url}']`)",
          args: ['$prefix${libraryLinks - 3000}'],
        );
        await Future<void>.delayed(const Duration(seconds: 1));
        final before = await place();
        expect(before, startsWith('$prefix${libraryLinks - 3000} '));

        final watch = Stopwatch()..start();
        await page.reload(wait: Until.networkIdle);
        await page.waitForSelector('[data-test="link"]');
        await Future<void>.delayed(const Duration(milliseconds: 300));
        print('reload at link 3,000: ${watch.elapsed}');
        expect(await place(), before);

        // GH133-AC3: switching pages must not forget a long reading list.
        // Jaspr inserts the rows before the browser restores scroll and
        // focus. Wait for focus, then measure independently at that point.
        Future<void> visit(String destination, String selector) async {
          await page.click('#nav-$destination');
          await page.waitForFunction(
            '''(target) => document.activeElement?.id === 'heading' &&
                document.querySelector('main[aria-busy=false] ' + target)''',
            args: [selector],
            timeout: const Duration(seconds: 4),
          );
        }

        for (var trip = 0; trip < 3; trip++) {
          await visit('settings', '[data-test="settings"]');
          await visit('links', '#link-3000');
          expect(await place(), before);
        }
        expect(
          (await page.$$('[data-window="links"] li')).length,
          lessThanOrEqualTo(100),
        );
      });
    },
  );
}
