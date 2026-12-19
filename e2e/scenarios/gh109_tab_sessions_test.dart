/// GH-109 end to end: all tabs of a window as a session, in a headless
/// Chrome with the built extension and a real Atode server (GH109-AC1 to
/// AC4, AC6, AC7, AC9, AC10, AC12 to AC18, and AC25).
///
/// Chrome gives a test no way to press the toolbar button, its menu, or a
/// shortcut. The last check sends the event to the listeners of the built
/// worker instead.
///
/// `mise run e2e` builds the extension and starts Postgres first. The
/// server has a limit of 130 links, which only a local server can have, so
/// a deployed run skips this check.
@Timeout(Duration(minutes: 2))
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

/// The built web app. The saved tabs close only when it opens.
final web = p.join(root, 'build', 'web');

final server = AtodeServerHarness(
  root,
  serverEnvironment: {
    'ATODE_MAX_LINKS_PER_ACCOUNT': '$limit',
    'ATODE_WEB_DIR': web,
  },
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

/// Connects the extension to the server, or to [url] in front of it.
Future<void> connect([String? url]) async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-test="server-url"]');
  await ExtensionHarness.openTokenSection(options);
  for (final (selector, value) in [
    ('[data-test="server-url"]', url ?? server.url),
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

/// A server with the API of [server] and no web app: `GET /` gets 404.
Future<HttpServer> serverWithoutWebApp() async {
  final front = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final client = HttpClient();
  final target = Uri.parse(server.url);
  front.listen((request) async {
    final response = request.response;
    if (request.method == 'GET' && request.uri.path == '/') {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    final sent = await client.openUrl(
      request.method,
      target.resolveUri(request.uri),
    );
    request.headers.forEach((name, values) {
      if (name != 'host') sent.headers.set(name, values);
    });
    await sent.addStream(request);
    final answer = await sent.close();
    response.statusCode = answer.statusCode;
    answer.headers.forEach((name, values) {
      if (name != 'transfer-encoding' && name != 'content-encoding') {
        response.headers.set(name, values);
      }
    });
    response.contentLength = -1;
    await response.addStream(answer);
    return response.close();
  });
  return front;
}

/// The address of the web app with the session [name].
String sessionUrl(String name) =>
    '${server.url.replaceFirst(RegExp(r'/*$'), '')}/'
    '?tag=${Uri.encodeQueryComponent('session:$name')}#sessions';

/// Clicks the options [names] on the options page. Each click turns one
/// option on or off.
Future<void> toggleOptions(List<String> names) async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  for (final name in names) {
    final selector = '[data-test="$name"]';
    Future<bool> isOn() => options.evaluate<bool>(
      '(s) => document.querySelector(s).checked',
      args: [selector],
    );
    await options.waitForSelector(selector);
    final before = await isOn();
    await options.click(selector);
    await ExtensionHarness.eventually(
      () async => await isOn() != before,
      reason: 'The option $name did not change.',
    );
  }
  await options.close();
}

/// Sends [event] of the Chrome API to the listeners of the worker, with
/// the active tab of [window]. [first] is the argument before the tab.
Future<void> sendEvent(String event, int window, {Object? first}) =>
    chrome.inWorker<void>(
      '''async (event, windowId, first) => {
        const [tab] = await chrome.tabs.query({windowId, active: true});
        const target = event.split('.').reduce((o, k) => o[k], chrome);
        target.dispatch(...(first === null ? [tab] : [first, tab]));
      }''',
      [event, window, first],
    );

Future<void> closeWindow(int id) => chrome.inWorker<void>(
  'async (id) => { await chrome.windows.remove(id) }',
  [id],
);

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    if (!File(p.join(web, 'main.dart.js')).existsSync()) {
      fail('Run `mise run web:build` first: $web has no main.dart.js.');
    }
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
      await opened.popup.click('[data-action="save-tabs"]');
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
    'tabs with one tag, keeps the data of a link, and with the option '
    'closes nothing',
    skip: skip,
    () async {
      await toggleOptions(['keep-tabs']);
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

      // GH109-AC14 and AC13: the web app opens with the session, and the
      // same tab then shows all sessions.
      await opened.popup.click('[data-action="view-session"]');
      await ExtensionHarness.eventually(
        () async =>
            (await tabUrls(opened.window)).contains(sessionUrl('Taxes 2026')),
        reason: 'The web app did not open with the session.',
      );
      // The web app is in front now, and a click needs a visible page.
      await opened.popup.bringToFront();
      await opened.popup.click('[data-action="open-atode"]');
      await ExtensionHarness.eventually(
        () async =>
            (await tabUrls(opened.window))
                .any((url) => url.endsWith('/#sessions')),
        reason: 'The web app did not show all sessions.',
      );
      expect(await tabUrls(opened.window), hasLength(6));

      // The same address again loads the page again, so a second save with
      // the same name shows its new links.
      Future<Page> webApp() async => (await chrome.browser.pages).singleWhere(
        (page) => page.url?.endsWith('/#sessions') ?? false,
      );
      await (await webApp()).evaluate<void>('() => { window.oldPage = true }');
      await opened.popup.bringToFront();
      await opened.popup.click('[data-action="open-atode"]');
      await ExtensionHarness.eventually(() async {
        try {
          return !(await (await webApp()).evaluate<bool>(
            '() => window.oldPage === true',
          ));
        } on Exception {
          return false; // The page is between two documents.
        }
      }, reason: 'The web app did not load again.');

      // GH109-AC9 and AC10: the server lists the session, and it opens in a
      // new window, the archived link too.
      await opened.popup.bringToFront();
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
    'GH109-AC2, AC6, AC15, AC16: by default the saved tabs close, the '
    'session opens in the window, and the pinned tab stays',
    skip: skip,
    () async {
      await toggleOptions(['keep-tabs']);
      final four = chrome.pageUrl('gh109-four');
      final opened = await openWindow([one, 'chrome://version/', four]);
      await opened.popup.click('[data-action="save-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'Closed 1 tab.',
      );
      final states = await serverStates();
      final tags = states[normalizeUrl(one)]!.link.tags;
      expect(tags, [
        'session:Taxes 2026',
        matches(r'^session:\d{4}-\d{2}-\d{2}-\d{6}$'),
      ]);
      expect(states[normalizeUrl(four)]!.link.tags, [tags.last]);
      final left = await tabUrls(opened.window);
      expect(left, hasLength(4));
      expect(
        left,
        containsAll([
          one,
          'chrome://version/',
          sessionUrl(tags.last.substring('session:'.length)),
        ]),
      );
      expect(left, isNot(contains(four)));
      await closeWindow(opened.window);

      // With the option, the pinned tab closes too.
      await toggleOptions(['close-pinned']);
      final again = await openWindow([one, four]);
      await again.popup.type('[data-test="session-name"]', 'Pinned');
      await again.popup.click('[data-action="save-tabs"]');
      await waitForText(
        again.popup,
        '[data-test="session-notice"]',
        'Closed 2 tabs.',
      );
      final rest = await tabUrls(again.window);
      expect(rest, hasLength(2));
      expect(rest, contains(sessionUrl('Pinned')));
      await closeWindow(again.window);
      await toggleOptions(['close-pinned']);
    },
  );

  test(
    'GH109-AC17, AC18: the click option, the menu, and the shortcuts of the '
    'built worker save one tab or all tabs',
    skip: skip,
    () async {
      Future<String?> popupOfClick() => chrome.inWorker<String>(
        'async () => await chrome.action.getPopup({})',
      );
      expect(await popupOfClick(), endsWith('/index.html'));

      /// Opens a window with the new page [name] as its active tab.
      Future<int> windowWith(String name) async {
        final opened = await openWindow([one, chrome.pageUrl(name)]);
        await chrome.inWorker<void>(
          '''async (windowId) => {
            const tabs = await chrome.tabs.query({windowId});
            await chrome.tabs.update(tabs[1].id, {active: true});
          }''',
          [opened.window],
        );
        return opened.window;
      }

      Future<void> waitForLink(String name, Matcher tags) async {
        final key = normalizeUrl(chrome.pageUrl(name));
        await ExtensionHarness.eventually(
          () async => (await serverStates()).containsKey(key),
          reason: 'The page $name was not saved.',
        );
        expect((await serverStates())[key]!.link.tags, tags);
      }

      Future<void> waitForClosed(int window, String name) =>
          ExtensionHarness.eventually(
            () async => !(await tabUrls(window)).contains(chrome.pageUrl(name)),
            reason: 'The tab $name did not close.',
          );

      final session = contains(startsWith('session:'));

      // The shortcut for one tab saves it and closes nothing.
      var window = await windowWith('gh109-key-one');
      await sendEvent('commands.onCommand', window, first: 'save-tab');
      await waitForLink('gh109-key-one', isEmpty);
      expect(await tabUrls(window), contains(chrome.pageUrl('gh109-key-one')));
      await closeWindow(window);

      // The shortcut and the menu item for all tabs.
      window = await windowWith('gh109-key-all');
      await sendEvent('commands.onCommand', window, first: 'save-all-tabs');
      await waitForLink('gh109-key-all', session);
      await waitForClosed(window, 'gh109-key-all');
      await closeWindow(window);

      window = await windowWith('gh109-menu-all');
      await sendEvent(
        'contextMenus.onClicked',
        window,
        first: {'menuItemId': 'save-all-tabs'},
      );
      await waitForLink('gh109-menu-all', session);
      await waitForClosed(window, 'gh109-menu-all');
      await closeWindow(window);

      // The option removes the popup, and the click saves all tabs.
      await toggleOptions(['click-saves-all']);
      expect(await popupOfClick(), isEmpty);
      window = await windowWith('gh109-click');
      await sendEvent('action.onClicked', window);
      await waitForLink('gh109-click', session);
      await waitForClosed(window, 'gh109-click');
      await closeWindow(window);
      await toggleOptions(['click-saves-all']);
      expect(await popupOfClick(), endsWith('/index.html'));
    },
  );

  test(
    'GH109-AC25: the tabs stay open when the server has no web app',
    skip: skip,
    () async {
      final front = await serverWithoutWebApp();
      addTearDown(() => front.close(force: true));
      await connect('http://localhost:${front.port}/');
      final page = chrome.pageUrl('gh109-no-web-app');
      final opened = await openWindow([one, page]);
      await opened.popup.type('[data-test="session-name"]', 'No app');
      await opened.popup.click('[data-action="save-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        'so the tabs stay open',
      );
      expect(await tabUrls(opened.window), containsAll([one, page]));
      expect((await serverStates())[normalizeUrl(page)]!.link.tags, [
        'session:No app',
      ]);
      await closeWindow(opened.window);
      await connect();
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
      await opened.popup.click('[data-action="save-tabs"]');
      await waitForText(
        opened.popup,
        '[data-test="session-notice"]',
        '1 tab is not saved and stays open. The server did not answer.',
      );
      expect(await tabUrls(opened.window), contains(five));
      expect(await chrome.waitingLinks(), isEmpty);

      // Leave room for one more link.
      await server.start();
      final free = limit - 1 - (await serverStates()).length;
      final client = server.client();
      for (final start in [0, 100]) {
        await client.link.save([
          for (var i = start; i < start + 100 && i < free; i++)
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
      await full.popup.click('[data-action="save-tabs"]');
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
