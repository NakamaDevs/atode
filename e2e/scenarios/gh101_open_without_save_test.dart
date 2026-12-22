/// GH-101, end to end: the panel of the Atode button opens without a save,
/// and "Save this page" saves the page (GH101-AC1, AC2, AC4).
///
/// The checks use the real toolbar popup, which `chrome.action.openPopup`
/// opens. They need no server: a save then waits in the outbox.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final chrome = ExtensionHarness(
  p.normalize(p.join(Directory.current.path, '..')),
);

const save = '[data-action="save-page"]';
const notice = '[data-test="notice"]';

void main() {
  setUpAll(chrome.setUp);
  tearDownAll(chrome.tearDown);

  test('GH101-AC1, AC2: the panel opens and saves nothing, and "Save this '
      'page" saves the page one time', () async {
    final page = await chrome.openPage('gh101');
    final url = chrome.pageUrl('gh101');

    var popup = await chrome.openToolbarPopup(page);
    expect(await popup.textOf(save), 'Save this page');
    expect(await popup.textOf('[data-test="empty"]'), 'No links saved yet.');
    expect(await popup.textOf(notice), isNull);
    expect(await chrome.waitingLinks(), isEmpty);
    await popup.close();

    // A second look at the list saves nothing too.
    popup = await chrome.openToolbarPopup(page);
    expect(await chrome.waitingLinks(), isEmpty);

    await popup.click(save);
    await popup.waitFor(
      '() => document.querySelector(\'[data-test="link-row"]\') !== null',
      reason: 'The saved page is not in the list.',
    );
    expect(await popup.textOf(notice), 'Saved. It waits for the server.');
    final links = await chrome.waitingLinks();
    expect(links.keys, [url]);
    expect((links[url]! as Map)['title'], 'Atode E2E gh101');

    await popup.click(save);
    await popup.waitFor(
      '() => document.querySelector(\'[data-test="notice"]\')'
      '?.textContent === "Already saved."',
      reason: 'The second save did not say "Already saved.".',
    );
    expect(await chrome.waitingLinks(), hasLength(1));
    await popup.close();
  });

  test(
    'GH101-AC4: the popup as a page in a tab has no "Save this page"',
    () async {
      final popup = await chrome.openPopup();
      expect(await popup.$OrNull('[data-action="save-tabs"]'), isNotNull);
      expect(await popup.$OrNull(save), isNull);
      await popup.close();
    },
  );
}
