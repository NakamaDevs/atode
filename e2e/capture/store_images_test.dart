/// GH84-AC6: makes the Chrome Web Store images in
/// `apps/chrome_extension/store/images/`.
///
/// `mise run extension:store-images` runs this file; `mise run e2e` and
/// `verify` do not. It loads the exact Store ZIP in one new headless Chrome,
/// against a local Atode server with a new database, a stub GitHub, and
/// synthetic data. It never uses a deployed server.
///
/// Each picture is a capture of the real popup or options page. A second
/// page puts it next to a headline. The files replace the old ones only
/// after each image passed its checks.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';
import 'dart:math';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/screenshot_text.dart';
import 'package:atode_e2e/store_demo.dart';
import 'package:atode_e2e/store_images.dart';
import 'package:atode_e2e/store_zip.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// How much larger than in Chrome the popup shows.
const popupScale = 1.3;

/// The space for a picture in an image of 800 px.
const pictureHeight = 736;

void main() {
  test('GH84-AC6: make each Store image from the Store ZIP', () async {
    if ((Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty) {
      fail('ATODE_E2E_SERVER_URL is set. The capture uses a local server.');
    }
    final work = Directory.systemTemp.createTempSync('atode-store-images-');
    addTearDown(() => work.deleteSync(recursive: true));
    final build = await unpack(checkedStoreZip(pubspecVersion()));
    addTearDown(() => build.deleteSync(recursive: true));

    // Chrome first: the server must allow the ID of this load.
    final chrome = ExtensionHarness(root, buildDir: build.path);
    await chrome.setUp();
    addTearDown(chrome.tearDown);
    expect(chrome.manifest['name'], 'Atode');
    expect(chrome.manifest['version'], pubspecVersion());

    final github = await StubGitHub.start()
      ..userId = 1
      ..login = login;
    addTearDown(github.close);
    final server = AtodeServerHarness(
      root,
      // An empty environment: the harness cannot pick a deployed server.
      environment: const {},
      serverEnvironment: {
        ...github.serverEnvironment,
        'ATODE_OWNER_GITHUB_LOGIN': login,
        'ATODE_ALLOWED_GITHUB_IDS': '1',
        'ATODE_EXTENSION_IDS': chrome.extensionId,
      },
    );
    await server.setUp();
    addTearDown(server.tearDown);
    await server.start();

    final pictures = <StorePicture, String>{};
    final texts = <StorePicture, String>{};

    Future<void> scheme(Page page, String value) =>
        page.devTools.client.send('Emulation.setEmulatedMedia', {
          'features': [
            {'name': 'prefers-color-scheme', 'value': value},
          ],
        });

    /// Takes [picture] of the top of [page], down to the last element of
    /// [ends] that fits in [maxHeight], plus [padding].
    Future<void> capture(
      Page page,
      StorePicture picture, {
      required int width,
      required String ends,
      required int maxHeight,
      required int padding,
      double? scale,
    }) async {
      await page.bringToFront();
      await page.setViewport(DeviceViewport(width: width, height: maxHeight));
      await page.evaluate<void>('''async () => {
        document.activeElement?.blur();
        window.scrollTo(0, 0);
        await document.fonts.ready;
        await new Promise(requestAnimationFrame);
      }''');
      final height = (await page.evaluate<num>(
        '''(ends, max) => Math.max(0, ...[...document.querySelectorAll(ends)]
          .map((e) => Math.ceil(e.getBoundingClientRect().bottom))
          .filter((bottom) => bottom <= max))''',
        args: [ends, maxHeight - padding],
      )).toInt();
      expect(height, greaterThan(200), reason: '$picture');
      final shown = scale ?? min(1.25, pictureHeight / (height + padding));
      await page.setViewport(
        DeviceViewport(
          width: width,
          height: height + padding,
          deviceScaleFactor: shown,
        ),
      );
      await page.mouse.move(const Point(0, 0));
      await page.evaluate<void>(
        '() => new Promise((done) => requestAnimationFrame('
        '() => requestAnimationFrame(() => done())))',
      );
      final name = 'picture-${picture.name}.png';
      File(
        p.join(work.path, name),
      ).writeAsBytesSync(await page.screenshot(captureBeyondViewport: false));
      pictures[picture] = name;
      texts[picture] = await page.evaluate<String>('''() => {
          const shows = (box) => box.width > 0 && box.top < innerHeight;
          const lines = [];
          const walker =
            document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
          while (walker.nextNode()) {
            const range = document.createRange();
            range.selectNodeContents(walker.currentNode);
            const text = walker.currentNode.data.trim();
            if (text && shows(range.getBoundingClientRect())) lines.push(text);
          }
          for (const i of document.querySelectorAll(
              'input:not([type=password]):not([type=checkbox])')) {
            if (shows(i.getBoundingClientRect())) {
              lines.push(i.value || i.placeholder);
            }
          }
          return lines.join('\\n');
        }''');
    }

    Future<void> capturePopup(Page page, StorePicture picture) => capture(
      page,
      picture,
      width: popupWidth,
      ends: '[data-test="link-row"], [data-test="session-row"]',
      maxHeight: popupHeight,
      padding: 0,
      scale: popupScale,
    );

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

    Future<Page> openPopup({int? window}) async {
      final popup = await chrome.browser.newPage();
      await popup.setViewport(
        const DeviceViewport(width: popupWidth, height: popupHeight),
      );
      await popup.evaluateOnNewDocument(asToolbarPopup, args: [window]);
      await popup.goto(chrome.extensionUrl('index.html'));
      await popup.waitForSelector('[data-test="link-row"]');
      await popup.waitForSelector('[data-action="save-page"]');
      await waitForText(popup, '.account', login);
      return popup;
    }

    // --- The options page before the sign-in, with the default server ------

    final options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="disclosure"]');
    await scheme(options, 'light');
    await capture(
      options,
      StorePicture.options,
      width: 592,
      ends: '[data-action="sign-in"]',
      maxHeight: 900,
      padding: 14,
    );

    // The saved tabs stay open, so the popup stays open too.
    await options.setViewport(const DeviceViewport(width: 800, height: 1400));
    await options.click('[data-test="keep-tabs"]');

    // --- The sign-in with the stub GitHub -----------------------------------

    await signInWithStub(chrome, options, server.url);
    await waitForText(options, '[data-test="signed-in-as"]', login);
    await options.close();

    // --- The links of the account -------------------------------------------

    await seedLinks(server, links);

    // --- The popup: Saved links and Sessions --------------------------------

    final popup = await openPopup();
    await scheme(popup, 'light');
    for (final one in links.where((one) => one.read)) {
      final row = '[data-test="link-row"][data-url="${one.url}"]';
      await popup.bringToFront();
      await popup.click('$row [data-action="read"]');
      await popup.waitForSelector('$row.read');
    }
    await capturePopup(popup, StorePicture.popup);
    await scheme(popup, 'dark');
    await capturePopup(popup, StorePicture.popupDark);
    await scheme(popup, 'light');
    await popup.click('[data-action="sessions"]');
    await popup.waitForSelector('[data-test="session-row"]');
    await waitForText(popup, '.headline', '4');
    await capturePopup(popup, StorePicture.sessions);
    await popup.close();

    // --- "Save all tabs" ----------------------------------------------------

    final windowId = (await chrome.inWorker<num>(
      '''async (count) => {
        const url = Array.from({length: count}, (_, i) => `about:blank#\${i}`);
        return (await chrome.windows.create({url})).id;
      }''',
      [tabs.length],
    ))!.toInt();
    for (final (index, (url, title)) in tabs.indexed) {
      Page? tab;
      await ExtensionHarness.eventually(() async {
        for (final page in await chrome.browser.pages) {
          if (page.url == 'about:blank#$index') tab = page;
        }
        return tab != null;
      }, reason: 'Tab $index did not open.');
      // No name of .example has an address: the test answers for the site.
      await tab!.setRequestInterception(true);
      tab!.onRequest.listen(
        (request) => request.respond(
          status: 200,
          contentType: 'text/html; charset=utf-8',
          body: '<!doctype html><title>$title</title><h1>$title</h1>',
        ),
      );
      await tab!.goto(url);
    }
    final saving = await openPopup(window: windowId);
    // The toolbar popup is not a tab, so this one leaves the window that it
    // saves. If not, the result counts it as a tab that cannot be saved.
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
    await scheme(saving, 'light');
    await saving.bringToFront();
    await saving.type('[data-test="session-name"]', sessionName);
    await saving.click('[data-action="save-tabs"]');
    await waitForText(
      saving,
      '[data-test="session-notice"]',
      'Saved ${tabs.length} tabs as "$sessionName".',
    );
    expect(
      await saving.evaluate<String>(
        '() => document.querySelector(\'[data-test="session-notice"]\')'
        '.textContent',
      ),
      isNot(contains('Skipped')),
    );
    await waitForText(saving, '.stories', tabs.first.$2);
    await capturePopup(saving, StorePicture.savedTabs);
    await saving.close();

    // --- The images ---------------------------------------------------------

    File(p.join(build.path, 'atode.css'))
        .copySync(p.join(work.path, 'atode.css'));
    for (final folder in ['fonts', 'icons']) {
      Directory(p.join(work.path, folder)).createSync();
      for (final file in Directory(
        p.join(build.path, folder),
      ).listSync().whereType<File>()) {
        file.copySync(p.join(work.path, folder, p.basename(file.path)));
      }
    }
    final done = <String, List<int>>{};
    final shown = <String, String>{};
    for (final image in storeImages) {
      final page = await chrome.browser.newPage();
      await page.setViewport(
        DeviceViewport(width: image.width, height: image.height),
      );
      await scheme(page, image.dark ? 'dark' : 'light');
      final html = File(p.join(work.path, '${image.file}.html'))
        ..writeAsStringSync(
          storeImagePage(image, picture: pictures[image.picture]),
        );
      await page.goto('${html.uri}', wait: Until.networkIdle);
      final state = await page.evaluate<Map<String, dynamic>>('''async () => {
        await document.fonts.ready;
        const line = document.querySelector('.line').getBoundingClientRect();
        const shot = document.querySelector('.shot')?.getBoundingClientRect();
        return {
          font: document.fonts.check('600 40px Inter'),
          images: [...document.images].every((i) => i.naturalWidth > 0),
          apart: !shot || line.right <= shot.left,
          inside: !shot || (shot.top >= 0 && shot.right <= innerWidth),
        };
      }''');
      final places = await page.evaluate<String>(
        '''() => JSON.stringify([innerWidth, innerHeight,
          ...[...document.querySelectorAll('body, .line, .shot')].map((e) => {
            const r = e.getBoundingClientRect();
            return [e.className, r.left, r.top, r.right, r.bottom];
          })])''',
      );
      expect(state, {
        'font': true,
        'images': true,
        'apart': true,
        'inside': true,
      }, reason: '${image.file}: $places');
      final text = [
        await page.evaluate<String>('() => document.body.innerText'),
        ?texts[image.picture],
      ].join('\n');
      expect(storeTextFindings(text), isEmpty, reason: image.file);
      final bytes = await page.screenshot(captureBeyondViewport: false);
      expect(pngSize(bytes), (width: image.width, height: image.height));
      expect(pngHasAlpha(bytes), isFalse, reason: image.file);
      done[image.file] = bytes;
      shown[image.file] = text;
      await page.close();
    }

    final out = Directory(
      Platform.environment['ATODE_STORE_IMAGES_OUT'] ??
          p.join(root, storeImagesFolder),
    )..createSync(recursive: true);
    done.forEach(
      (name, bytes) => File(p.join(out.path, name)).writeAsBytesSync(bytes),
    );
    File(p.join(out.path, storeTextFile)).writeAsStringSync(
      renderVisibleText(
        shown,
      ).replaceFirst('mise run screenshots', 'mise run extension:store-images'),
    );
    printOnFailure(server.log);
  });
}
