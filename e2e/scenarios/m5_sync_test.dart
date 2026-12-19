/// M5 end-to-end checks: the extension syncs with a real Atode server.
///
/// `mise run e2e` builds the extension and starts Postgres first. The tests
/// run in order and share one browser, one server, and one database.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
const settingsKey = 'atode.settings.v1';

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

/// The text of [selector] on [page], or null when it is not there.
Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

/// Waits until the text of [selector] on [page] contains [text].
Future<void> waitForText(Page page, String selector, String text) async {
  await page.bringToFront();
  await ExtensionHarness.eventually(
    () async => (await textOf(page, selector))?.contains(text) ?? false,
    reason:
        'Expected "$text" in $selector, got '
        '"${await textOf(page, selector)}".',
  );
}

/// Fills the options page and clicks Save.
Future<void> saveSettings(Page options, String url, String token) async {
  await options.bringToFront();
  await ExtensionHarness.openTokenSection(options);
  for (final (selector, value) in [
    ('[data-test="server-url"]', url),
    ('[data-test="token"]', token),
  ]) {
    await options.click(selector, clickCount: 3);
    await options.keyboard.press(Key.backspace);
    await options.type(selector, value);
  }
  await options.click('[data-action="save"]');
}

Future<void> serverHas(String url) => ExtensionHarness.eventually(
  () async => (await server.serverUrls()).contains(url),
  reason: 'The server never got $url.',
);

void main() {
  setUpAll(() async {
    await server.setUp();
    await server.start();
    await chrome.setUp();
  });

  tearDownAll(() async {
    // The root of the page server, read before it closes: a deployed
    // server deletes the links this run saved under it (M7-AC11).
    // The server teardown runs even when Chrome's fails: it starts a
    // deployed server that a failed test left stopped.
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  test('M5-AC8: the manifest has the options page and no host permissions', () {
    final manifest = chrome.manifest;
    final pubspec = File(
      p.join(root, 'apps', 'chrome_extension', 'pubspec.yaml'),
    ).readAsStringSync();
    expect(
      manifest['version'],
      RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)![1],
    );
    expect(manifest['options_ui'], {
      'page': 'options.html',
      'open_in_tab': true,
    });
    expect((manifest['permissions']! as List).toSet(), {
      'storage',
      'alarms',
      'contextMenus',
      // All tabs of the window (GH109-AC11).
      'tabs',
      // The sign-in window of GH-53.
      'identity',
    });
    expect(manifest.containsKey('host_permissions'), isFalse);
    expect(manifest.containsKey('optional_host_permissions'), isFalse);
  });

  test('M5-AC2, M5-AC6, GH77-AC39: the options page checks the token, stores '
      'the settings, and sends the saves that waited', () async {
    // A link saved before sync is set up waits in the outbox. It reaches
    // the server when the settings are saved, with no later save.
    final early = await chrome.openPage('before-setup');
    expect(await chrome.saveThroughWorker(early), '…');
    expect((await chrome.waitingLinks()).keys, [
      normalizeUrl(chrome.pageUrl('before-setup')),
    ]);
    await early.close();

    final options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    expect(
      await options.evaluate<String>(
        '() => document.querySelector(\'[data-test="token"]\').type',
      ),
      'password',
    );

    await saveSettings(
      options,
      server.url,
      'not-the-token-but-long-enough-0123456',
    );
    await waitForText(
      options,
      '[data-test="notice"]',
      'The server refused the token.',
    );

    await saveSettings(
      options,
      server.url.replaceAll(RegExp(r'/$'), ''),
      server.token,
    );
    await waitForText(options, '[data-test="notice"]', 'Connected.');
    final settings = (await chrome.stored(settingsKey))! as Map;
    expect(settings['serverUrl'], server.url);
    await serverHas(chrome.pageUrl('before-setup'));
    await ExtensionHarness.eventually(
      () async => (await chrome.waitingLinks()).isEmpty,
      reason: 'The save stayed in the outbox.',
    );
    await options.close();
  });

  test('M5-AC9 (1), GH77-AC37: a link saved in the extension is on the server '
      'at once', () async {
    final page = await chrome.openPage('pushed');
    expect(await chrome.saveThroughWorker(page), '✓');
    expect(await server.serverUrls(), contains(chrome.pageUrl('pushed')));
    expect(await chrome.waitingLinks(), isEmpty);
    await page.close();
  });

  test(
    'M5-AC9 (2), GH77-AC35: a link saved by another client shows in the popup',
    () async {
      final remote = chrome.pageUrl('remote');
      final client = server.client();
      try {
        await client.link.save([
          LinkData(
            url: remote,
            normalizedUrl: normalizeUrl(remote),
            title: 'Atode E2E remote',
            savedAt: DateTime.now().toUtc(),
            tags: [],
            favorite: false,
            source: LinkSource.manual.name,
          ),
        ]);
      } finally {
        client.close();
      }

      final popup = await chrome.openPopup();
      await popup.bringToFront();
      await popup.waitForSelector('[data-test="link-row"][data-url="$remote"]');
      // The list came from the server, so the popup has no status line.
      expect(await textOf(popup, '[data-test="sync-status"]'), isNull);
      await popup.close();
    },
  );

  test('M5-AC9 (3), GH77-AC38 to AC40: with the server down a save waits, the '
      'popup shows the last links, and the save goes later', () async {
    await server.stop();
    final page = await chrome.openPage('offline');
    expect(await chrome.saveThroughWorker(page), '…');
    final offline = chrome.pageUrl('offline');
    expect((await chrome.waitingLinks()).keys, [normalizeUrl(offline)]);

    final failed = await chrome.openPopup();
    await waitForText(
      failed,
      '[data-test="sync-status"]',
      'The server did not answer. These are the last links shown. '
          '1 save waits for the server.',
    );
    // The save that waits, and the links of the last list from the server.
    await failed.waitForSelector(
      '[data-test="link-row"][data-waiting="true"][data-url="$offline"]',
    );
    await failed.waitForSelector(
      '[data-test="link-row"][data-url="${chrome.pageUrl('remote')}"]',
    );
    await failed.close();

    await server.start();
    // The popup sends the outbox before it reads the list.
    final popup = await chrome.openPopup();
    await serverHas(offline);
    await popup.waitForSelector(
      '[data-test="link-row"][data-url="$offline"]:not([data-waiting])',
    );
    expect(await textOf(popup, '[data-test="sync-status"]'), isNull);
    expect(await chrome.waitingLinks(), isEmpty);
    await popup.close();
    await page.close();
  });

  test('M5-AC2: turning sync off removes the settings', () async {
    final options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-action="sign-out"]');
    await options.click('[data-action="sign-out"]');
    await waitForText(options, '[data-test="notice"]', 'Sync is off.');
    // Never print the stored value: against a deployed server it holds the
    // real token (M7-AC10).
    expect(
      await chrome.stored(settingsKey) == null,
      isTrue,
      reason: 'The settings were not removed.',
    );
    await options.close();

    final popup = await chrome.openPopup();
    await waitForText(popup, '[data-test="sync-status"]', 'Sync is off.');
    await popup.close();
  });
}
