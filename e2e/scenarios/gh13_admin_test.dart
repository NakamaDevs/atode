/// GH13-AC14 to AC16: the admin app in Chrome, against the local server and
/// a stub GitHub. Real GitHub sign-in cannot be automated, so the deployed
/// check is one manual sign-in by the owner.
@Timeout(Duration(minutes: 4))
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

/// A deployed server cannot use the stub GitHub.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence.
final evidence = p.join(root, 'build', 'evidence');

/// The owner account that the harness makes at start: GitHub id 1.
const adminId = 1;
const adminLogin = 'atode-e2e-owner';

/// A second test account, invited to the web app but not an admin.
const userId = 2;
const userLogin = 'atode-e2e-user';

void main() {
  group(
    'GH13 admin app',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late Browser browser;

      setUpAll(() async {
        final admin = p.join(root, 'build', 'admin');
        if (!File(p.join(admin, 'main.dart.js')).existsSync()) {
          fail('Run `mise run admin:build` first: $admin has no main.dart.js.');
        }
        github = await StubGitHub.start();
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            // The stub accepts one client id, so the admin app uses it too.
            'SERVERPOD_PASSWORD_githubAdminClientId': StubGitHub.clientId,
            'SERVERPOD_PASSWORD_githubAdminClientSecret':
                StubGitHub.clientSecret,
            'ATODE_ALLOWED_GITHUB_IDS': '$userId',
            'ATODE_ADMIN_GITHUB_IDS': '$adminId',
            'ATODE_ADMIN_DIR': admin,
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

      Future<int> statusOf(String token) async {
        final client = Client(server.url)
          ..authKeyProvider = ApiTokenAuth(token);
        try {
          await client.link.list(null, 1, build: 'e2e/1.0.0');
          return HttpStatus.ok;
        } on ServerpodClientHttpException catch (e) {
          return e.statusCode;
        } finally {
          client.close();
        }
      }

      Future<String> text(Page page, String selector) async =>
          (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

      Future<void> screenshot(Page page, String name) async {
        final bytes = await page.screenshot(fullPage: true);
        File(p.join(evidence, name)).writeAsBytesSync(bytes);
      }

      Future<void> click(Page page, String selector) async {
        await page.waitForSelector(selector, visible: true);
        await page.click(selector);
      }

      /// Signs in on the page's origin through the stub GitHub as [id].
      Future<void> signIn(Page page, int id, String login) async {
        github
          ..userId = id
          ..login = login;
        await page.waitForSelector('[data-action="sign-in"]', visible: true);
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
      }

      test('GH13-AC14 to AC16: a non-admin is refused; an admin sees the '
          'accounts and revokes a device', () async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();

        // A link of the owner, so the account list shows a count.
        await server.client().link.save([
          LinkData(
            url: 'https://example.com/gh13',
            normalizedUrl: 'https://example.com/gh13',
            title: 'GH13 saved page',
            savedAt: DateTime.now().toUtc(),
            tags: const [],
            favorite: false,
            source: 'chromeExtension',
          ),
        ]);

        // The second account signs in on the public port once, so it has
        // an account and a public session cookie.
        github
          ..userId = userId
          ..login = userLogin;
        await page.goto(
          '${server.url}auth/github/start',
          wait: Until.networkIdle,
        );
        expect(Uri.parse(page.url!).path, '/');

        // GH13-AC14: the admin app asks for the admin sign-in. The public
        // session cookie does not count (GH13-AC6).
        await page.goto(server.adminUrl, wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
        expect(await page.$$('[data-test="accounts"]'), isEmpty);
        await screenshot(page, 'gh13-sign-in.png');

        // GH13-AC15: a GitHub user who is not an admin.
        await signIn(page, userId, userLogin);
        await page.waitForSelector('[data-test="notice"]');
        expect(
          await text(page, '[data-test="notice"]'),
          'This account is not an admin.',
        );
        expect(await page.$$('[data-test="account"]'), isEmpty);
        await page.waitForFunction('() => location.search === ""');
        expect(page.url, server.adminUrl);

        // GH13-AC14: the admin lands on the account list.
        await signIn(page, adminId, adminLogin);
        final owner = '[data-test="account"][data-login="$adminLogin"]';
        final user = '[data-test="account"][data-login="$userLogin"]';
        await page.waitForSelector(owner);
        await page.waitForSelector(user);
        expect(await text(page, '[data-test="login"]'), adminLogin);
        // One live link and one device: the migrated client.
        final cells = await page.$$eval<List<dynamic>>(
          '$owner td',
          'cells => cells.map((c) => c.textContent)',
        );
        expect(cells?.sublist(2, 4), ['1', '1']);
        await screenshot(page, 'gh13-accounts.png');

        // GH13-AC16: open the owner and revoke the migrated client after a
        // confirmation on the page.
        expect(await statusOf(server.token), HttpStatus.ok);
        await click(page, '$owner [data-action="open"]');
        const device = '[data-test="device"][data-label="Migrated client"]';
        await click(page, '$device [data-action="revoke"]');
        await page.waitForSelector('$device [data-action="confirm"]');
        expect(await statusOf(server.token), HttpStatus.ok);
        await click(page, '$device [data-action="confirm"]');
        await page.waitForSelector('$device [data-test="revoked"]');
        expect(
          await text(page, '$device [data-test="revoked"]'),
          startsWith('revoked '),
        );
        expect(await statusOf(server.token), HttpStatus.unauthorized);
        await screenshot(page, 'gh13-devices.png');

        // No admin data in the page storage, and no readable cookie.
        final stored = await page.evaluate<List<dynamic>>(
          '() => [localStorage.length, sessionStorage.length, '
          'document.cookie]',
        );
        expect(stored, [0, 0, '']);
      });
    },
  );

  group(
    'GH13 admin port, deployed',
    skip: deployedRun ? false : 'needs the deployed server',
    () {
      test('GH13-AC4: with no exe.dev login, a browser gets the exe.dev '
          'login, not the admin app', () async {
        final host =
            Platform.environment['ATODE_E2E_SSH_HOST'] ?? 'atode-hdd.exe.xyz';
        final browser = await puppeteer.launch(
          executablePath: ExtensionHarness.chromePath(),
          headless: true,
          defaultViewport: const DeviceViewport(width: 1000, height: 800),
        );
        addTearDown(browser.close);
        final context = await browser.createIncognitoBrowserContext();
        final page = await context.newPage();
        await page.goto('https://$host:8090/', wait: Until.networkIdle);
        final html = await page.content ?? '';
        expect(html, isNot(contains('Atode admin')));
        expect(await page.$$('[data-test="sign-in"]'), isEmpty);
        expect(await page.$$('[data-test="accounts"]'), isEmpty);
        // The final address goes to the evidence; the screenshot shows the
        // exe.dev login page for review.
        final landed = Uri.parse(page.url!).replace(query: '');
        print('GH13-AC4 landed on $landed');
        Directory(evidence).createSync(recursive: true);
        File(p.join(evidence, 'gh13-exe-login.png'))
            .writeAsBytesSync(await page.screenshot(fullPage: true));
      });
    },
  );
}
