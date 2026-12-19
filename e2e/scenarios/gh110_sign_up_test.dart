/// GH110-AC6, AC8, AC9, and AC10: a new person signs up from the sign-in
/// window of the extension, with a synthetic invite or with the stub
/// GitHub.
///
/// Chrome's virtual authenticator answers for the person, so no prompt
/// shows on a screen.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server cannot use the stub GitHub or a test invite.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence. No screenshot shows
/// an invite, a recovery code, or a token.
final evidence = p.join(root, 'build', 'evidence');

const extensionId = 'hcmmleoimidfhekojfiemiehkocohfod';
const listedId = 2;
const personName = 'Grace E2E';

void main() {
  group(
    'GH110 sign-up',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late ExtensionHarness chrome;
      late Page options;

      /// Holds a copy of the passkey after the sign-in window closes.
      late Page holder;
      final urls = <String>{};
      final subscriptions = <StreamSubscription<Object?>>[];
      final codes = <String>[];

      setUpAll(() async {
        github = await StubGitHub.start();
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            'ATODE_ALLOWED_GITHUB_IDS': '$listedId',
            'ATODE_WEB_DIR': p.join(root, 'build', 'web'),
            'ATODE_EXTENSION_IDS': extensionId,
          },
        );
        await server.setUp();
        await server.start();
        chrome = ExtensionHarness(root);
        await chrome.setUp();
        for (final stream in [
          chrome.browser.onTargetCreated,
          chrome.browser.onTargetChanged,
        ]) {
          subscriptions.add(stream.listen((target) => urls.add(target.url)));
        }
        Directory(evidence).createSync(recursive: true);
        holder = await chrome.browser.newPage();
        options = await chrome.browser.newPage();
        await options.goto(chrome.extensionUrl('options.html'));
      });

      tearDownAll(() async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
        await chrome.tearDown();
        await server.tearDown();
        await github.close();
      });

      Future<String> text(Page page, String selector) async =>
          (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

      Future<void> screenshot(Page page, String name) async =>
          File(p.join(evidence, name))
              .writeAsBytesSync(await page.screenshot(fullPage: true));

      Future<void> click(Page page, String selector) async {
        await page.waitForSelector(selector, visible: true);
        await page.click(selector);
      }

      Future<void> fill(Page page, String selector, String value) async {
        await page.click(selector, clickCount: 3);
        await page.keyboard.press(Key.backspace);
        await page.type(selector, value);
      }

      Future<void> waitForText(Page page, String selector, String part) =>
          ExtensionHarness.eventually(() async {
            final found = await page.evaluate<String?>(
              '(s) => document.querySelector(s)?.textContent ?? null',
              args: [selector],
            );
            return found?.contains(part) ?? false;
          }, reason: 'Expected "$part" in $selector.');

      Future<int> count(String table, [String where = 'true']) async =>
          int.parse(
            (await server.sql('SELECT count(*) FROM $table WHERE $where'))
                .trim(),
          );

      /// Stores a synthetic invite and returns its code. Never print it.
      Future<String> makeInvite() async {
        final random = Random.secure();
        final code = base64Url
            .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
            .replaceAll('=', '');
        codes.add(code);
        final hash = sha256.convert(ascii.encode(code));
        await server.sql(
          'INSERT INTO invite ("codeHash", note, "createdAt", "expiresAt") '
          "VALUES ('$hash', 'gh110 e2e', now(), now() + interval '1 day')",
        );
        return code;
      }

      /// Selects "Sign in" on the options page, and returns the window.
      Future<Page> startSignIn() async {
        await options.bringToFront();
        await fill(options, '[data-test="server-url"]', server.url);
        final opened = chrome.browser.onTargetCreated
            .where((target) => target.url.contains('/oauth/authorize'))
            .first
            .timeout(const Duration(seconds: 30));
        await click(options, '[data-action="sign-in"]');
        final window = await (await opened).page;
        await window.waitForSelector('#passkey', visible: true);
        return window;
      }

      Future<void> signOut() async {
        await options.bringToFront();
        await click(options, '[data-action="sign-out"]');
        await waitForText(options, '[data-test="notice"]', 'Signed out.');
      }

      test('GH110-AC8: the token is in a closed section, which stays open '
          'after a refused token', () async {
        await options.waitForSelector('[data-action="sign-in"]');
        expect(await options.$$('[data-test="token-section"][open]'), isEmpty);
        await screenshot(options, 'gh110-options.png');
        await fill(options, '[data-test="server-url"]', server.url);
        await ExtensionHarness.openTokenSection(options);
        await fill(
          options,
          '[data-test="token"]',
          'this-token-is-not-the-right-one-0',
        );
        await click(options, '[data-action="save"]');
        await waitForText(
          options,
          '[data-test="notice"]',
          'The server refused the token.',
        );
        expect(
          await options.$$('[data-test="token-section"][open]'),
          hasLength(1),
        );
        await click(options, '[data-action="sign-out"]');
        await waitForText(options, '[data-test="notice"]', 'Sync is off.');
      });

      test('GH110-AC9 and AC10: a new person signs up with an invite, and '
          'the passkey signs in again', () async {
        final code = await makeInvite();
        final window = await startSignIn();
        await addAuthenticator(window);
        expect(await window.$$('#sign-up[open]'), isEmpty);
        await screenshot(window, 'gh110-window.png');
        await click(window, '#sign-up > summary');
        await window.waitForSelector('#invite', visible: true);
        await screenshot(window, 'gh110-window-invite.png');

        // AC10: the code of another server does not leave the page.
        await window.type('#invite', 'https://other.example/invite#$code');
        await window.type('#name', personName);
        await click(window, '#make-passkey');
        await waitForText(window, '#status', 'another server');
        expect(await count('auth_challenge', "purpose = 'register'"), 0);

        // An invite that does not exist.
        await fill(window, '#invite', 'A' * 43);
        await click(window, '#make-passkey');
        await waitForText(window, '#status', 'This invite does not work.');
        expect(await count('account', '"displayName" = \'$personName\''), 0);

        // The invite link, as the admin site gives it.
        await fill(window, '#invite', '${server.url}invite#$code');
        await click(window, '#make-passkey');
        await window.waitForSelector('#sign-up-done', visible: true);
        expect(
          await text(window, '#recovery-code'),
          matches(RegExp(r'^[A-Z0-9]{5}(-[A-Z0-9]{5}){3}$')),
        );
        await window.waitForSelector('#passkey', hidden: true);
        expect(await passkeyCount(window), 1);
        await copyPasskeys(window, holder);
        await window.evaluate<void>(
          "() => { document.querySelector('#recovery-code').textContent = "
          "'XXXXX-XXXXX-XXXXX-XXXXX'; }",
        );
        await screenshot(window, 'gh110-window-recovery.png');
        await Future.wait([
          window.waitForNavigation(wait: Until.networkIdle),
          window.click('#continue'),
        ]);
        expect(await text(window, '#account'), personName);
        expect(await text(window, '#client'), 'Chrome extension');
        await screenshot(window, 'gh110-window-consent.png');
        await window.click('#allow');
        await waitForText(options, '[data-test="signed-in-as"]', personName);
        await screenshot(options, 'gh110-options-signed-in.png');

        final saved = await chrome.openPage('gh110');
        expect(await chrome.saveThroughWorker(saved), '✓');
        await saved.close();
        expect(await count('link', "url = '${chrome.pageUrl('gh110')}'"), 1);

        // GH110-AC11: the popup has the account, "Options", and "Sign out".
        final popup = await chrome.openPopup();
        await waitForText(popup, '[data-test="account"]', personName);
        await popup.waitForSelector('[data-test="link-row"]');
        await screenshot(popup, 'gh110-popup.png');
        await options.close();
        final opened = chrome.browser.onTargetCreated
            .where((target) => target.url.endsWith('/options.html'))
            .first
            .timeout(const Duration(seconds: 30));
        await click(popup, 'header [data-action="open-options"]');
        options = await (await opened).page;
        await waitForText(options, '[data-test="signed-in-as"]', personName);

        // Its "Sign out" ends the device session on the server.
        const live = '"revokedAt" IS NULL';
        final devices = await count('client', live);
        await popup.bringToFront();
        await click(popup, 'header [data-action="sign-out"]');
        await waitForText(popup, '[data-test="account"]', 'Not signed in');
        await popup.waitForSelector('[data-test="empty"]');
        expect(await popup.$$('header [data-action="sign-out"]'), isEmpty);
        await screenshot(popup, 'gh110-popup-signed-out.png');
        await ExtensionHarness.eventually(
          () async => await count('client', live) == devices - 1,
          reason: 'The server kept the device session.',
        );
        await popup.close();
        await options.reload();

        // The same account signs in with its passkey alone.
        final again = await startSignIn();
        await copyPasskeys(holder, again);
        await again.click('#passkey');
        await waitForText(options, '[data-test="signed-in-as"]', personName);
        expect(await count('account', '"displayName" = \'$personName\''), 1);
        await signOut();
      });

      test('GH110-AC6: GitHub makes an account for a listed ID only', () async {
        Future<Page> throughGitHub(int id, String login) async {
          github
            ..userId = id
            ..login = login;
          final window = await startSignIn();
          await window.click('#github');
          return window;
        }

        await throughGitHub(4242, 'atode-e2e-stranger');
        await waitForText(options, '[data-test="notice"]', 'Not invited');
        expect(await count('account', '"githubUserId" = 4242'), 0);

        final window = await throughGitHub(listedId, 'atode-e2e-user');
        await window.waitForSelector('#allow', visible: true);
        expect(await count('account', '"githubUserId" = $listedId'), 1);
        await window.click('#allow');
        await waitForText(
          options,
          '[data-test="signed-in-as"]',
          'atode-e2e-user',
        );
        await signOut();
      });

      test('no URL that the run opened holds an invite or a token', () {
        expect(urls, isNotEmpty);
        for (final url in urls) {
          expect(
            codes.any(url.contains) || url.contains('atode_'),
            isFalse,
            reason: 'a URL holds a secret',
          );
        }
      });
    },
  );
}
