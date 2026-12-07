/// M3 end-to-end checks. `mise run e2e` builds the extension first.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final buildDir = p.join(root, 'apps', 'chrome_extension', 'build');
const storageKey = 'atode.links.v1';

late Browser browser;
late HttpServer server;
late String extensionId;
late Worker worker;

String chromePath() =>
    Platform.environment['CHROME_EXECUTABLE'] ??
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

String pageUrl(String name) => 'http://127.0.0.1:${server.port}/$name';

/// Serves `/name` as a page with the title `Atode E2E name`.
Future<HttpServer> serve() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    final name = request.uri.path.replaceAll('/', '');
    request.response
      ..headers.contentType = ContentType.html
      ..write('<!doctype html><title>Atode E2E $name</title><p>$name</p>');
    request.response.close();
  });
  return server;
}

Future<Worker> serviceWorker() async {
  final target = await browser.waitForTarget(
    (t) =>
        t.type == 'service_worker' &&
        t.url.startsWith('chrome-extension://$extensionId/'),
    timeout: const Duration(seconds: 20),
  );
  return (await target.worker)!;
}

/// Saves [page] through the worker hook, as the toolbar button would.
///
/// Returns the tab id and the badge text after the save. [url] replaces the
/// page url, to test a tab the extension must refuse.
Future<Map<String, Object?>> saveThroughWorker(Page page, {String? url}) async {
  await page.bringToFront();
  final result = await worker.evaluate<Map<dynamic, dynamic>>(
    '''async (url, title) => {
      const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
      await globalThis.atodeSaveTab({id: tab.id, url, title});
      return {tabId: tab.id, badge: await chrome.action.getBadgeText({tabId: tab.id})};
    }''',
    args: [url ?? page.url, await page.title],
  );
  return result!.cast<String, Object?>();
}

Future<Map<String, Object?>> storedLinks() async {
  final stored = await worker.evaluate<Map<dynamic, dynamic>>(
    'async (key) => (await chrome.storage.local.get(key))[key] ?? {}',
    args: [storageKey],
  );
  return stored!.cast<String, Object?>();
}

Future<Page> openPopup() async {
  final popup = await browser.newPage();
  await popup.goto('chrome-extension://$extensionId/index.html');
  await popup.waitForSelector('[data-test="link-row"], [data-test="empty"]');
  return popup;
}

Future<List<ElementHandle>> rows(Page popup) =>
    popup.$$('[data-test="link-row"]');

Future<void> clickAction(Page popup, String url, String action) async {
  await popup.click(
    '[data-test="link-row"][data-url="$url"] '
    '[data-action="$action"]',
  );
}

