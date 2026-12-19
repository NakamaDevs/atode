/// GH-109 end to end: all tabs of a window as a session, in a headless
/// Chrome with the built extension and a real Atode server (GH109-AC1 to
/// AC4, AC6, AC7, AC9, AC10, and AC12).
///
/// `mise run e2e` builds the extension and starts Postgres first. The
/// server has a limit of 130 links, which only a local server can have, so
/// a deployed run skips this check.
@Timeout(Duration(minutes: 6))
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

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;
final skip = deployedRun ? 'needs a local server with a link limit' : false;

const limit = 130;

final server = AtodeServerHarness(
  root,
  serverEnvironment: const {'ATODE_MAX_LINKS_PER_ACCOUNT': '$limit'},
);
final chrome = ExtensionHarness(root);

Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    client.close();
  }
}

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

Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

Future<void> waitForText(Page page, String selector, String text) async {
  await ExtensionHarness.eventually(
    () async => (await textOf(page, selector))?.contains(text) ?? false,
    reason: 'Expected "$text" in $selector.',
    timeout: const Duration(seconds: 40),
  );
}

/// Opens a window with the pages [urls], the first one pinned, and the
/// popup as its last tab. Returns the ID of the window and the popup.
Future<({int window, Page popup})> openWindow(List<String> urls) async {
  final marker = 'w${DateTime.now().microsecondsSinceEpoch}';
  final id = await chrome.inWorker<int>(
    '''async (urls, popup) => {
      const win = await chrome.windows.create({url: urls});
      const tabs = await chrome.tabs.query({windowId: win.id});
      await chrome.tabs.update(tabs[0].id, {pinned: true});
      await chrome.tabs.create({windowId: win.id, url: popup});
      return win.id;
    }''',
    [urls, '${chrome.extensionUrl('index.html')}?$marker'],
  );
  late Page popup;
  await ExtensionHarness.eventually(() async {
    for (final page in await chrome.browser.pages) {
      if (page.url?.endsWith(marker) ?? false) {
        popup = page;
        return true;
      }
    }
    return false;
  }, reason: 'The popup did not open in the new window.');
  await popup.waitForSelector('[data-action="save-tabs"]');
  await ExtensionHarness.eventually(
    () async => (await tabUrls(id!)).where(urls.contains).length == urls.length,
    reason: 'The tabs of the window did not load.',
  );
  return (window: id!, popup: popup);
}

/// The addresses of the tabs of [window], in their order.
Future<List<String>> tabUrls(int window) async => [
  ...(await chrome.inWorker<List<dynamic>>(
    '''async (windowId) => (await chrome.tabs.query({windowId}))
        .map((tab) => tab.url || tab.pendingUrl)''',
    [window],
  ))!.cast<String>(),
];

Future<List<int>> windowIds() async => [
  ...(await chrome.inWorker<List<dynamic>>(
    'async () => (await chrome.windows.getAll()).map((w) => w.id)',
  ))!.map((id) => (id as num).toInt()),
];

