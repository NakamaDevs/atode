/// M10-AC18: the web app in Chrome, against the local server and a stub
/// GitHub. Real GitHub sign-in cannot be automated; the deployed check is
/// one manual sign-in by the owner (M10-AC19).
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server cannot use the stub GitHub.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence.
final evidence = p.join(root, 'build', 'evidence');

void main() {
  group(
    'M10 web app',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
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
        Directory(evidence).createSync(recursive: true);
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      Client tokenClient(String token) {
        final client = Client(server.url)
          ..authKeyProvider = ApiTokenAuth(token);
        addTearDown(client.close);
        return client;
      }

      Future<int> statusOf(String token) async {
        try {
          await tokenClient(token).link.list(null, 1, build: 'e2e/1.0.0');
          return HttpStatus.ok;
        } on ServerpodClientHttpException catch (e) {
          return e.statusCode;
        }
      }

      Future<String> text(Page page, String selector) async =>
          (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

      /// Saves a screenshot with every token blurred out. The page's CSP
      /// refuses an injected style tag, so this sets the style through the
      /// CSSOM, which the CSP allows.
      Future<void> screenshot(Page page, String name) async {
        await page.evaluate<void>(
          '() => document.querySelectorAll(\'[data-test="token"]\')'
          '.forEach((e) => { e.style.filter = "blur(10px)"; })',
        );
        final bytes = await page.screenshot(fullPage: true);
        File(p.join(evidence, name)).writeAsBytesSync(bytes);
      }

      Future<void> click(Page page, String selector) async {
        await page.waitForSelector(selector, visible: true);
        await page.click(selector);
      }

      test(
        'M10-AC18: sign in, see links, add, rotate, revoke, sign out',
        () async {
          final context = await browser.createIncognitoBrowserContext();
          addTearDown(context.close);
          // The copy button needs the clipboard (M10-AC11).
          await context.overridePermissions(Uri.parse(server.url).origin, [
            PermissionType.clipboardReadWrite,
            PermissionType.clipboardSanitizedWrite,
          ]);
          final page = await context.newPage();

          // A link that the migrated client saved.
          await server.client().link.save([
            LinkData(
              url: 'https://example.com/m10',
              normalizedUrl: 'https://example.com/m10',
              title: 'M10 saved page',
              savedAt: DateTime.now().toUtc(),
              tags: const [],
              favorite: false,
              source: 'chromeExtension',
            ),
          ]);

          // M10-AC8: no session.
          await page.goto(server.url, wait: Until.networkIdle);
          await page.waitForSelector('[data-test="sign-in"]');
          await screenshot(page, 'm10-sign-in.png');

          // Sign in through the stub GitHub.
          await Future.wait([
            page.waitForNavigation(wait: Until.networkIdle),
            page.click('[data-action="sign-in"]'),
          ]);
          expect(page.url, server.url);

          // M10-AC9: the login, the link, and the clients.
          await page.waitForSelector('[data-test="link"]');
          expect(await text(page, '[data-test="login"]'), 'atode-e2e-owner');
          final link = await page.$('[data-test="link"]');
          expect(
            await link.$eval<String>('a', 'a => a.getAttribute("rel")'),
            'noopener noreferrer',
          );
          expect(
            await text(page, '[data-test="link"]'),
            allOf(contains('M10 saved page'), contains('example.com')),
          );
          await screenshot(page, 'm10-signed-in.png');
          await openWebSettings(page);
          expect(
            await text(page, '[data-test="clients"]'),
            contains('Migrated client'),
          );
          // GH71-AC14: no device reported a backup yet.
          expect(
            await text(page, '[data-test="backups"]'),
            contains('No device reported a backup yet.'),
          );
          await screenshot(page, 'm10-settings.png');

          // M10-AC11: add a client and read its token once.
          await page.type('[data-test="client-label"]', 'E2E laptop');
          await click(page, '[data-action="add-client"]');
          await page.waitForSelector('[data-test="token-panel"]');
          await expectWebFocus(page, '[data-test="token-panel"] h2');
          expect(
            await text(page, '[data-test="token-panel"]'),
            contains('You will not see this token again.'),
          );
          final first = (await text(page, '[data-test="token"]')).trim();
          expect(first, startsWith('atode_'));
          expect(await statusOf(first), HttpStatus.ok);
          await screenshot(page, 'm10-token-panel.png');

          // M10-AC11: the copy button puts the token on the clipboard.
          await click(page, '[data-action="copy"]');
          await page.waitForFunction(
            '() => document.querySelector(\'[data-action="copy"]\')'
            '.textContent === "Copied"',
          );
          final copied = await page.evaluate<String>(
            '() => navigator.clipboard.readText()',
          );
          expect(
            copied == first,
            isTrue,
            reason: 'the clipboard holds the token',
          );

          // M10-AC14: nothing in the storage, and no readable cookie.
          final stored = await page.evaluate<List<dynamic>>(
            '() => [localStorage.length, sessionStorage.length, '
            'document.cookie]',
          );
          expect(stored, [0, 0, '']);

          await click(page, '[data-action="close-token"]');
          await page.waitForSelector('[data-test="token-panel"]', hidden: true);
          await expectWebFocus(page, '#client-label');
          expect(await page.content, isNot(contains(first)));

          // GH71-AC14: the device reports two backups with its token. The
          // page shows the last one.
          final at = DateTime.now().toUtc();
          await tokenClient(first).backup.report(
            BackupReportData(
              device: 'desktop-macos',
              at: at.subtract(const Duration(minutes: 1)),
              ok: true,
              linkCount: 1234,
              appVersion: '0.5.0',
              formatVersion: 1,
              name: 'atode-backup-20261214T210000Z-desktop-macos',
              linksSha256: 'ab' * 32,
            ),
          );
          await tokenClient(first).backup.report(
            BackupReportData(
              device: 'desktop-macos',
              at: at,
              ok: false,
              linkCount: 0,
              error: 'iCloud Drive is off on this Mac.',
              appVersion: '0.5.0',
              formatVersion: 1,
            ),
          );
          await page.reload();
          await page.waitForSelector('[data-test="backup"]');
          expect(
            await text(page, '[data-test="backup"][data-label="E2E laptop"]'),
            allOf(
              contains('E2E laptop'),
              contains('Failed: iCloud Drive is off on this Mac.'),
            ),
          );
          await screenshot(page, 'gh71-web-backups.png');

          // M10-AC12: rotate. The old token stops working.
          const laptop = '[data-test="client"][data-label="E2E laptop"]';
          await click(page, '$laptop [data-action="rotate"]');
          await click(page, '$laptop [data-action="confirm"]');
          await page.waitForSelector('[data-test="token-panel"]');
          await expectWebFocus(page, '[data-test="token-panel"] h2');
          final second = (await text(page, '[data-test="token"]')).trim();
          expect(second, isNot(first));
          expect(await statusOf(first), HttpStatus.unauthorized);
          expect(await statusOf(second), HttpStatus.ok);
          await click(page, '[data-action="close-token"]');

          await expectWebFocus(page, '$laptop [data-action="rotate"]');

          // M10-AC12: revoke. The new token stops working too.
          await click(page, '$laptop [data-action="revoke"]');
          await click(page, '$laptop [data-action="confirm"]');
          await page.waitForSelector('$laptop.revoked');
          expect(await page.$$('$laptop button'), isEmpty);
          // GH47: "revoked" stands apart from the dates.
          expect(
            await text(page, '$laptop .text'),
            matches(RegExp(r'last used \S+ · revoked$')),
          );
          expect(await statusOf(second), HttpStatus.unauthorized);

          // M10-AC7: sign out clears the cookie and shows the sign-in view.
          await Future.wait([
            page.waitForNavigation(wait: Until.networkIdle),
            page.click('[data-action="sign-out"]'),
          ]);
          await page.waitForSelector('[data-test="sign-in"]');
          final cookies = await page.cookies();
          expect([
            for (final c in cookies) c.name,
          ], isNot(contains('atode_session')));
        },
      );

      test(
        'GH43-AC3 and AC4: a stale callback leaves no signin query',
        () async {
          final context = await browser.createIncognitoBrowserContext();
          addTearDown(context.close);
          final page = await context.newPage();
          // A callback URL from an old sign-in, as a restored tab opens it.
          final stale =
              '${server.url}auth/github/callback?code=stale-code&state=stale';

          await page.goto(server.url, wait: Until.networkIdle);
          await Future.wait([
            page.waitForNavigation(wait: Until.networkIdle),
            page.click('[data-action="sign-in"]'),
          ]);
          await page.waitForSelector('[data-test="login"]');

          // GH43-AC3: signed in, the stale callback shows no error, and the
          // address keeps no signin query.
          await page.goto(stale, wait: Until.networkIdle);
          await page.waitForSelector('[data-test="login"]');
          expect(page.url, server.url);
          expect(await page.$$('[data-test="notice"]'), isEmpty);

          // GH43-AC4: signed out, the page shows the failure.
          await openWebSettings(page);
          await Future.wait([
            page.waitForNavigation(wait: Until.networkIdle),
            page.click('[data-action="sign-out"]'),
          ]);
          await page.goto(stale, wait: Until.networkIdle);
          await page.waitForSelector('[data-test="notice"]');
          expect(
            await text(page, '[data-test="notice"]'),
            'Sign-in with GitHub failed. Try again.',
          );
          expect(page.url, server.url);
        },
      );
    },
  );
}
