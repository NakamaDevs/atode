/// GH-99: search and filter all links in the web app, in Chrome, with
/// 150,000 synthetic links on a local server
/// ([spec](../../docs/specs/gh-99-web-search.md), GH99-AC15 and AC16). It
/// seeds a local database, so a deployed run skips it.
@Timeout(Duration(minutes: 15))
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

/// The most time of one step of the person (GH99-AC16, as GH77-AC58).
const stepLimit = Duration(seconds: 3);

/// The links of a search page (the web app's searchPageSize).
const pageSize = 50;

const prefix = 'https://example.com/gh99/';

/// Links 5000, 10000, ... 150000 are "Zephyr trip" links with the tag
/// travel. The 12 oldest of them have the author Ada.
const zephyrLinks = 30;
const adaLinks = 12;

void main() {
  group(
    'GH-99 web search',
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
          defaultViewport: const DeviceViewport(width: 1000, height: 900),
        );
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      test('GH99-AC15 and AC16: search and filter in Chrome with 150000 '
          'links on the server', () async {
        await server.seedLibrary(libraryLinks, prefix);
        final zephyr = [
          for (var k = 1; k <= zephyrLinks; k++) "'$prefix${k * 5000}'",
        ].join(', ');
        await server.sql(
          "UPDATE link SET title = 'Zephyr trip ' || "
          'substr("normalizedUrl", ${prefix.length + 1}), '
          "tags = '[\"travel\"]'::json "
          'WHERE "normalizedUrl" IN ($zephyr)',
        );
        final ada = [for (var k = 1; k <= adaLinks; k++) "'$prefix${k * 5000}'"]
            .join(', ');
        await server.sql(
          'UPDATE link SET "customAttributes" = jsonb_set('
          '"customAttributes"::jsonb, '
          "'{goodlinks,fields,author}', '\"Ada\"') "
          'WHERE "normalizedUrl" IN ($ada)',
        );

        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        final times = <String, Duration>{};

        Future<void> step(String label, Future<void> Function() action) async {
          final watch = Stopwatch()..start();
          await action();
          watch.stop();
          times[label] = watch.elapsed;
          print('$label: ${watch.elapsed}');
          expect(watch.elapsed, lessThan(stepLimit), reason: label);
        }

        Future<List<String>> urls(Page on) async => [
          for (final row in await on.$$('[data-test="link"]'))
            (await row.evaluate<String>('e => e.getAttribute("data-url")'))!,
        ];

        /// Sets a field of the form as a person does: the input and change
        /// events run the handlers of the web app.
        Future<void> set(String test, String value) => page.evaluate<void>(
          '''(test, value) => {
            const e = document.querySelector(`[data-test="\${test}"]`);
            e.value = value;
            e.dispatchEvent(new Event('input', {bubbles: true}));
            e.dispatchEvent(new Event('change', {bubbles: true}));
          }''',
          args: [test, value],
        );

        /// Clicks Search and waits until the address is [query] and the
        /// first page shows.
        Future<void> search(String query) async {
          await page.click('[data-action="search"]');
          await page.waitForFunction(
            '(q) => (location.search === q && '
            'document.querySelector(\'[data-test="result-count"]\')) || '
            'document.querySelector(\'.notice\')',
            args: [query],
            timeout: const Duration(seconds: 90),
          );
          final notice = await page.$OrNull('.notice');
          if (notice != null) {
            fail(
              'The search $query shows the notice: '
              '${await notice.evaluate<String>('e => e.textContent')}',
            );
          }
          await page.waitForFunction(
            '(q) => location.search === q && '
            '!document.querySelector(\'[data-action="search"]\').disabled && '
            'document.querySelector(\'[data-test="result-count"]\')',
            args: [query],
            // Longer than the step limit, so a slow step shows its time.
            timeout: const Duration(seconds: 90),
          );
        }

        /// Clicks Clear and waits until the newest links show and the
        /// buttons work again.
        Future<void> clear() async {
          await page.click('[data-action="clear-search"]');
          await page.waitForFunction(
            '() => location.search === "" && '
            '!document.querySelector(\'[data-action="search"]\').disabled',
          );
        }

        await page.goto(server.url, wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await page.waitForSelector('[data-test="link"]');

        // GH99-AC15: a text search.
        await set('search-text', 'zephyr');
        await step('text search "zephyr"', () => search('?q=zephyr'));
        expect(await urls(page), [
          for (var k = zephyrLinks; k >= 1; k--) '$prefix${k * 5000}',
        ]);
        expect(await page.$OrNull('[data-action="more-results"]'), isNull);

        // A tag and an attribute filter with the text.
        await set('search-tags', 'travel');
        await set('search-attr', 'goodlinks.fields.author');
        await set('search-value', 'Ada');
        await step(
          'text, tag, and attribute',
          () => search(
            '?q=zephyr&tag=travel&attr=goodlinks.fields.author&value=Ada',
          ),
        );
        expect(await urls(page), [
          for (var k = adaLinks; k >= 1; k--) '$prefix${k * 5000}',
        ]);

        // A text that each link holds: pages of 50 and "Show more".
        await clear();
        await set('search-text', 'synthetic');
        await step('text search "synthetic" (each link)', () async {
          await search('?q=synthetic');
        });
        print('the plan of a word of each link, after the step:');
        print(
          await server.sql(
            'EXPLAIN (ANALYZE, BUFFERS OFF, COSTS OFF, TIMING OFF) '
            'SELECT id FROM link WHERE "deletedAt" IS NULL AND id IN ('
            'SELECT id FROM link AS found WHERE atode_link_search(title, url, '
            'tags, found."customAttributes") @@ '
            "to_tsquery('simple', 'synthetic:*') UNION ALL "
            'SELECT "linkId" FROM article WHERE to_tsvector('
            "'simple'::regconfig, left(markdown, 100000)) @@ "
            "to_tsquery('simple', 'synthetic:*')) "
            'ORDER BY "savedAt" DESC, "normalizedUrl" COLLATE "C" ASC LIMIT 51',
          ),
        );
        final first = await urls(page);
        expect(first, hasLength(pageSize));
        // Link 150000 is a Zephyr link: its title has no "synthetic".
        expect(first.first, '$prefix${libraryLinks - 1}');
        await step('"Show more"', () async {
          await page.click('[data-action="more-results"]');
          await page.waitForFunction(
            '(n) => document.querySelectorAll(\'[data-test="link"]\')'
            '.length > n',
            args: [pageSize],
          );
        });
        expect(await urls(page), hasLength(pageSize * 2));

        // The address of the search, in a new page.
        final address = page.url!;
        final shared = await context.newPage();
        await step('open the address of a search', () async {
          await shared.goto(address, wait: Until.networkIdle);
          await shared.waitForSelector('[data-test="result-count"]');
        });
        expect(await urls(shared), first);
        expect(
          await shared.$eval<String>(
            '[data-test="search-text"]',
            'e => e.value',
          ),
          'synthetic',
        );
        await shared.close();

        // GH99-AC16: each filter alone, with 150,000 links.
        final filters = <(String, String, String, String)>[
          ('search-state', 'read', 'state: read', '?state=read'),
          ('search-highlights', 'yes', 'has highlights', '?highlights=yes'),
          ('search-article', 'yes', 'has article text', '?article=yes'),
          ('search-source', 'manual', 'source', '?source=manual'),
          (
            'search-from',
            '2020-02-01',
            'saved from 2020-02-01 on',
            '?from=2020-02-01',
          ),
        ];
        for (final (field, value, label, query) in filters) {
          await clear();
          await set(field, value);
          await step('filter $label', () => search(query));
          final count = await page.$eval<String>(
            '[data-test="result-count"]',
            'e => e.textContent',
          );
          print('  $label: $count');
        }

        await clear();
        await set('search-attr', 'goodlinks.fields.author');
        await set('search-value', 'Ada');
        await step(
          'filter attribute author Ada',
          () => search('?attr=goodlinks.fields.author&value=Ada'),
        );
        expect(await urls(page), hasLength(adaLinks));

        print('\nGH-99 step times with $libraryLinks links:');
        for (final MapEntry(:key, :value) in times.entries) {
          print('  $key: ${value.inMilliseconds} ms');
        }
      });
    },
  );
}