Future<void> closeWindow(int id) => chrome.inWorker<void>(
  'async (id) => { await chrome.windows.remove(id) }',
  [id],
);

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await chrome.setUp();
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

  late String one, two, three;

  test(
    'GH109-AC12: before the sign-in, nothing is saved and no tab '
    'closes',
    skip: skip,
    () async {
      one = chrome.pageUrl('gh109-one');
      two = chrome.pageUrl('gh109-two');
      three = chrome.pageUrl('gh109-three');
      final opened = await openWindow([one, two]);
      await opened.popup.click('[data-action="save-close-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Sign in first',
      );
      expect(await tabUrls(opened.window), containsAll([one, two]));
      expect(await chrome.waitingLinks(), isEmpty);
      await closeWindow(opened.window);
      await connect();
    },
  );

  test(
    'GH109-AC1 to AC4: "Save all tabs" saves the pinned and the other '
    'tabs with one tag, keeps the data of a link, and closes '
    'nothing',
    skip: skip,
    () async {
      // A link that the account had before, with data of its own.
      final at = DateTime.utc(2026, 12, 1);
      final read = DateTime.utc(2026, 12, 2);
      final before = LinkState.created(
        Link(
          url: two,
          normalizedUrl: normalizeUrl(two),
          title: 'My own title',
          savedAt: at,
          source: LinkSource.goodLinks,
          tags: const ['keep'],
          favorite: true,
          readAt: read,
          archivedAt: read,
          customAttributes: const {
            'goodlinks': {
              'source': 'goodlinks',
              'fields': {'id': 'synthetic'},
            },
          },
        ),
      );
      final client = server.client();
      await client.link.update([before.toData()]);
      client.close();

      final opened = await openWindow([one, two, 'chrome://version/', three]);
      await opened.popup.type('[data-test="session-name"]', 'Taxes 2026');
      await opened.popup.click('[data-action="save-tabs"]');
      // The popup is a page in this window, so it is the second skipped tab.
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Saved 3 tabs as "Taxes 2026". Skipped 2 tabs that cannot be saved.',
      );

      final states = await serverStates();
      expect(states, hasLength(3));
      for (final url in [one, three]) {
        expect(states[normalizeUrl(url)]!.link.tags, ['session:Taxes 2026']);
      }
      expect(states[normalizeUrl(one)]!.link.title, 'Atode E2E gh109-one');
      final after = states[before.key]!;
      expect(
        after.link,
        before.link.copyWith(tags: ['keep', 'session:Taxes 2026']),
      );
      expect(after.readChangedAt, before.readChangedAt);
      expect(after.attributesChangedAt, before.attributesChangedAt);
      expect(await tabUrls(opened.window), hasLength(5));

      // GH109-AC9 and AC10: the server lists the session, and it opens in a
      // new window, the archived link too.
      await opened.popup.click('[data-action="sessions"]');
      const row = '[data-tag="session:Taxes 2026"]';
      await waitForText(opened.popup, row, 'Open 3 tabs');
      final windows = await windowIds();
      await opened.popup.click('$row [data-action="open-session"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Opened 3 tabs.',
      );
      final added = [
        for (final id in await windowIds())
          if (!windows.contains(id)) id,
      ];
      // The link that existed before is the oldest, so it is the last tab.
      expect(await tabUrls(added.single), [one, three, two]);
      await closeWindow(added.single);
      await closeWindow(opened.window);
    },
  );

  test(
    'GH109-AC2, AC6: "Save and close tabs" closes only the saved tabs, '
    'and the default name is the time',
    skip: skip,
    () async {
      final four = chrome.pageUrl('gh109-four');
      final opened = await openWindow([one, 'chrome://version/', four]);
      await opened.popup.click('[data-action="save-close-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Closed 2 tabs.',
      );
      final left = await tabUrls(opened.window);
      expect(left, hasLength(2));
      expect(left.first, 'chrome://version/');
      final states = await serverStates();
      expect(states[normalizeUrl(one)]!.link.tags, [
        'session:Taxes 2026',
        matches(r'^session:\d{4}-\d{2}-\d{2}-\d{6}$'),
      ]);
      await closeWindow(opened.window);
    },
  );

  test(
    'GH109-AC7: with no answer, and with a full account, the tabs that '
    'were not saved stay open',
    skip: skip,
    () async {
      final five = chrome.pageUrl('gh109-five');
      final opened = await openWindow([five]);
      await server.stop();
      await opened.popup.type('[data-test="session-name"]', 'Later');
      await opened.popup.click('[data-action="save-close-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        '1 tab is not saved and stays open. The server did not answer.',
      );
      expect(await tabUrls(opened.window), contains(five));
      expect(await chrome.waitingLinks(), isEmpty);

      // The server has 4 links. 125 more leave room for one.
      await server.start();
      final client = server.client();
      for (final start in [0, 100]) {
        await client.link.save([
          for (var i = start; i < start + 100 && i < 125; i++)
            Link.capture(
              url: 'https://example.com/gh109/$i',
              title: 'Filler $i',
              savedAt: DateTime.utc(2026, 12, 1),
              source: LinkSource.manual,
            ).toData(),
        ]);
      }
      client.close();
      // The field has the name, so a second click saves the rest.
      await opened.popup.click('[data-action="save-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Saved 1 tab as "Later".',
      );
      final six = chrome.pageUrl('gh109-six');
      final full = await openWindow([six]);
      await full.popup.click('[data-action="save-close-tabs"]');
      await waitForText(
        full.popup,
        '[data-test="session-notice"]',
        'The account holds at most $limit links.',
      );
      expect(await tabUrls(full.window), contains(six));
      expect((await serverStates()).containsKey(normalizeUrl(six)), isFalse);
    },
  );
}
