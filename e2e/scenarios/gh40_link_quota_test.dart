/// GH-40 end-to-end check: a full account in the extension and a real Atode
/// server with a limit of 3 live links (GH40-AC19).
///
/// `mise run e2e` builds the extension and starts Postgres first. The limit
/// is a setting of the local server, so a deployed run skips this check;
/// `mise run e2e:link-quota:deployed` proves the deployed limit (GH40-AC20).
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// The limit of the local server of this check.
const limit = 3;

/// A deployed server keeps its own limit.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(
  root,
  serverEnvironment: const {'ATODE_MAX_LINKS_PER_ACCOUNT': '$limit'},
);
final chrome = ExtensionHarness(root);

const fullStatus =
    'Sync failed: the account is full. The server keeps at most $limit '
    'links. Delete links to make room.';

/// Every state the server has for the token's account, by normalized url.
Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    client.close();
  }
}

Future<List<String>> liveOnServer() async => [
  for (final state in (await serverStates()).values)
    if (!state.isDeleted) state.link.url,
];

String row(String url) => '[data-test="link-row"][data-url="$url"]';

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

/// Opens the options page, saves the server URL and token, and waits for
/// "Connected.".
Future<void> connect() async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-test="server-url"]');
  for (final (selector, value) in [
    ('[data-test="server-url"]', server.url),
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

/// Saves the page [name] in the extension and returns its url.
Future<String> save(String name) async {
  final page = await chrome.openPage(name);
  expect(await chrome.saveThroughWorker(page), '✓');
  await page.close();
  return chrome.pageUrl(name);
}

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await chrome.setUp();
    await connect();
  });

  tearDownAll(() async {
    if (deployedRun) return;
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  test(
    'GH40-AC19: the fourth link stays in the extension with the "account '
    'is full" status, and reaches the server after a delete makes room',
    skip: deployedRun ? 'needs a local server with a limit of $limit' : false,
    () async {
      final urls = <String>[];
      for (var i = 1; i <= limit; i++) {
        final url = await save('gh40-link-$i');
        urls.add(url);
        // One at a time, so each save is its own call to the server.
        await ExtensionHarness.eventually(
          () async => (await liveOnServer()).contains(url),
          reason: 'The server never got $url.',
        );
      }
      expect(await liveOnServer(), unorderedEquals(urls));

      final fourth = await save('gh40-link-4');
      var popup = await chrome.openPopup();
      await waitForText(popup, '[data-test="sync-status"]', fullStatus);
      for (final url in [...urls, fourth]) {
        expect(await popup.$OrNull(row(url)), isNotNull, reason: url);
      }
      expect(await liveOnServer(), unorderedEquals(urls));
      expect(
        (await serverStates()).keys,
        isNot(contains(normalizeUrl(fourth))),
      );

      // The user makes room: an archive, then a delete of a synced link.
      // The popup only archives (GH-69), so the delete is a worker message,
      // as an extension page sends it.
      await popup.click('${row(urls.first)} [data-action="archive"]');
      // The account is full, so the archive waits in the queue with the
      // fourth link. The delete then goes first in the same push.
      await popup.waitForSelector(row(urls.first), hidden: true);
      expect(
        await popup.evaluate<Map<dynamic, dynamic>>(
          '(m) => chrome.runtime.sendMessage(m)',
          args: [
            {'type': 'delete', 'normalizedUrl': normalizeUrl(urls.first)},
          ],
        ),
        {'ok': true},
      );
      await ExtensionHarness.eventually(
        () async => (await liveOnServer()).contains(fourth),
        reason: 'The fourth link never reached the server.',
      );
      await popup.close();

      expect(await liveOnServer(), unorderedEquals([urls[1], urls[2], fourth]));
      expect(
        (await serverStates())[normalizeUrl(urls.first)]!.isDeleted,
        isTrue,
      );
      popup = await chrome.openPopup();
      await waitForText(popup, '[data-test="sync-status"]', 'Synced at');
      expect(
        await textOf(popup, '[data-test="sync-status"]'),
        isNot(contains('full')),
      );
      await popup.close();
    },
  );
}
