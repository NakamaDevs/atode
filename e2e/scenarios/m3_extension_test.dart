/// M3 end-to-end checks. `mise run e2e` builds the extension first.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:puppeteer/protocol/target.dart' show TargetInfo;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final buildDir = p.join(root, 'apps', 'chrome_extension', 'build');

/// The start of the storage key of each link (GH-76).
const linkKeyPrefix = 'atode.link/';

late Browser browser;
late HttpServer server;
late String extensionId;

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

/// The extension's live worker targets, asked from Chrome.
///
/// `browser.targets` can still list a worker that Chrome has stopped.
Future<List<Map<String, dynamic>>> liveWorkers() async {
  final reply = await browser.connection.send('Target.getTargets', {});
  return [
    for (final info in reply['targetInfos'] as List)
      if (info['type'] == 'service_worker' &&
          (info['url'] as String).startsWith(
            'chrome-extension://$extensionId/',
          ))
        (info as Map).cast<String, dynamic>(),
  ];
}

/// Sessions by target id. puppeteer does not export its `Session` type.
final _sessions = <String, dynamic>{};

/// Runs the JS [function] with [args] in the extension worker and returns
/// its value.
///
/// It uses a raw DevTools session instead of puppeteer's `Worker`. In
/// puppeteer 3.29.0, `Worker` throws "Future already completed" when the
/// worker restarts, because it completes its context completer for every
/// execution context.
Future<T?> inWorker<T>(String function, [List<Object?> args = const []]) async {
  List<Map<String, dynamic>> workers = [];
  for (var i = 0; i < 100 && workers.isEmpty; i++) {
    workers = await liveWorkers();
    if (workers.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  expect(workers, isNotEmpty, reason: 'The extension worker is not running.');
  final id = workers.first['targetId'] as String;
  final session = _sessions[id] ??= await browser.connection.createSession(
    TargetInfo.fromJson(workers.first),
    // Marks the session as ours, so puppeteer's target manager keeps it.
    isAutoAttachEmulated: false,
  );
  final reply = await (session.send('Runtime.evaluate', {
    'expression': '($function)(...${jsonEncode(args)})',
    'awaitPromise': true,
    'returnByValue': true,
  }) as Future<Map<String, dynamic>>);
  if (reply['exceptionDetails'] != null) {
    throw StateError('Worker evaluation failed: ${reply['exceptionDetails']}');
  }
  return (reply['result'] as Map)['value'] as T?;
}

/// Saves [page] through the worker hook, as the toolbar button would.
///
/// Returns the tab id and the badge text after the save. [url] replaces the
/// page url, to test a tab the extension must refuse.
Future<Map<String, Object?>> saveThroughWorker(Page page, {String? url}) async {
  await page.bringToFront();
  final result = await inWorker<Map<dynamic, dynamic>>(
    '''async (url, title) => {
      const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
      await globalThis.atodeSaveTab({id: tab.id, url, title});
      return {tabId: tab.id, badge: await chrome.action.getBadgeText({tabId: tab.id})};
    }''',
    [url ?? page.url, await page.title],
  );
  return result!.cast<String, Object?>();
}

Future<Map<String, Object?>> storedLinks() async {
  final stored = await inWorker<Map<dynamic, dynamic>>(
    '''async (prefix) => {
        const all = await chrome.storage.local.get(null);
        const links = {};
        for (const [key, value] of Object.entries(all)) {
          if (key.startsWith(prefix)) links[key.slice(prefix.length)] = value;
        }
        return links;
      }''',
    [linkKeyPrefix],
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
      final pubspec = File(
        p.join(root, 'apps', 'chrome_extension', 'pubspec.yaml'),
      ).readAsStringSync();
      expect(
        manifest['version'],
        RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)![1],
      );
      expect((manifest['permissions']! as List).toSet(), {
        'storage',
        // A library of 150,000 links is more than 10 MiB (GH-76).
        'unlimitedStorage',
        'alarms',
        'contextMenus',
        'activeTab',
        // The sign-in window (GH53-AC31).
        'identity',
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

  test('M3-AC7: a message wakes a stopped worker with its listeners', () async {
    expect(await inWorker<bool>('() => true'), isTrue, reason: 'worker up');
    // A DevTools session left on the worker keeps Chrome from starting it
    // again (checked by hand: sendMessage then never answers). Detach first.
    for (final session in _sessions.values) {
      await (session.detach() as Future<void>);
    }
    _sessions.clear();
    final page = await browser.newPage();
    final serviceWorkers = page.devTools.serviceWorker;
    await serviceWorkers.enable();
    await serviceWorkers.stopAllWorkers();
    for (var i = 0; i < 50 && (await liveWorkers()).isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(await liveWorkers(), isEmpty, reason: 'worker stopped');

    // A runtime message from an extension page is a real event: Chrome must
    // start the worker, and the worker must have registered its listener.
    final popup = await openPopup();
    final reply = await popup.evaluate<Map<dynamic, dynamic>>(
      '() => chrome.runtime.sendMessage({type: "ping"})',
    );
    expect(reply, containsPair('error', contains('ping')));
    await popup.close();

    expect(await liveWorkers(), isNotEmpty, reason: 'the message woke it');
    final listening = await inWorker<bool>(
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

    // chrome.tabs.create sets no opener, so wait for a tab that is new.
    final before = browser.targets.toSet();
    final opened = browser.waitForTarget(
      (t) => t.url == pageUrl('a') && t.type == 'page' && !before.contains(t),
    );
    await clickAction(popup, pageUrl('a'), 'open');
    await (await opened).page.then((tab) => tab.close());
    // The new tab took focus. Background pages throttle animation frames,
    // which puppeteer's waits poll on.
    await popup.bringToFront();

    await clickAction(popup, pageUrl('b'), 'archive');
    await popup.waitForFunction(
      '() => document.querySelectorAll(\'[data-test="link-row"]\').length === 1',
    );
    expect(
      (await storedLinks())[pageUrl('b')]! as Map,
      containsPair('archivedAt', isNotNull),
    );

    // GH69-AC13: the popup only archives. It has no Delete.
    expect(await popup.$OrNull('[data-action="delete"]'), isNull);
    await clickAction(popup, pageUrl('a'), 'archive');
    await popup.waitForSelector('[data-test="empty"]');
    expect((await storedLinks()).keys.toSet(), {pageUrl('a'), pageUrl('b')});
    await popup.close();
  });
}
