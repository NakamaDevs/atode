/// GH-38 end-to-end check: the extension against a real Atode server behind
/// a test proxy that answers `429` like the exe.dev proxy (GH38-AC11).
///
/// `mise run e2e` builds the extension and starts Postgres first. The proxy
/// runs in this test process, so a deployed run skips this check.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/too_many_proxy.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

final proxy = TooManyProxy();

Future<List<String>> liveOnServer() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return [
      for (final state in states.states)
        if (!state.isDeleted) state.link.url,
    ];
  } finally {
    client.close();
  }
}

Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

Future<void> waitForText(Page page, String selector, String text) async {
  await page.bringToFront();
  await ExtensionHarness.eventually(
    () async => (await textOf(page, selector))?.contains(text) ?? false,
    reason:
        'Expected "$text" in $selector, got '
        '"${await textOf(page, selector)}".',
  );
}

/// The extension's stored sync state.
Future<void> connect() async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-test="server-url"]');
  await ExtensionHarness.openTokenSection(options);
  for (final (selector, value) in [
    ('[data-test="server-url"]', proxy.url),
    ('[data-test="token"]', server.token),
  ]) {
    await options.click(selector, clickCount: 3);
    await options.keyboard.press(Key.backspace);
    await options.type(selector, value);
  }
  await options.click('[data-action="save"]');
  await waitForText(options, '[data-test="notice"]', 'Connected.');
  await options.close();
}

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await proxy.start(server.url);
    await chrome.setUp();
    await connect();
  });

  tearDownAll(() async {
    if (deployedRun) return;
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
      await proxy.stop();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  test(
    'GH38-AC11, GH77-AC39: a saved link waits in the outbox through the '
    'proxy 429, and the outbox alarm sends it later',
    skip: deployedRun ? 'needs the local test proxy' : false,
    () async {
      proxy.refusing = true;
      final page = await chrome.openPage('gh38-backoff');
      expect(await chrome.saveThroughWorker(page), '…');
      await page.close();
      final url = chrome.pageUrl('gh38-backoff');
      expect(proxy.refused, greaterThan(0));
      expect((await chrome.waitingLinks()).keys, [normalizeUrl(url)]);

      final popup = await chrome.openPopup();
      await waitForText(
        popup,
        '[data-test="sync-status"]',
        '1 save waits for the server.',
      );
      expect(
        await popup.$OrNull('[data-waiting="true"][data-url="$url"]'),
        isNotNull,
      );
      await popup.close();
      expect(await liveOnServer(), isNot(contains(url)));

      // No popup and no save from here: only the alarm sends the outbox.
      proxy.refusing = false;
      await ExtensionHarness.eventually(
        () async => (await liveOnServer()).contains(url),
        timeout: const Duration(seconds: 100),
        reason:
            'The link never reached the server after ${proxy.refused} '
            'answers of 429.',
      );
      await ExtensionHarness.eventually(
        () async => (await chrome.waitingLinks()).isEmpty,
        reason: 'The save stayed in the outbox after the server took it.',
      );
    },
  );
}
