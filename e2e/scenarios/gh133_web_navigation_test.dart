/// The built Jaspr entry, real browser history and an isolated local account.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:atode_e2e/web_navigation.dart';
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

void main() {
  group(
    'GH-133 web navigation',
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
        final client = server.client();
        try {
          const url = 'https://map.example/stations';
          await client.link.save([
            LinkData(
              url: url,
              normalizedUrl: url,
              title: 'Coastal stations',
              savedAt: DateTime.utc(2026, 12, 24),
              tags: const ['session:Alpha & Beta', 'session:Maps + cafés'],
              favorite: false,
              source: 'chromeExtension',
            ),
          ]);
        } finally {
          client.close();
        }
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

      late Page page;
      const links = 'nav a[data-page="links"]';
      const sessions = 'nav a[data-page="sessions"]';
      const settings = 'nav a[data-page="settings"]';
      const row = '[data-test="link"]';
      const alpha = '?tag=session%3AAlpha+%26+Beta#sessions';
      const maps = '?tag=session%3AMaps+%2B+caf%C3%A9s#sessions';
      const search = '?q=stations&state=unread';
      const menu = '#menu-trigger';
      const short = Duration(seconds: 4);

      Future<void> see(String selector) async {
        await page.waitForSelector(selector, visible: true, timeout: short);
      }

      Future<void> at(String address, String heading) async {
        await page.waitForFunction(
          '''(url, name) => location.href === url &&
            document.querySelector('main h1')?.textContent === name &&
            !document.querySelector('[aria-busy="true"]')''',
          args: [server.url + address, heading],
          timeout: short,
        );
        expect(await page.title, 'Atode');
      }

      Future<void> focus(String selector) => expectWebFocus(page, selector);

      Future<void> size(int width) =>
          page.setViewport(DeviceViewport(width: width, height: 844));

      setUp(() async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        page = await context.newPage();
        final errors = <String>[];
        final subscription = page.onError.listen(
          (error) => errors.add('$error'),
        );
        addTearDown(() async {
          await subscription.cancel();
          expect(errors, isEmpty, reason: 'The browser raised an exception.');
        });
        await page.goto(server.url, wait: Until.networkIdle);
        await see('[data-test="sign-in"]');
        expect(await page.$$('nav'), isEmpty);
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await see(row);
      });

      test('GH133-AC1, AC7 saved links come first and stay in both groups', () async {
        expect(
          await page.$$(
            '[data-test="clients"],[data-test="passkeys"],[data-test="email"]',
          ),
          isEmpty,
        );
        await see('$links[aria-current="page"]');
        expect(
          await page.evaluate<bool>(
            '() => document.querySelector(\'[data-test="link"]\').getBoundingClientRect().bottom <= innerHeight',
          ),
          isTrue,
        );
        await page.click(sessions);
        await see('[data-test="session"]');
        expect(await page.$$('[data-test="session"]'), hasLength(2));
        for (final tag in ['Alpha & Beta', 'Maps + cafés']) {
          await page.click(
            '[data-tag="session:$tag"] [data-action="open-session"]',
          );
          await see('[data-test="session-title"]');
          expect(
            await page.$$('$row[data-url="https://map.example/stations"]'),
            hasLength(1),
          );
          await page.click('[data-action="all-sessions"]');
          await see('[data-test="session"]');
        }
        await page.click(links);
        await see(row);
        expect(await page.$$(row), hasLength(1));
      });

      test('GH133-AC2, AC9 incoming queries and callback cleanup', () async {
        await page.goto(
          '${server.url}?signin=failed&github=linked&${alpha.substring(1)}',
          wait: Until.networkIdle,
        );
        await at(alpha, 'Alpha & Beta');
        await page.goto(server.url + maps, wait: Until.networkIdle);
        await at(maps, 'Maps + cafés');
        await page.reload(wait: Until.networkIdle);
        await at(maps, 'Maps + cafés');
        await page.evaluate<void>('() => history.back()');
        await at(alpha, 'Alpha & Beta');
        await page.evaluate<void>('() => history.forward()');
        await at(maps, 'Maps + cafés');
      });

      test(
        'GH133-AC3 back and forward restore the filter and focused row',
        () async {
          await page.goto(server.url + search, wait: Until.networkIdle);
          const group = '$row [data-action="open-session"]';
          await see(group);
          await page.focus(group);
          await page.keyboard.press(Key.enter);
          await at(alpha, 'Alpha & Beta');
          await page.click(settings);
          await at('#settings', 'Settings');
          await page.evaluate<void>('() => history.back()');
          await at(alpha, 'Alpha & Beta');
          await page.evaluate<void>('() => history.back()');
          await at(search, 'Saved links');
          await focus(group);
          expect(
            await page.evaluate<String>(
              '() => document.querySelector("#search-text").value',
            ),
            'stations',
          );
          await page.evaluate<void>('() => history.forward()');
          await at(alpha, 'Alpha & Beta');
          await page.evaluate<void>('() => history.forward()');
          await at('#settings', 'Settings');
          await page.reload(wait: Until.networkIdle);
          await at('#settings', 'Settings');
          await page.click(links);
          await at(search, 'Saved links');
        },
      );

      test(
        'GH133-AC3 a history jump restores that entry return address',
        () async {
          await page.goto(server.url + search, wait: Until.networkIdle);
          await page.click(settings);
          await at('#settings', 'Settings');
          await page.click(links);
          await at(search, 'Saved links');
          await page.click('[data-action="clear-search"]');
          await at('', 'Saved links');
          await page.click(sessions);
          await at('#sessions', 'Sessions');
          await page.evaluate<void>('() => history.go(-3)');
          await at('#settings', 'Settings');
          await page.click(links);
          await at(search, 'Saved links');
          await page.click('#preview-0');
          await focus('#close-reader');
          await page.click('#related-1');
          await at(maps, 'Maps + cafés');
          await page.evaluate<void>('() => history.back()');
          await at(search, 'Saved links');
          await focus('#preview-0');
        },
      );

      test('GH133-AC4, AC5 layout is local and an open drawer survives resizing safely', () async {
        await see(settings);
        await page.click(settings);
        await see('[data-layout-choice="sidebar"]');
        final before = await page.evaluate<int>('() => history.length');
        await page.click('[data-layout-choice="sidebar"]');
        await see('[data-layout="sidebar"]');
        expect(await page.evaluate<int>('() => history.length'), before);
        await page.reload(wait: Until.networkIdle);
        await see('[data-layout="sidebar"]');
        await size(799);
        await see(menu);
        await page.click(menu);
        await see('dialog[open] nav');
        await size(800);
        await see('[data-layout="sidebar"]');
        await focus(settings);
        expect(await page.$$('dialog[open]'), isEmpty);
        await page.evaluate<void>(
          '() => localStorage.setItem("atode.navigation.v1","bad")',
        );
        await page.reload(wait: Until.networkIdle);
        await see('[data-layout="tabs"]');
        await at('#settings', 'Settings');
      });

      test('GH133-AC5 phone reload before the stylesheet is ready', () async {
        await page.click(settings);
        await at('#settings', 'Settings');
        await size(390);
        await see(menu);
        // WebKit can run a deferred script before CSS variables resolve.
        // Hide only the breakpoint until the new document has loaded.
        await page.evaluateOnNewDocument('''() => {
          document.addEventListener('readystatechange', () => {
            if (document.readyState === 'interactive') {
              document.documentElement.style.setProperty('--nav-wide', 'initial');
            }
          });
        }''');
        await page.reload(wait: Until.networkIdle);
        await at('#settings', 'Settings');
        final delayed = await page.evaluate<String>('''() => {
          const root = document.documentElement;
          const width = getComputedStyle(root).getPropertyValue('--nav-wide');
          root.style.removeProperty('--nav-wide');
          return width.trim();
        }''');
        expect(delayed, isEmpty);
        await see(menu);
        expect(
          await page.evaluate<int>(
            '() => document.documentElement.scrollWidth',
          ),
          390,
        );
        await size(800);
        await see('[data-layout="tabs"]');
        await size(799);
        await see(menu);
        await at('#settings', 'Settings');
      });

      test('GH133-AC6 Escape, backdrop and reopen link details', () async {
        await page.click('#preview-0');
        await focus('#close-reader');
        await page.keyboard.press(Key.escape);
        await focus('#preview-0');
        await page.click('#preview-0');
        await focus('#close-reader');
        await page.mouse.click(const Point(5, 5));
        await focus('#preview-0');
        expect(await page.$$('dialog[open]'), isEmpty);
      });

      test('GH133-AC6 phone keyboard, focus return and announcement', () async {
        await size(390);
        await see(menu);
        await page.focus(menu);
        await page.keyboard.press(Key.enter);
        await focus(links);
        await page.keyboard.press(Key.tab);
        await focus(sessions);
        await page.keyboard.press(Key.escape);
        await focus(menu);
        await page.keyboard.press(Key.enter);
        await focus(links);
        await page.keyboard.press(Key.tab);
        await page.keyboard.press(Key.enter);
        await at('#sessions', 'Sessions');
        await focus('main h1');
        expect(await page.$$('dialog[open]'), isEmpty);
        expect(
          await page.evaluate<String>(
            '() => document.querySelector("[data-test=destination]").textContent',
          ),
          contains('Sessions'),
        );
      });

      test('GH133-AC8 keyboard returns from an unconfirmed action', () async {
        Future<void> openAndCancel(
          String action,
          String target,
          String cancel,
        ) async {
          final trigger = '[data-action="$action"]';
          await page.focus(trigger);
          await page.keyboard.press(Key.enter);
          await focus(target);
          if (target != cancel) await page.focus(cancel);
          await page.keyboard.press(Key.enter);
          await focus(trigger);
          expect(await page.$$(cancel), isEmpty);
        }

        await page.click(settings);
        await at('#settings', 'Settings');
        const cancel = '[data-action="cancel"]';
        await openAndCancel('rotate', cancel, cancel);
        await openAndCancel('revoke', cancel, cancel);
        await page.click(sessions);
        await at('#sessions', 'Sessions');
        await page.click('[data-action="open-session"]');
        await see('[data-test="session-title"]');
        const back = '[data-action="cancel-session"]';
        await openAndCancel('remove-session', back, back);
        await openAndCancel(
          'rename-session',
          '[data-test="session-name"]',
          back,
        );
        await page.click(links);
        await see(row);
      });

      test(
        'GH133-AC8 leaving Settings cancels a device confirmation',
        () async {
          await see(settings);
          await page.click(settings);
          await see('[data-action="rotate"]');
          await page.click('[data-action="rotate"]');
          await see('[data-action="cancel"]');
          await page.click(links);
          await see(row);
          await page.evaluate<void>('() => history.back()');
          await see('[data-action="rotate"]');
          expect(
            await page.$$('[data-action="cancel"],[data-test="token-panel"]'),
            isEmpty,
          );
          await see('[data-test="email-off"]');
        },
      );
    },
  );
}