void main() {
  setUpAll(() async {
    expect(
      File(p.join(buildDir, 'manifest.json')).existsSync(),
      isTrue,
      reason: 'Run mise run extension:build first ($buildDir).',
    );
    server = await serve();
    browser = await puppeteer.launch(
      executablePath: chromePath(),
      headless: true,
      enableExtensions: true,
    );
    extensionId = await browser.installExtension(buildDir);
    worker = await serviceWorker();
  });

  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  test(
    'M3-AC11: Chrome installs the build and its manifest is minimal',
    () async {
      final manifest = jsonDecode(
        File(p.join(buildDir, 'manifest.json')).readAsStringSync(),
      ) as Map<String, Object?>;
      expect(manifest['manifest_version'], 3);
      expect(manifest['version'], '0.1.0');
      expect((manifest['permissions']! as List).toSet(), {
        'storage',
        'contextMenus',
        'activeTab',
      });
      expect(manifest.containsKey('host_permissions'), isFalse);
      expect((await browser.extensions).keys, contains(extensionId));
      final inlineScript = RegExp(
        r'<script(?![^>]*\bsrc=)[^>]*>',
        caseSensitive: false,
      );
      for (final html
          in Directory(buildDir)
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.html'))) {
        expect(
          inlineScript.hasMatch(html.readAsStringSync()),
          isFalse,
          reason: html.path,
        );
      }
    },
  );

  test('M3-AC9: the popup shows the empty state', () async {
    final popup = await openPopup();
    expect(await popup.content, contains('No links saved yet.'));
    await popup.close();
  });

  test(
    'M3-AC4 and M3-AC8: a save through the worker stores the page',
    () async {
      final page = await browser.newPage();
      await page.goto(pageUrl('a'));
      final result = await saveThroughWorker(page);
      expect(result['badge'], '✓');
      final stored = await storedLinks();
      expect(stored.keys, [pageUrl('a')]);
      final link = stored[pageUrl('a')]! as Map;
      expect(link['title'], 'Atode E2E a');
      expect(link['source'], 'chromeExtension');
    },
  );

  test('M3-AC13: two saves of one page leave one popup entry', () async {
    final page = await browser.newPage();
    await page.goto('${pageUrl('a')}#again');
    final result = await saveThroughWorker(page);
    expect(result['badge'], '=');
    expect(await storedLinks(), hasLength(1));
    final popup = await openPopup();
    final found = await rows(popup);
    expect(found, hasLength(1));
    final text = await found.single.evaluate<String>('e => e.textContent');
    expect(text, allOf(contains('Atode E2E a'), contains('127.0.0.1')));
    await popup.close();
  });

  test('M3-AC6: a chrome:// tab is refused', () async {
    final page = await browser.newPage();
    await page.goto(pageUrl('refused'));
    final result = await saveThroughWorker(page, url: 'chrome://extensions');
    expect(result['badge'], '!');
    expect(await storedLinks(), hasLength(1));
  });

  test('M3-AC7: the listeners come back after a worker restart', () async {
    final page = await browser.newPage();
    final serviceWorkers = page.devTools.serviceWorker;
    await serviceWorkers.enable();
    await serviceWorkers.stopAllWorkers();
    await browser
        .waitForTarget(
          (t) => t.type == 'service_worker' && t.url.contains(extensionId),
          timeout: const Duration(seconds: 1),
        )
        .then((_) => null, onError: (_) => null);
    await serviceWorkers.startWorker('chrome-extension://$extensionId/');
    worker = await serviceWorker();
    final listening = await worker.evaluate<bool>(
      '() => chrome.runtime.onMessage.hasListeners() && '
      'chrome.contextMenus.onClicked.hasListeners()',
    );
    expect(listening, isTrue);
    await page.goto(pageUrl('b'));
    expect((await saveThroughWorker(page))['badge'], '✓');
    expect(await storedLinks(), hasLength(2));
  });

  test('M3-AC10: open, mark read, archive, and delete from the popup', () async {
    final popup = await openPopup();
    expect(await rows(popup), hasLength(2));

    await clickAction(popup, pageUrl('a'), 'read');
    await popup.waitForSelector(
      '[data-test="link-row"][data-url="${pageUrl('a')}"] [data-action="unread"]',
    );
    expect(
      (await storedLinks())[pageUrl('a')]! as Map,
      containsPair('readAt', isNotNull),
    );

    final opened = browser.waitForTarget(
      (t) => t.url == pageUrl('a') && t.type == 'page' && t.opener != null,
    );
    await clickAction(popup, pageUrl('a'), 'open');
    await opened;

    await clickAction(popup, pageUrl('b'), 'archive');
    await popup.waitForFunction(
      '() => document.querySelectorAll(\'[data-test="link-row"]\').length === 1',
    );
    expect(
      (await storedLinks())[pageUrl('b')]! as Map,
      containsPair('archivedAt', isNotNull),
    );

    await clickAction(popup, pageUrl('a'), 'delete');
    await popup.waitForSelector('[data-test="empty"]');
    expect((await storedLinks()).keys, [pageUrl('b')]);
    await popup.close();
  });
}
