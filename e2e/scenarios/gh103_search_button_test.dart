/// GH-103, end to end: "Search" in the real toolbar popup runs the search,
/// and an empty field shows the newest links again (GH103-AC1, AC2).
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await chrome.setUp();
    await chrome.connect(server.url, server.token);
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
    'GH103-AC1, AC2: "Search" shows the matches, and an empty field shows '
    'the newest links',
    skip: deployedRun ? 'runs on the local build only' : false,
    () async {
      for (final name in ['gh103-zephyr', 'gh103-other']) {
        final page = await chrome.openPage(name);
        expect(await chrome.saveThroughWorker(page), '✓');
        await page.close();
      }
      final front = await chrome.openPage('gh103-front');
      final popup = await chrome.openToolbarPopup(front);

      Future<void> type(String text) => popup.evaluate<void>(
        '''(text) => {
          const field = document.querySelector('[data-test="search"]');
          field.value = text;
          field.dispatchEvent(new Event('input', {bubbles: true}));
        }''',
        [text],
      );
      Future<void> waitForRows(int count, String reason) => popup.waitFor(
        '() => document.querySelectorAll(\'[data-test="link-row"]\').length'
        ' === $count',
        reason: reason,
      );

      await waitForRows(2, 'The panel did not list the two links.');
      await type('zephyr');
      expect(await popup.textOf('[data-action="search"]'), 'Search');
      await popup.click('[data-action="search"]');
      await waitForRows(1, '"Search" did not run the search.');
      expect(
        await popup.textOf('[data-test="link-row"]'),
        contains('gh103-zephyr'),
      );

      await type('');
      await waitForRows(2, 'The empty field did not show the newest links.');
      await popup.close();
    },
  );
}
