/// GH55-AC21: a person sets a recovery email, loses every passkey, and gets
/// back in with the one-use link from the message.
///
/// A stub of the Cloudflare API is the test mailbox, and Chrome's virtual
/// authenticator answers for the person. The account and the address are
/// synthetic. No output and no screenshot holds a link.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_email.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server has no stub mailbox.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final evidence = p.join(root, 'build', 'evidence');

const personId = 2;
const personLogin = 'atode-e2e-user';
const address = 'ada.e2e@example.test';

void main() {
  group(
    'GH55 recovery by email',
    skip: deployedRun ? 'needs the local stub mailbox' : false,
    () {
      late StubGitHub github;
      late StubEmail mail;
      late AtodeServerHarness server;
      late ExtensionHarness chrome;

      setUpAll(() async {
        final build = p.join(root, 'build', 'web');
        if (!File(p.join(build, 'main.dart.js')).existsSync()) {
          fail('Run `mise run web:build` first: $build is not built.');
        }
        github = await StubGitHub.start();
        mail = await StubEmail.start();
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            ...mail.serverEnvironment,
            'ATODE_ALLOWED_GITHUB_IDS': '$personId',
            'ATODE_WEB_DIR': build,
          },
        );
        await server.setUp();
        await server.start();
        chrome = ExtensionHarness(root);
        await chrome.setUp();
        Directory(evidence).createSync(recursive: true);
      });

      tearDownAll(() async {
        await chrome.tearDown();
        await server.tearDown();
        await mail.close();
        await github.close();
      });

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

      Future<void> waitForText(Page page, String selector, String part) =>
          ExtensionHarness.eventually(() async {
            final found = await page.evaluate<String?>(
              '(s) => document.querySelector(s)?.textContent ?? null',
              args: [selector],
            );
            return found?.contains(part) ?? false;
          }, reason: 'Expected "$part" in $selector.');

      Future<void> waitForMail(int count) => ExtensionHarness.eventually(
        () async => mail.messages.length >= count,
        reason: 'Expected $count messages in the stub mailbox.',
      );

      const sentText = 'If an account has this address, we sent a link to it.';

      test('GH55-AC21: set the address, lose the passkeys, and get back in '
          'with the link, one time', () async {
        final origin = Uri.parse(server.url).origin;

        // The person signs in with GitHub and has no passkey.
        github
          ..userId = personId
          ..login = personLogin;
        final home = await chrome.browser.createIncognitoBrowserContext();
        addTearDown(home.close);
        final page = await home.newPage();
        await page.goto(server.url, wait: Until.networkIdle);
        await page.waitForSelector('[data-action="sign-in"]', visible: true);
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await openWebSettings(page);
        await page.waitForSelector('[data-test="email"]');
        expect(await text(page, '[data-test="email-address"]'), 'No address.');
        expect(await page.$$('[data-test="passkey"]'), isEmpty);

        // Set the address. It waits for its check.
        await page.type('[data-test="email-input"]', address);
        await click(page, '[data-action="save-email"]');
        await waitForText(page, '[data-test="email-pending"]', address);
        expect(await text(page, '[data-test="email-address"]'), 'No address.');
        await screenshot(page, 'gh55-web-email-pending.png');
        await waitForMail(1);
        final check = mail.messages.single;
        expect(check.to, address);
        expect(check.from, StubEmail.from);
        final checkLink = StubEmail.linkOf(check, '$origin/verify-email#');

        // The check link sets the address, and leaves the address bar.
        await page.goto(checkLink, wait: Until.networkIdle);
        await waitForText(
          page,
          '[data-test="notice"]',
          'Your recovery email is set.',
        );
        expect(page.url, isNot(contains('#')));
        await openWebSettings(page);
        expect(await text(page, '[data-test="email-address"]'), address);
        expect(await page.$$('[data-test="email-pending"]'), isEmpty);
        await screenshot(page, 'gh55-web-email-set.png');

        // The check link works one time.
        await page.goto(checkLink, wait: Until.networkIdle);
        await waitForText(page, '[data-test="notice"]', 'does not work');
        await openWebSettings(page);
        expect(await text(page, '[data-test="email-address"]'), address);

        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-out"]'),
        ]);
        await page.waitForSelector('[data-test="sign-in"]');

        // Another device, with no session and no passkey of the account.
        final away = await chrome.browser.createIncognitoBrowserContext();
        addTearDown(away.close);
        final lost = await away.newPage();
        await addAuthenticator(lost);
        await lost.goto(server.url, wait: Until.networkIdle);
        await Future.wait([
          lost.waitForNavigation(wait: Until.networkIdle),
          lost.click('[data-action="recover"]'),
        ]);
        await lost.waitForSelector('[data-test="recover-by-email"]');

        // An address of no account gets the same text, and no message.
        await lost.type(
          '[data-test="recovery-email-input"]',
          'nobody@example.test',
        );
        await click(lost, '[data-action="send-recovery-link"]');
        await waitForText(lost, '[data-test="recovery-sent"]', sentText);
        final unknown = await text(lost, '[data-test="recovery-sent"]');

        await lost.goto('$origin/recover', wait: Until.networkIdle);
        await lost.type('[data-test="recovery-email-input"]', address);
        await click(lost, '[data-action="send-recovery-link"]');
        await waitForText(lost, '[data-test="recovery-sent"]', sentText);
        expect(await text(lost, '[data-test="recovery-sent"]'), unknown);
        await screenshot(lost, 'gh55-web-recovery-sent.png');
        await waitForMail(2);
        expect(mail.to('nobody@example.test'), isEmpty);
        final message = mail.messages.last;
        expect(message.to, address);
        final link = StubEmail.linkOf(message, '$origin/recover-email#');

        // The link: one button, and the code leaves the address bar.
        await lost.goto(link, wait: Until.networkIdle);
        await lost.waitForSelector('[data-test="recover-email"]');
        expect(lost.url, isNot(contains('#')));
        await screenshot(lost, 'gh55-web-recover-email.png');
        await click(lost, '[data-action="recover-by-email"]');

        // The recovery warning must lead to both security lists.
        await lost.waitForSelector('[data-test="settings"]');
        expect(lost.url, '${server.url}#settings');
        await waitForText(
          lost,
          '[data-test="notice"]',
          'You are signed in with a new passkey.',
        );
        expect(await text(lost, '[data-test="login"]'), personLogin);
        expect(await lost.$$('[data-test="passkey"]'), hasLength(1));
        expect(await lost.$$('[data-test="clients"]'), hasLength(1));
        expect(await passkeyCount(lost), 1);
        expect(await text(lost, '[data-test="email-address"]'), address);
        await screenshot(lost, 'gh55-web-recovered.png');

        // The new passkey signs in.
        await Future.wait([
          lost.waitForNavigation(wait: Until.networkIdle),
          lost.click('[data-action="sign-out"]'),
        ]);
        await click(lost, '[data-action="sign-in-passkey"]');
        await lost.waitForSelector('[data-test="links"]');

        // A second use of the link fails, and makes no passkey.
        final thief = await chrome.browser.createIncognitoBrowserContext();
        addTearDown(thief.close);
        final again = await thief.newPage();
        await addAuthenticator(again);
        await again.goto(link, wait: Until.networkIdle);
        await click(again, '[data-action="recover-by-email"]');
        await waitForText(
          again,
          '[data-test="notice"]',
          'This link does not work. Ask for a new one.',
        );
        expect(await again.$$('[data-test="links"]'), isEmpty);
        expect(await passkeyCount(again), 0);
        await screenshot(again, 'gh55-web-link-used.png');

        // The server wrote no address, no code, and no link (GH55-AC16).
        for (final secret in [
          address,
          'example.test',
          'verify-email#',
          'recover-email#',
          Uri.parse(link).fragment,
          Uri.parse(checkLink).fragment,
        ]) {
          expect(server.log, isNot(contains(secret)));
        }
        expect(server.log, contains('Recovery email: on.'));
      });
    },
  );
}
