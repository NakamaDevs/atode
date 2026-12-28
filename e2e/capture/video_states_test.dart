/// GH170-AC1 to AC3: captures the real states of the extension and the web
/// app for the product video.
///
/// `mise run extension:video-states` runs this file; `mise run e2e` and
/// `verify` do not. It loads the exact Store ZIP in one new headless Chrome,
/// against a local Atode server with a new database, a stub GitHub, and
/// synthetic data. Each state comes from a real action: typed keys, a real
/// click, and the tabs that Chrome then has. The files go to
/// `ATODE_VIDEO_OUT`, which is not in the repository.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/store_demo.dart';
import 'package:atode_e2e/store_images.dart';
import 'package:atode_e2e/store_zip.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// The session of the video, and its tabs: 12 pages of the Store images.
const session = 'Reading for Sunday';
final videoTabs = [
  for (final one in links.take(5)) (one.url, one.title),
  ...tabs,
  for (final one in links.skip(links.length - 2)) (one.url, one.title),
];

/// The links that the account has before the video starts.
final before = links.sublist(5, links.length - 2);

/// The scale of the popup captures, so that a zoom stays sharp.
const popupPixels = 4;

void main() {
  test('GH170-AC1: capture each state of the video', () async {
    if ((Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty) {
      fail('ATODE_E2E_SERVER_URL is set. The capture uses a local server.');
    }
    final target = Platform.environment['ATODE_VIDEO_OUT'] ?? '';
    if (target.isEmpty) fail('Set ATODE_VIDEO_OUT to a folder.');
    final web = p.join(root, 'build', 'web');
    if (!File(p.join(web, 'main.dart.js')).existsSync()) {
      fail('Run `mise run web:build` first: $web has no main.dart.js.');
    }
    expect(videoTabs, hasLength(12));
    expect({for (final (url, _) in videoTabs) url}, hasLength(12));

    final build = await unpack(checkedStoreZip(pubspecVersion()));
    addTearDown(() => build.deleteSync(recursive: true));
    final chrome = ExtensionHarness(root, buildDir: build.path);
    await chrome.setUp();
    addTearDown(chrome.tearDown);
    expect(chrome.manifest['name'], 'Atode');

    final github = await StubGitHub.start()
      ..userId = 1
      ..login = login;
    addTearDown(github.close);
    final server = AtodeServerHarness(
      root,
      environment: const {},
      serverEnvironment: {
        ...github.serverEnvironment,
        'ATODE_OWNER_GITHUB_LOGIN': login,
        'ATODE_ALLOWED_GITHUB_IDS': '1',
        'ATODE_EXTENSION_IDS': chrome.extensionId,
        'ATODE_WEB_DIR': web,
      },
    );
    await server.setUp();
    addTearDown(server.tearDown);
    await server.start();

    final files = <String, List<int>>{};
    final boxes = <String, List<num>>{};

    Future<void> light(Page page) =>
        page.devTools.client.send('Emulation.setEmulatedMedia', {
          'features': [
            {'name': 'prefers-color-scheme', 'value': 'light'},
          ],
        });

    /// Takes the state [name] of [page] as it is, after the text check.
    Future<void> capture(Page page, String name) async {
      await page.evaluate<void>('''async () => {
        await document.fonts.ready;
        await new Promise((done) => requestAnimationFrame(
          () => requestAnimationFrame(() => done())));
      }''');
      final text = await page.evaluate<String>(
        '''() => [document.body.innerText,
          ...[...document.querySelectorAll('input:not([type=password])')]
            .map((i) => i.value)].join('\\n')''',
      );
      expect(storeTextFindings(text), isEmpty, reason: name);
      files['$name.png'] = await page.screenshot(captureBeyondViewport: false);
    }

    /// Keeps the place of [selector] as `[x, y, width, height]` in CSS px.
    Future<void> box(Page page, String name, String selector) async {
      final found = await page.evaluate<List<dynamic>>(
        '''(selector) => {
          const r = document.querySelector(selector).getBoundingClientRect();
          return [r.x, r.y, r.width, r.height];
        }''',
        args: [selector],
      );
      boxes[name] = found.cast<num>();
    }

    Future<void> waitForText(Page page, String selector, String text) =>
        ExtensionHarness.eventually(
          () async =>
              (await page.evaluate<String?>(
                '(s) => document.querySelector(s)?.textContent ?? null',
                args: [selector],
              ))?.contains(text) ??
              false,
          timeout: const Duration(seconds: 40),
          reason: 'Expected "$text" in $selector.',
        );

    Future<List<String>> urlsOf(int window) async => [
      ...(await chrome.inWorker<List<dynamic>>(
        '''async (windowId) => (await chrome.tabs.query({windowId}))
          .map((tab) => tab.pendingUrl || tab.url)''',
        [window],
      ))!.cast<String>(),
    ];

    Future<List<int>> windows() async => [
      ...(await chrome.inWorker<List<dynamic>>(
        'async () => (await chrome.windows.getAll()).map((w) => w.id)',
      ))!.map((id) => (id as num).toInt()),
    ];

    // --- The sign-in of the extension and of the web app --------------------

    final options = await chrome.browser.newPage();
    await options.setViewport(const DeviceViewport(width: 800, height: 1400));
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    await signInWithStub(chrome, options, server.url);
    await waitForText(options, '[data-test="signed-in-as"]', login);
    await options.close();

    final account = await chrome.browser.newPage();
    await account.goto(server.url, wait: Until.networkIdle);
    await account.waitForSelector('[data-test="sign-in"], [data-test="login"]');
    if (await account.$OrNull('[data-test="sign-in"]') != null) {
      await Future.wait([
        account.waitForNavigation(wait: Until.networkIdle),
        account.click('[data-action="sign-in"]'),
      ]);
      await account.waitForSelector('[data-test="login"]');
    }
    // An open tab of the web app would show the session in its own window.
    await account.goto('about:blank');
    await seedLinks(server, before);

    // --- The window with 12 tabs --------------------------------------------

    final windowId = (await chrome.inWorker<num>(
      '''async (count) => {
        const url = Array.from({length: count}, (_, i) => `about:blank#\${i}`);
        return (await chrome.windows.create({url})).id;
      }''',
      [videoTabs.length],
    ))!.toInt();
    for (final (index, (url, title)) in videoTabs.indexed) {
      Page? tab;
      await ExtensionHarness.eventually(() async {
        for (final page in await chrome.browser.pages) {
          if (page.url == 'about:blank#$index') tab = page;
        }
        return tab != null;
      }, reason: 'Tab $index did not open.');
      await tab!.setRequestInterception(true);
      tab!.onRequest.listen(
        (request) => request.respond(
          status: 200,
          contentType: 'text/html; charset=utf-8',
          body: '<!doctype html><title>${htmlEscape.convert(title)}</title>',
        ),
      );
      await tab!.goto(url);
    }

    // --- The popup: a typed name, and "Save all tabs" -----------------------

    Future<Page> openPopup() async {
      final popup = await chrome.browser.newPage();
      await popup.setViewport(
        const DeviceViewport(
          width: popupWidth,
          height: popupHeight,
          deviceScaleFactor: popupPixels,
        ),
      );
      await popup.evaluateOnNewDocument(asToolbarPopup, args: [windowId]);
      await popup.goto(chrome.extensionUrl('index.html'));
      await light(popup);
      await popup.waitForSelector('[data-test="link-row"]');
      await popup.waitForSelector('[data-action="save-page"]');
      await waitForText(popup, '.account', login);
      // The toolbar popup is not a tab of the window that it saves.
      await chrome.inWorker<void>(
        '''async (windowId, popup) => {
          const other = (await chrome.windows.getAll())
            .find((one) => one.id !== windowId);
          const tabs = await chrome.tabs.query({windowId});
          for (const tab of tabs.filter((one) => one.url === popup)) {
            await chrome.tabs.move(tab.id, {windowId: other.id, index: -1});
          }
        }''',
        [windowId, chrome.extensionUrl('index.html')],
      );
      await popup.bringToFront();
      return popup;
    }

    var popup = await openPopup();
    const nameField = '[data-test="session-name"]';
    const saveTabs = '[data-action="save-tabs"]';
    await box(popup, 'name', nameField);
    await box(popup, 'saveTabs', saveTabs);
    await capture(popup, 'popup-name-00');
    await popup.click(nameField);
    for (var i = 0; i < session.length; i++) {
      await popup.keyboard.type(session[i]);
      expect(
        await popup.evaluate<String>(
          '(s) => document.querySelector(s).value',
          args: [nameField],
        ),
        session.substring(0, i + 1),
      );
      await capture(popup, 'popup-name-${'${i + 1}'.padLeft(2, '0')}');
    }
    await popup.hover(saveTabs);
    await capture(popup, 'popup-save-hover');
    await popup.click(saveTabs);

    // The default options: the web app opens, and the 12 tabs close.
    final sessionUrl =
        '${server.url}?tag=${Uri.encodeQueryComponent('session:$session')}'
        '#sessions';
    await ExtensionHarness.eventually(
      () async {
        final open = await urlsOf(windowId);
        return open.length == 1 && open.single == sessionUrl;
      },
      timeout: const Duration(seconds: 60),
      reason: 'The 12 tabs did not close, or the web app did not open.',
    );
    await waitForText(
      popup,
      '[data-test="session-notice"]',
      'Saved 12 tabs as "$session". Closed 12 tabs.',
    );
    await popup.close();

    // --- The web app with the session ---------------------------------------

    final app = (await chrome.browser.pages).firstWhere(
      (page) => page.url == sessionUrl,
    );
    await light(app);
    for (final (name, width, height) in [
      ('web-wide', 1100, 620),
      ('web-square', 600, 520),
    ]) {
      await app.bringToFront();
      await app.setViewport(
        DeviceViewport(width: width, height: height, deviceScaleFactor: 3),
      );
      await waitForText(app, 'body', session);
      await waitForText(app, 'body', videoTabs.first.$2);
      await app.mouse.move(const Point(0, 0));
      await capture(app, name);
    }

    // --- The popup: "Open 12 tabs" ------------------------------------------

    popup = await openPopup();
    await box(popup, 'sessions', '[data-action="sessions"]');
    await popup.click('[data-action="sessions"]');
    final row = '[data-test="session-row"][data-tag="session:$session"]';
    final open = '$row [data-action="open-session"]';
    await popup.waitForSelector(open);
    await waitForText(popup, open, 'Open 12 tabs');
    await popup.mouse.move(const Point(0, 0));
    await box(popup, 'openTabs', open);
    await capture(popup, 'popup-sessions');
    await popup.hover(open);
    await capture(popup, 'popup-open-hover');
    final known = await windows();
    await popup.click(open);
    await ExtensionHarness.eventually(
      () async {
        final added = (await windows()).where((id) => !known.contains(id));
        if (added.length != 1) return false;
        final urls = await urlsOf(added.single);
        return urls.length == 12 &&
            urls.toSet().containsAll([for (final (url, _) in videoTabs) url]);
      },
      timeout: const Duration(seconds: 40),
      reason: 'One new window with the 12 tabs did not open.',
    );

    // --- The files ----------------------------------------------------------

    final out = Directory(target)..createSync(recursive: true);
    files.forEach(
      (name, bytes) => File(p.join(out.path, name)).writeAsBytesSync(bytes),
    );
    File(p.join(out.path, 'states.json')).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'version': pubspecVersion(),
        'popup': [popupWidth, popupHeight],
        'session': session,
        'tabs': [
          for (final (url, title) in videoTabs)
            {'host': Uri.parse(url).host, 'title': title},
        ],
        'boxes': boxes,
      }),
    );
    for (final (from, to) in [
      ('fonts/Inter-Medium.ttf', 'Inter-Medium.ttf'),
      ('fonts/Inter-SemiBold.ttf', 'Inter-SemiBold.ttf'),
      ('icons/atode-128.png', 'atode-128.png'),
    ]) {
      File(p.join(build.path, from)).copySync(p.join(out.path, to));
    }
    printOnFailure(server.log);
  });
}
