/// GH-77: the web app in Chrome with 150,000 links on the server
/// ([spec](../../docs/specs/gh-77-scale.md), GH77-AC58). It seeds a local
/// database, so a deployed run skips it.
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

/// How many of them are archived.
const archivedLinks = 30000;

/// The most time of one step of the person.
const stepLimit = Duration(seconds: 3);

const prefix = 'https://example.com/gh77/';

void main() {
  group(
    'GH-77 web app',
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

      test('GH77-AC58: the web app shows the newest links and the archive '
          'with 150000 links on the server', () async {
        await server.seedLibrary(libraryLinks, prefix);
        // Each fifth link is archived, at its save time.
        await server.sql(
          'UPDATE link SET "archivedAt" = "savedAt" '
          "WHERE \"normalizedUrl\" LIKE '$prefix%' "
          "AND substr(\"normalizedUrl\", ${prefix.length + 1})::int % 5 = 0",
        );
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        var bytes = 0;
        page.onResponse.listen((response) {
          final length = response.headers['content-length'];
          if (length != null) bytes += int.tryParse(length) ?? 0;
        });

        Future<int> count(String selector) async =>
            (await page.$$(selector)).length;

        Future<Duration> step(
          String label,
          Future<void> Function() action,
        ) async {
          final watch = Stopwatch()..start();
          await action();
          watch.stop();
          print('$label: ${watch.elapsed}');
          expect(watch.elapsed, lessThan(stepLimit), reason: label);
          return watch.elapsed;
        }

        await page.goto(server.url, wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');

        // Sign in through the stub GitHub. The page then reads the links.
        await step('sign-in until the newest links show', () async {
          await Future.wait([
            page.waitForNavigation(wait: Until.networkIdle),
            page.click('[data-action="sign-in"]'),
          ]);
          await page.waitForSelector('[data-test="link"]');
        });
        final shown = await count('[data-test="link"]');
        print('links in the page: $shown');
        expect(shown, greaterThan(0));
        expect(shown, lessThanOrEqualTo(500), reason: 'The page has a limit.');
        // The newest link is the first row. This list has archived links too.
        expect(
          await page.$eval<String>(
            '[data-test="link"]',
            'e => e.getAttribute("data-url")',
          ),
          '$prefix$libraryLinks',
        );

        await step('reload until the newest links show', () async {
          await page.reload(wait: Until.networkIdle);
          await page.waitForSelector('[data-test="link"]');
        });

        await step('open the archive', () async {
          await page.click('[data-action="open-archive"]');
          await page.waitForSelector('[data-test="archived-link"]');
        });
        final first = await count('[data-test="archived-link"]');
        print('archived links in the first page: $first');
        expect(first, greaterThan(0));
        expect(first, lessThan(archivedLinks));
        expect(
          await page.$eval<String>(
            '[data-test="archived-link"]',
            'e => e.getAttribute("data-url")',
          ),
          '$prefix$libraryLinks',
        );

        await step('"Show more" in the archive', () async {
          await page.click('[data-action="more-archived"]');
          await page.waitForFunction(
            '(n) => document.querySelectorAll'
            '(\'[data-test="archived-link"]\').length > n',
            args: [first],
          );
        });
        final second = await count('[data-test="archived-link"]');
        print('archived links after "Show more": $second');
        expect(second, greaterThan(first));

        final nodes = await page.evaluate<int>(
          '() => document.querySelectorAll("*").length',
        );
        print('elements in the page: $nodes');
        print('bytes of the answers with a length, on the wire: $bytes');
      });
    },
  );
}
