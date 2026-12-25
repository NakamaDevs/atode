/// GH-105 and GH-106: the page `/delete-account` in Chrome, against the
/// local server, with two synthetic people: one with the stub GitHub and
/// one with a passkey.
@Timeout(Duration(minutes: 4))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server cannot use the stub GitHub.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence. No screenshot shows
/// a token, an invite, or a recovery code.
final evidence = p.join(root, 'build', 'evidence');

/// Account 1 can hold the server token, so account 2 is the one to delete.
const ownerId = 1;
const personId = 2;
const personLogin = 'e2e-ada';
const passkeyName = 'Grace E2E';

void main() {
  group(
    'GH105 account deletion',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late Browser browser;
      late Directory downloads;

      setUpAll(() async {
        final web = p.join(root, 'build', 'web');
        if (!File(p.join(web, 'main.dart.js')).existsSync()) {
          fail('Run `mise run web:build` first: $web has no main.dart.js.');
        }
        github = await StubGitHub.start()
          ..userId = personId
          ..login = personLogin;
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            'ATODE_ALLOWED_GITHUB_IDS': '$ownerId,$personId',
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
        downloads = Directory(p.join(root, 'build', 'e2e-downloads', '$pid'))
          ..createSync(recursive: true);
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      String pageUrl() => '${server.url}delete-account';

      Future<String> text(Page page, String selector) async =>
          (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

      Future<void> screenshot(Page page, String name) async =>
          File(p.join(evidence, name))
              .writeAsBytesSync(await page.screenshot(fullPage: true));

      Future<void> click(Page page, String selector) async {
        await page.waitForSelector(selector, visible: true);
        await page.click(selector);
      }

      Future<void> follow(Page page, String selector) async {
        await page.waitForSelector(selector, visible: true);
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click(selector),
        ]);
      }

      Future<int> count(String table, [String where = 'true']) async =>
          int.parse(
            await server.sql('SELECT count(*) FROM $table WHERE $where'),
          );

      /// Makes every web session too old to delete an account.
      Future<void> ageSessions() => server.sql(
        'UPDATE web_session '
        "SET \"createdAt\" = \"createdAt\" - interval '11 minutes'",
      );

      Future<void> typeName(Page page, String name) async {
        const input = '[data-test="delete-account-input"]';
        await page.waitForSelector(input, visible: true);
        await page.click(input, clickCount: 3);
        await page.keyboard.press(Key.backspace);
        await page.type(input, name);
        await page.click('[data-action="delete-account"]');
      }

      test('a person with GitHub signs in, comes back, downloads a backup, '
          'and deletes the account', () async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        final others = await count('account');

        // GH105-AC3: no session, so the page asks for a sign-in first.
        await page.goto(pageUrl(), wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
        expect(await page.$$('[data-test="account-deletion"]'), isEmpty);
        await screenshot(page, 'gh105-signed-out.png');
        await follow(page, '[data-action="sign-in"]');
        expect(page.url, pageUrl());

        // GH105-AC2: the backup first, then the deletion.
        await page.waitForSelector('[data-test="account-deletion"]');
        expect(
          await page.$$eval<List<dynamic>>(
            'section[data-test]',
            'all => all.map((e) => e.dataset.test)',
          ),
          ['backup', 'account-deletion'],
        );
        expect(
          await text(page, '[data-test="account-deletion"]'),
          allOf(contains('cannot undo'), contains('Download a backup first')),
        );

        // A device with two links, made on the account page.
        await page.goto(server.url, wait: Until.networkIdle);
        await openWebSettings(page);
        await page.waitForSelector('[data-test="client-label"]');
        await page.type('[data-test="client-label"]', 'E2E laptop');
        await click(page, '[data-action="add-client"]');
        await page.waitForSelector('[data-test="token"]');
        final token = (await text(page, '[data-test="token"]')).trim();
        final device = Client(server.url)
          ..authKeyProvider = ApiTokenAuth(token);
        addTearDown(device.close);
        await device.link.save([
          for (final name in ['one', 'two'])
            LinkData(
              url: 'https://example.test/$name',
              normalizedUrl: 'https://example.test/$name',
              title: 'Synthetic $name',
              savedAt: DateTime.now().toUtc(),
              tags: const ['synthetic'],
              favorite: false,
              source: 'manual',
            ),
        ]);
        await click(page, '[data-action="close-token"]');

        // The account page links to the page.
        await follow(page, '[data-action="open-account-data"]');
        expect(page.url, pageUrl());

        // GH106: make the backup, download it, and read it as a restore.
        await browser.browser.setDownloadBehavior(
          'allow',
          browserContextId: context.id,
          downloadPath: downloads.path,
        );
        await click(page, '[data-action="make-backup"]');
        await page.waitForSelector('[data-action="download-backup"]');
        await screenshot(page, 'gh106-backup-ready.png');
        await page.click('[data-action="download-backup"]');
        List<File> zips() => [
          for (final file in downloads.listSync().whereType<File>())
            if (file.path.endsWith('.zip')) file,
        ];
        await ExtensionHarness.eventually(
          () async => zips().length == 1,
          reason: 'Expected one downloaded zip.',
        );
        final unzip = await Process.run('unzip', [
          '-q',
          zips().single.path,
          '-d',
          p.join(downloads.path, 'unpacked'),
        ]);
        expect(unzip.exitCode, 0, reason: '${unzip.stderr}');
        final folder = Directory(p.join(downloads.path, 'unpacked'))
            .listSync()
            .whereType<Directory>()
            .single;
        final backup = await readBackup(folder);
        expect(backup.records.map((r) => (r! as Map)['title']), [
          'Synthetic one',
          'Synthetic two',
        ]);

        // GH105-AC7: a wrong name deletes nothing.
        await typeName(page, 'someone-else');
        await page.waitForSelector('[data-test="notice"]');
        expect(await text(page, '[data-test="notice"]'), contains(personLogin));
        expect(await count('account'), others + 1);

        // GH105-AC6: the session got too old while the page was open.
        await ageSessions();
        await typeName(page, personLogin);
        await page.waitForSelector('[data-test="sign-in-again"]');
        expect(await count('account'), others + 1);
        await screenshot(page, 'gh105-sign-in-again.png');
        await follow(page, '[data-test="sign-in-again"] a');
        expect(page.url, pageUrl());

        await page.waitForSelector('[data-test="delete-account-input"]');
        await screenshot(page, 'gh105-ready-to-delete.png');
        await typeName(page, personLogin);
        await page.waitForSelector('[data-test="deleted"]');
        await screenshot(page, 'gh105-deleted.png');

        expect(await count('account'), others);
        expect(await count('link'), 0);
        await expectLater(
          device.link.list(null, 1, build: 'e2e/1.0.0'),
          throwsA(
            isA<ServerpodClientHttpException>().having(
              (e) => e.statusCode,
              'statusCode',
              HttpStatus.unauthorized,
            ),
          ),
        );
        await page.reload(wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in"]');
      });

      test('GH105-AC4: another return address goes to the account page', () async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        github
          ..userId = ownerId
          ..login = 'atode-e2e-owner';
        await page.goto(
          '${server.url}auth/github/start?return=https%3A%2F%2Fexample.test%2F',
          wait: Until.networkIdle,
        );
        expect(page.url, server.url);
      });

      test('a person with a passkey signs in on the page and deletes the '
          'account', () async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        await addAuthenticator(page);

        // A synthetic invite. Never print the code.
        final random = Random.secure();
        final code = base64Url
            .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
            .replaceAll('=', '');
        await server.sql(
          'INSERT INTO invite ("codeHash", note, "createdAt", "expiresAt") '
          "VALUES ('${sha256.convert(ascii.encode(code))}', 'gh105 e2e', "
          "now(), now() + interval '1 day')",
        );
        await page.goto('${server.url}invite#$code', wait: Until.networkIdle);
        await page.waitForSelector('[data-test="invite-name"]');
        await page.type('[data-test="invite-name"]', passkeyName);
        await click(page, '[data-action="accept-invite"]');
        await click(page, '[data-action="close-recovery-code"]');
        final others = await count('account') - 1;
        await openWebSettings(page);
        await follow(page, '[data-action="sign-out"]');

        await page.goto(pageUrl(), wait: Until.networkIdle);
        await click(page, '[data-action="sign-in-passkey"]');
        await page.waitForSelector('[data-test="delete-account-input"]');
        expect(page.url, pageUrl());

        // An old session: this account has no GitHub, so the passkey is
        // the one way to sign in again.
        await ageSessions();
        await page.reload(wait: Until.networkIdle);
        await page.waitForSelector('[data-test="sign-in-again"]');
        expect(await page.$$('[data-test="sign-in-again"] a'), isEmpty);
        await click(page, '[data-action="sign-in-passkey"]');
        await typeName(page, passkeyName);
        await page.waitForSelector('[data-test="deleted"]');
        expect(await count('account'), others);
        expect(await count('passkey'), 0);
      });
    },
  );
}
