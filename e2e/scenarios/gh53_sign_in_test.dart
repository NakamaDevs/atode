/// GH53-AC33 and GH53-AC34: a new person opens an invite, makes a passkey,
/// and signs in; then the extension signs in through the browser window of
/// `chrome.identity`, with the passkey and with the stub GitHub.
///
/// Chrome's virtual authenticator answers for the person, so no prompt
/// shows on a screen. The check with a real authenticator is a manual step
/// of the owner (GH53-AC36).
@Timeout(Duration(minutes: 6))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/virtual_authenticator.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server cannot use the stub GitHub or a test invite.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence. No screenshot shows
/// an invite link, a recovery code, or a token.
final evidence = p.join(root, 'build', 'evidence');

/// The ID that the `key` of the manifest gives the extension.
const extensionId = 'hcmmleoimidfhekojfiemiehkocohfod';

const adminId = 1;
const adminLogin = 'atode-e2e-owner';

/// A second person, who signs in with GitHub and has no passkey.
const gitHubId = 2;
const gitHubLogin = 'atode-e2e-user';

const personName = 'Ada E2E';

void main() {
  group('GH53 sign-in', skip: deployedRun ? 'needs the local stub GitHub' : false, () {
    late StubGitHub github;
    late AtodeServerHarness server;
    late ExtensionHarness chrome;

    /// The web app page of the person, with the authenticator that holds
    /// the passkey.
    late Page person;

    /// Every URL that a page of the run had.
    final urls = <String>{};
    final subscriptions = <StreamSubscription<Object?>>[];

    setUpAll(() async {
      for (final name in ['web', 'admin']) {
        final build = p.join(root, 'build', name);
        if (!File(p.join(build, 'main.dart.js')).existsSync()) {
          fail('Run `mise run $name:build` first: $build is not built.');
        }
      }
      github = await StubGitHub.start();
      server = AtodeServerHarness(
        root,
        serverEnvironment: {
          ...github.serverEnvironment,
          'SERVERPOD_PASSWORD_githubAdminClientId': StubGitHub.clientId,
          'SERVERPOD_PASSWORD_githubAdminClientSecret': StubGitHub.clientSecret,
          'ATODE_ALLOWED_GITHUB_IDS': '$gitHubId',
          'ATODE_ADMIN_GITHUB_IDS': '$adminId',
          'ATODE_WEB_DIR': p.join(root, 'build', 'web'),
          'ATODE_ADMIN_DIR': p.join(root, 'build', 'admin'),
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

    /// No page shows a token (GH53-AC34).
    Future<void> expectNoToken(Page page) async {
      final content = await page.content ?? '';
      expect(content, isNot(contains('atode_rt_')));
      expect(content, isNot(contains('atode_at_')));
    }

    /// Makes an invite in the admin app and returns its link. Never print
    /// it.
    Future<String> makeInvite(String note) async {
      final context = await chrome.browser.createIncognitoBrowserContext();
      addTearDown(context.close);
      final page = await context.newPage();
      github
        ..userId = adminId
        ..login = adminLogin;
      await page.goto(server.adminUrl, wait: Until.networkIdle);
      await page.waitForSelector('[data-action="sign-in"]', visible: true);
      await Future.wait([
        page.waitForNavigation(wait: Until.networkIdle),
        page.click('[data-action="sign-in"]'),
      ]);
      await page.waitForSelector('[data-test="invites"]');
      await page.type('[data-test="invite-note"]', note);
      await click(page, '[data-action="create-invite"]');
      await page.waitForSelector('[data-test="invite-link"]');
      final link = (await text(page, '[data-test="invite-link"]')).trim();
      await click(page, '[data-action="close-link"]');
      await page.waitForSelector(
        '[data-test="invite-link-panel"]',
        hidden: true,
      );
      // The list shows the invite and its note, and not the link.
      expect(await text(page, '[data-test="invites"]'), contains(note));
      expect(await page.content, isNot(contains(link)));
      await screenshot(page, 'gh53-admin-invites.png');
      return link;
    }

    /// Waits for the window that `chrome.identity` opens for the sign-in.
    Future<Page> signInWindow(Future<void> Function() start) async {
      final opened = chrome.browser.onTargetCreated
          .where((target) => target.url.contains('/oauth/authorize'))
          .first
          .timeout(const Duration(seconds: 30));
      await start();
      return (await opened).page;
    }

    /// Types the server URL on the options page and selects "Sign in".
    Future<Page> startExtensionSignIn(Page options) async {
      await options.bringToFront();
      await options.waitForSelector('[data-test="server-url"]');
      await options.click('[data-test="server-url"]', clickCount: 3);
      await options.keyboard.press(Key.backspace);
      await options.type('[data-test="server-url"]', server.url);
      return signInWindow(() => click(options, '[data-action="sign-in"]'));
    }

    test('GH53-AC33: a new person opens an invite, makes a passkey, and '
        'signs in with it', () async {
      final link = await makeInvite('E2E person');
      expect(Uri.parse(link).origin, Uri.parse(server.url).origin);
      expect(Uri.parse(link).path, '/invite');

      final context = await chrome.browser.createIncognitoBrowserContext();
      person = await context.newPage();
      await addAuthenticator(person);

      // The sign-in page: the passkey first, GitHub second.
      await person.goto(server.url, wait: Until.networkIdle);
      await person.waitForSelector('[data-test="sign-in"]');
      final actions = await person.$$eval<List<dynamic>>(
        '[data-test="sign-in"] [data-action]',
        'buttons => buttons.map((b) => b.dataset.action)',
      );
      expect(actions!.take(2), ['sign-in-passkey', 'sign-in']);
      await screenshot(person, 'gh53-web-sign-in.png');

      // The invite.
      await person.goto(link, wait: Until.networkIdle);
      await person.waitForSelector('[data-test="invite"]');
      // The code leaves the address bar at once.
      expect(person.url, isNot(contains('#')));
      await screenshot(person, 'gh53-web-invite.png');
      await person.type('[data-test="invite-name"]', personName);
      await click(person, '[data-action="accept-invite"]');

      // Signed in: the links page, with no link and no device.
      await person.waitForSelector('[data-test="links"]');
      expect(await text(person, '[data-test="login"]'), personName);
      expect(await person.$$('[data-test="link"]'), isEmpty);
      await openWebSettings(person);
      expect(await person.$$('[data-test="client"]'), isEmpty);
      expect(await person.$$('[data-test="passkey"]'), hasLength(1));
      expect(await passkeyCount(person), 1);

      // The recovery code shows one time. No screenshot holds it.
      await person.waitForSelector('[data-test="recovery-panel"]');
      final recoveryCode = (await text(
        person,
        '[data-test="recovery-code"]',
      )).trim();
      expect(recoveryCode, matches(RegExp(r'^[A-Z0-9]{5}(-[A-Z0-9]{5}){3}$')));
      await click(person, '[data-action="close-recovery-code"]');
      await person.waitForSelector(
        '[data-test="recovery-panel"]',
        hidden: true,
      );
      expect(await person.content, isNot(contains(recoveryCode)));
      await screenshot(person, 'gh53-web-signed-up.png');

      // The invite works one time.
      final second = await context.newPage();
      await addAuthenticator(second);
      await second.goto(link, wait: Until.networkIdle);
      await second.waitForSelector('[data-test="invite"]');
      await second.type('[data-test="invite-name"]', 'Second person');
      await click(second, '[data-action="accept-invite"]');
      await second.waitForSelector('[data-test="notice"]');
      expect(await passkeyCount(second), 0);
      await second.close();

      // Sign out, then sign in with the passkey.
      await Future.wait([
        person.waitForNavigation(wait: Until.networkIdle),
        person.click('[data-action="sign-out"]'),
      ]);
      await person.waitForSelector('[data-test="sign-in"]');
      await click(person, '[data-action="sign-in-passkey"]');
      await person.waitForSelector('[data-test="links"]');
      expect(await text(person, '[data-test="login"]'), personName);
      await openWebSettings(person);
      expect(await person.$$('[data-test="client"]'), isEmpty);

      await openSavedLinks(person);

      // Nothing in the storage, and no readable cookie (M10-AC14).
      final stored = await person.evaluate<List<dynamic>>(
        '() => [localStorage.length, sessionStorage.length, '
        'document.cookie]',
      );
      expect(stored, [0, 0, '']);
    });

    test('GH53-AC34: the extension signs in with a passkey, saves, '
        'syncs, and signs out', () async {
      expect(chrome.extensionId, extensionId);
      final options = await chrome.browser.newPage();
      await options.goto(chrome.extensionUrl('options.html'));

      // GH53-AC31: "Sign in" is the first action.
      await options.waitForSelector('[data-action="sign-in"]');
      final first = await options.$$eval<String>(
        '[data-action]',
        'buttons => buttons[0].dataset.action',
      );
      expect(first, 'sign-in');
      await screenshot(options, 'gh53-options-signed-out.png');

      // The sign-in window: the page of the server, which can use a
      // passkey.
      final window = await startExtensionSignIn(options);
      await copyPasskeys(person, window);
      await window.waitForSelector('#passkey', visible: true);
      expect(await text(window, '#client'), 'Chrome extension');
      expect(await text(window, '#label'), startsWith('Chrome on '));
      await expectNoToken(window);
      await screenshot(window, 'gh53-hand-off-sign-in.png');
      // The passkey prompt is the consent (GH53-AC22): the window closes
      // with no second page.
      await window.click('#passkey');

      // GH53-AC32: the options page says who is signed in.
      await waitForText(options, '[data-test="signed-in-as"]', personName);
      expect(
        await text(options, '[data-test="signed-in-as"]'),
        matches(RegExp('^Signed in as $personName \\(Chrome on .+\\)')),
      );
      await expectNoToken(options);
      await screenshot(options, 'gh53-options-signed-in.png');

      // A saved page reaches the server.
      final saved = await chrome.openPage('gh53-passkey');
      expect(await chrome.saveThroughWorker(saved), '✓');
      final savedUrl = chrome.pageUrl('gh53-passkey');
      await saved.close();

      // The web app of the person lists the link and the device.
      await person.bringToFront();
      await ExtensionHarness.eventually(() async {
        await person.reload(wait: Until.networkIdle);
        await person.waitForSelector('[data-test="links"]');
        return (await person.$$('[data-test="link"][data-url="$savedUrl"]'))
            .isNotEmpty;
      }, reason: 'The web app never listed $savedUrl.');
      await openWebSettings(person);
      final devices = await text(person, '[data-test="clients"]');
      expect(devices, contains('Chrome on '));
      expect(devices, contains('signed in with passkey'));
      expect(await person.$$('[data-test="client"]'), hasLength(1));
      await screenshot(person, 'gh53-web-device.png');

      // Sign out revokes the device.
      await options.bringToFront();
      await click(options, '[data-action="sign-out"]');
      await waitForText(options, '[data-test="notice"]', 'Signed out.');
      await options.waitForSelector('[data-action="sign-in"]');
      await ExtensionHarness.eventually(() async {
        await person.reload(wait: Until.networkIdle);
        await person.waitForSelector('[data-test="settings"]');
        return (await person.$$('[data-test="client"].revoked')).length == 1;
      }, reason: 'The web app never showed the device as revoked.');
      expect(await person.$$('[data-test="client"]'), hasLength(1));
      await openSavedLinks(person);
      await options.close();
    });

    test('GH53-AC34: the extension signs in with GitHub', () async {
      github
        ..userId = gitHubId
        ..login = gitHubLogin;
      final options = await chrome.browser.newPage();
      await options.goto(chrome.extensionUrl('options.html'));
      final window = await startExtensionSignIn(options);
      await window.waitForSelector('#github', visible: true);
      await Future.wait([
        window.waitForNavigation(wait: Until.networkIdle),
        window.click('#github'),
      ]);
      // After GitHub, the consent page names the account and the client.
      await window.waitForSelector('#allow', visible: true);
      expect(await text(window, '#account'), gitHubLogin);
      expect(await text(window, '#client'), 'Chrome extension');
      await screenshot(window, 'gh53-hand-off-consent.png');
      await expectNoToken(window);
      await window.click('#allow');
      await waitForText(options, '[data-test="signed-in-as"]', gitHubLogin);
      await expectNoToken(options);

      final saved = await chrome.openPage('gh53-github');
      expect(await chrome.saveThroughWorker(saved), '✓');
      await saved.close();

      // Deny: a second sign-in that the person refuses keeps the first.
      await click(options, '[data-action="sign-out"]');
      await waitForText(options, '[data-test="notice"]', 'Signed out.');
      final denied = await startExtensionSignIn(options);
      await denied.waitForSelector('#deny', visible: true);
      await denied.click('#deny');
      await waitForText(options, '[data-test="notice"]', 'Not invited');
      expect(await options.$$('[data-test="signed-in-as"]'), isEmpty);
      await options.close();
    });

    test(
      'GH34-AC3 and GH34-AC18: atode login signs in through the browser, '
      'and logout ends the device',
      // The sign-in goes to the vault of the system. The run uses the
      // login Keychain under a profile name of its own, as the GH-34
      // check does, and `atode logout` deletes the entry.
      skip: Platform.isMacOS ? null : 'needs the Keychain of macOS',
      () async {
        final temp = Directory.systemTemp.createTempSync('atode-gh53-cli-');
        addTearDown(() => temp.deleteSync(recursive: true));
        final run = [
          for (var i = 0; i < 4; i++)
            Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
        ].join();
        final environment = {
          for (final entry in Platform.environment.entries)
            if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
          'ATODE_HOME': p.join(temp.path, 'home'),
          'ATODE_PROFILE': 'e2e-gh53-$run',
        };
        Future<Process> atode(List<String> arguments) => Process.start(
          Platform.resolvedExecutable,
          [
            p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
            ...arguments,
          ],
          environment: environment,
          includeParentEnvironment: false,
        );
        Future<(int, String, String)> finish(Process process) async {
          final out = process.stdout.transform(utf8.decoder).join();
          final err = process.stderr.transform(utf8.decoder).join();
          await process.stdin.close();
          return (await process.exitCode, await out, await err);
        }

        // The entry leaves the Keychain also after a failure.
        addTearDown(() async => finish(await atode(['logout'])));

        final login = await atode([
          'login',
          '--no-browser',
          '--server',
          server.url,
        ]);
        final out = login.stdout.transform(utf8.decoder).join();
        await login.stdin.close();
        // The CLI prints the address of the sign-in page.
        final address = await login.stderr
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .firstWhere((line) => line.contains('/oauth/authorize'))
            .timeout(const Duration(seconds: 60));
        final authorize = Uri.parse(address.trim());
        expect(authorize.origin, Uri.parse(server.url).origin);
        expect(authorize.queryParameters['client_id'], 'atode-cli');
        expect(
          authorize.queryParameters['redirect_uri'],
          matches(RegExp(r'^http://127\.0\.0\.1:[0-9]+/callback$')),
        );

        // The person opens it and allows with the passkey.
        final window = await chrome.browser.newPage();
        await copyPasskeys(person, window);
        await window.goto('$authorize', wait: Until.networkIdle);
        await window.waitForSelector('#passkey', visible: true);
        expect(await text(window, '#client'), 'Command line');
        expect(await text(window, '#target'), startsWith('127.0.0.1 port '));
        await window.click('#passkey');
        // The browser ends on the page of the CLI.
        try {
          await ExtensionHarness.eventually(
            () async => Uri.parse(window.url!).host == '127.0.0.1',
            reason: 'The browser never went to the CLI.',
          );
        } on Object {
          print(
            'The sign-in page stayed: path=${Uri.parse(window.url!).path} '
            'status=${await text(window, '#status')}',
          );
          rethrow;
        }
        expect(Uri.parse(window.url!).host, '127.0.0.1');
        expect(await window.content, contains('close this window'));
        await expectNoToken(window);
        await window.close();

        expect(await login.exitCode, 0);
        expect(await out, startsWith('Signed in on ${server.url}.'));

        // The CLI works with its device session.
        final (saveCode, _, saveErr) = await finish(
          await atode(['save', 'https://atode-e2e.example/gh53/$run']),
        );
        expect(saveCode, 0, reason: saveErr);
        final (syncCode, _, syncErr) = await finish(await atode(['sync']));
        expect(syncCode, 0, reason: syncErr);

        // The web app lists the link and the device.
        await person.bringToFront();
        await person.reload(wait: Until.networkIdle);
        await person.waitForSelector('[data-test="links"]');
        expect(
          await person.$$(
            '[data-test="link"][data-url="https://atode-e2e.example/gh53/$run"]',
          ),
          hasLength(1),
        );
        await openWebSettings(person);
        const device = '[data-test="client"]:not(.revoked)';
        expect(await person.$$(device), hasLength(1));
        expect(await text(person, device), startsWith('atode '));
        expect(await text(person, device), contains('signed in with passkey'));

        // GH53-AC28: logout ends the device on the server.
        final (outCode, outText, outErr) = await finish(
          await atode(['logout']),
        );
        expect(outCode, 0, reason: outErr);
        expect(outText, contains('the server ended the sign-in'));
        await person.reload(wait: Until.networkIdle);
        await person.waitForSelector('[data-test="settings"]');
        expect(await person.$$(device), isEmpty);
        final (whoCode, _, _) = await finish(await atode(['whoami']));
        expect(whoCode, 2);
      },
    );

    test('GH53-AC34: no URL of the run holds a token', () {
      expect(urls, isNotEmpty);
      for (final url in urls) {
        expect(url, isNot(contains('atode_')), reason: 'a URL holds a token');
      }
    });
  });
}
