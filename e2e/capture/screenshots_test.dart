/// GH-46: captures the screenshot gallery in `docs/screenshots/`.
///
/// `mise run screenshots` runs this file; `mise run e2e` and `verify` do
/// not. It drives the built extension and the built web app against a local
/// Atode server with a new database, a stub GitHub, and synthetic data. It
/// never uses a deployed server, and Chrome starts with a new profile.
///
/// The images go to a temporary directory first. Only a run that captured
/// every entry of the list replaces the gallery.
@Timeout(Duration(minutes: 8))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/demo_site.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/released_version.dart';
import 'package:atode_e2e/screenshot_list.dart';
import 'package:atode_e2e/screenshot_text.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:atode_e2e/too_many_proxy.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// Where the gallery goes.
final gallery = Directory(
  Platform.environment['ATODE_SCREENSHOTS_OUT'] ??
      p.join(root, 'docs', 'screenshots'),
);

/// A synthetic link.
typedef Fake = ({String url, String title});

const tidePools = (
  url: 'https://www.example.com/nature/tide-pools',
  title: 'A field guide to tide pools',
);
const sourdough = (
  url: 'https://bakery.example.org/sourdough-starter',
  title: 'How a sourdough starter works',
);
const nightTrains = (
  url: 'https://travel.example.net/night-trains',
  title: 'Night trains across Europe: a route map',
);
const readableCode = (
  url: 'https://blog.example.com/readable-code',
  title: 'Twelve rules for readable code',
);
const pencil = (
  url: 'https://www.example.org/history/pencil',
  title: 'The history of the pencil',
);
const darkSky = (
  url: 'https://science.example.net/dark-sky',
  title: 'Why the sky is dark at night',
);
const birdSongs = (
  url: 'https://www.example.com/birds/songs',
  title: "A beginner's guide to bird songs",
);

/// The ID of our extension, from the manifest key (GH-53).
const extensionId = 'hcmmleoimidfhekojfiemiehkocohfod';

/// The link limit of the local server: every link but [birdSongs].
const limit = 6;

void main() {
  test('GH46-AC9: capture every screen of the list', () async {
    // GH46-AC10: this run never uses a deployed server.
    if ((Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty) {
      fail('ATODE_E2E_SERVER_URL is set. The capture uses a local server.');
    }
    final web = p.join(root, 'build', 'web');
    if (!File(p.join(web, 'main.dart.js')).existsSync()) {
      fail('Run `mise run web:build` first: $web has no main.dart.js.');
    }
    final admin = p.join(root, 'build', 'admin');
    if (!File(p.join(admin, 'main.dart.js')).existsSync()) {
      fail('Run `mise run admin:build` first: $admin has no main.dart.js.');
    }

    final github = await StubGitHub.start()
      ..userId = 1
      ..login = 'demo';
    addTearDown(github.close);
    final server = AtodeServerHarness(
      root,
      // An empty environment: the harness cannot pick a deployed server.
      environment: const {},
      serverEnvironment: {
        ...github.serverEnvironment,
        'ATODE_OWNER_GITHUB_LOGIN': 'demo',
        'ATODE_ALLOWED_GITHUB_IDS': '1',
        'ATODE_WEB_DIR': web,
        'ATODE_MAX_LINKS_PER_ACCOUNT': '$limit',
        // The admin site (GH-65): the stub accepts one client id.
        'SERVERPOD_PASSWORD_githubAdminClientId': StubGitHub.clientId,
        'SERVERPOD_PASSWORD_githubAdminClientSecret': StubGitHub.clientSecret,
        'ATODE_ADMIN_GITHUB_IDS': '1',
        'ATODE_ADMIN_DIR': admin,
        // The sign-in page of the extension (GH-65).
        'ATODE_EXTENSION_IDS': extensionId,
      },
    );
    await server.setUp();
    addTearDown(server.tearDown);
    await server.start();
    final proxy = TooManyProxy();
    await proxy.start(server.url);
    addTearDown(proxy.stop);
    final chrome = ExtensionHarness(root);
    await chrome.setUp();
    addTearDown(chrome.tearDown);

    final work = Directory.systemTemp.createTempSync('atode-screenshots-');
    addTearDown(() => work.deleteSync(recursive: true));
    final texts = <String, String>{};

    /// Takes the image [file] of [page], after the text check (GH46-AC9).
    Future<void> capture(Page page, String file) async {
      final shot = shotFor(file);
      await page.bringToFront();
      // Let the page place focus on its next frame first. Chrome paints
      // sticky navigation at the scroll offset even in a full-page image.
      final top = await page.evaluate<num>('''async () => {
        const paint = () => new Promise(requestAnimationFrame);
        await paint();
        document.activeElement?.blur();
        window.scrollTo({top: 0, behavior: 'instant'});
        await paint();
        return window.scrollY;
      }''');
      expect(top, 0, reason: file);
      // No button under the pointer, so none shows as pressed.
      await page.mouse.move(const Point(0, 0));
      final text = await page.evaluate<String>('''() => [
        document.body.innerText,
        ...[...document.querySelectorAll('input')]
          .filter((i) => i.type !== 'password')
          // Keep checking values even in a closed panel. A placeholder
          // can appear only in a visible, empty field.
          .map((i) => i.value || (i.checkVisibility() ? i.placeholder : '')),
      ].filter(Boolean).join('\\n')''');
      final findings = shot.checkText(text);
      if (findings.isNotEmpty) {
        fail('$file would show ${findings.join(', ')}. No image written.');
      }
      final bytes = await page.screenshot(fullPage: true);
      expect(pngSize(bytes).width, shot.surface.width * scale, reason: file);
      File(p.join(work.path, file)).writeAsBytesSync(bytes);
      texts[file] = forRecording(text);
    }

    /// A page of [surface]. The height is the least one: a full-page image
    /// grows to the content.
    Future<Page> sized(Page page, Surface surface, {int height = 100}) async {
      await page.setViewport(
        DeviceViewport(
          width: surface.width,
          height: height,
          deviceScaleFactor: scale,
        ),
      );
      return page;
    }

    Future<String?> textOf(Page page, String selector) =>
        page.evaluate<String?>(
          '(s) => document.querySelector(s)?.textContent ?? null',
          args: [selector],
        );

    Future<void> waitForText(Page page, String selector, String text) async {
      await page.bringToFront();
      await ExtensionHarness.eventually(
        () async => (await textOf(page, selector))?.contains(text) ?? false,
        timeout: const Duration(seconds: 30),
        reason:
            'Expected "$text" in $selector, got '
            '"${await textOf(page, selector)}".',
      );
    }

    /// The window of a capture is low, so a sticky header can cover the
    /// control. The click uses the height of a real popup.
    Future<void> click(Page page, String selector) async {
      await page.bringToFront();
      await page.waitForSelector(selector, visible: true);
      final view = page.viewport!;
      await page.setViewport(
        DeviceViewport(
          width: view.width,
          height: 600,
          deviceScaleFactor: view.deviceScaleFactor,
        ),
      );
      await page.click(selector);
      await page.setViewport(view);
    }

    /// A click in a tab that is not in front never ends in headless Chrome.
    Future<void> fill(Page page, String selector, String value) async {
      await page.bringToFront();
      await page.click(selector, clickCount: 3);
      await page.keyboard.press(Key.backspace);
      if (value.isNotEmpty) await page.type(selector, value);
    }

    /// The links on the server, by url.
    Future<Map<String, LinkData>> onServer() async {
      final client = server.client();
      try {
        final page = await client.link.list(null, 50, build: 'e2e/1.0.0');
        return {for (final link in page.links) link.url: link};
      } finally {
        client.close();
      }
    }

    Future<void> waitOnServer(
      Fake link, {
      bool Function(LinkData link)? where,
      Duration timeout = const Duration(seconds: 30),
    }) => ExtensionHarness.eventually(
      () async {
        final found = (await onServer())[link.url];
        return found != null && (where == null || where(found));
      },
      timeout: timeout,
      reason: 'The server never got "${link.title}" in the wanted state.',
    );

    /// Sets the color scheme of [page] to [value].
    Future<void> schemeOf(Page page, String value) async {
      await page.devTools.client.send('Emulation.setEmulatedMedia', {
        'features': [
          {'name': 'prefers-color-scheme', 'value': value},
        ],
      });
      expect(
        await page.evaluate<bool>(
          '(v) => matchMedia(`(prefers-color-scheme: \${v})`).matches',
          args: [value],
        ),
        isTrue,
        reason: 'Chrome did not take the $value color scheme.',
      );
    }

    /// Takes [light], then [dark] in the dark color scheme (GH-65).
    Future<void> captureBoth(Page page, String light, String dark) async {
      await schemeOf(page, 'light');
      await capture(page, light);
      await schemeOf(page, 'dark');
      await capture(page, dark);
      await schemeOf(page, 'light');
    }

    // A normal tab, so the worker has an active tab for its badge.
    final anchor = await chrome.openPage('anchor');

    /// Saves [link] as the toolbar button would, with no page opened, and
    /// expects [badge]: `✓` when the server took it, `…` when it waits in
    /// the outbox (GH77-AC37, AC38).
    Future<void> saveInExtension(Fake link, {String badge = '✓'}) async {
      await anchor.bringToFront();
      final shown = await chrome.inWorker<String>(
        '''async (url, title) => {
          const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
          await globalThis.atodeSaveTab({id: tab.id, url, title});
          return await chrome.action.getBadgeText({tabId: tab.id});
        }''',
        [link.url, link.title],
      );
      expect(shown, badge, reason: link.url);
    }

    Future<Page> openPopup() async {
      final popup = await sized(await chrome.browser.newPage(), Surface.popup);
      await popup.goto(chrome.extensionUrl('index.html'));
      await popup.waitForSelector(
        '[data-test="link-row"], [data-test="empty"]',
      );
      return popup;
    }

    String row(Fake link) => '[data-test="link-row"][data-url="${link.url}"]';

    // --- The extension, before setup -------------------------------------

    var popup = await openPopup();
    await waitForText(popup, '[data-test="sync-status"]', 'Sync is off.');
    await capture(popup, 'extension-popup-empty.png');
    await popup.close();

    final options = await sized(
      await chrome.browser.newPage(),
      Surface.options,
    );
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    await capture(options, 'extension-options-first-run.png');

    // No server yet: the saves wait in the outbox (GH77-AC38). They go to
    // the server after "Connected." (GH77-AC39).
    for (final link in [tidePools, sourdough, nightTrains]) {
      await saveInExtension(link, badge: '…');
    }

    // --- The options page -------------------------------------------------

    /// Shows the placeholder in place of the local server URL.
    Future<void> captureOptions(String file) async {
      await options.evaluate<void>(
        '(url) => { document.querySelector(\'[data-test="server-url"]\')'
        '.value = url; }',
        args: [placeholderServerUrl],
      );
      await capture(options, file);
    }

    // Saving a tab put the anchor in front. Chrome waits for a frame
    // before the click on the collapsed section can finish.
    await options.bringToFront();
    await ExtensionHarness.openTokenSection(options)
        .timeout(const Duration(seconds: 15));
    await fill(options, '[data-test="server-url"]', proxy.url);
    await fill(
      options,
      '[data-test="token"]',
      'this-token-is-not-the-right-one-0',
    );
    await click(options, '[data-action="save"]');
    await waitForText(options, '[data-test="notice"]', 'refused the token');
    await captureOptions('extension-options-token-refused.png');

    await fill(options, '[data-test="server-url"]', proxy.url);
    await fill(options, '[data-test="token"]', server.token);
    await click(options, '[data-action="save"]');
    await waitForText(options, '[data-test="notice"]', 'Connected.');
    await options.evaluate<void>(
      '(url) => { document.querySelector(\'[data-test="server-url"]\')'
      '.value = url; }',
      args: [placeholderServerUrl],
    );
    await captureBoth(
      options,
      'extension-options-connected.png',
      'extension-options-connected-dark.png',
    );
    await options.close();

    // --- The popup with links ---------------------------------------------

    for (final link in [tidePools, sourdough, nightTrains]) {
      await waitOnServer(link);
    }
    // Two older links from another client of the account.
    final client = server.client();
    try {
      await client.link.save([
        for (final (link, day) in [(readableCode, 21), (pencil, 14)])
          LinkData(
            url: link.url,
            normalizedUrl: normalizeUrl(link.url),
            title: link.title,
            savedAt: DateTime.utc(2026, 11, day, 12),
            tags: const [],
            favorite: false,
            source: 'chromeExtension',
          ),
      ]);
    } finally {
      client.close();
    }

    popup = await openPopup();
    await popup.waitForSelector(row(pencil));
    await click(popup, '${row(sourdough)} [data-action="read"]');
    await popup.waitForSelector('${row(sourdough)}.read');
    // Nothing waits and the server answers: the popup has no status line.
    await popup.waitForSelector('[data-test="sync-status"]', hidden: true);
    await captureBoth(
      popup,
      'extension-popup-links.png',
      'extension-popup-links-dark.png',
    );
    await popup.close();
    await waitOnServer(sourdough, where: (link) => link.readAt != null);

    // --- Sync waits after a 429 -------------------------------------------

    proxy.refusing = true;
    final refusedBefore = proxy.refused;
    // A 429 is no answer: the save waits in the outbox (GH77-AC38).
    await saveInExtension(darkSky, badge: '…');
    // Only the proxy is polled: a DevTools call into the worker every 200 ms
    // keeps its 2 s timer from firing (GH-38).
    await ExtensionHarness.eventually(
      () async => proxy.refused > refusedBefore,
      timeout: const Duration(seconds: 30),
      reason: 'The sync never got a 429: ${proxy.seen}.',
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    popup = await openPopup();
    // The popup shows the last links shown and the save that waits
    // (GH77-AC40).
    await waitForText(
      popup,
      '[data-test="sync-status"]',
      'These are the last links shown. 1 save waits for the server.',
    );
    await popup.waitForSelector('${row(darkSky)}[data-waiting="true"]');
    await capture(popup, 'extension-popup-sync-waits.png');
    await popup.close();
    proxy.refusing = false;
    await waitOnServer(darkSky, timeout: const Duration(seconds: 120));

    // One archived link, for the web app.
    popup = await openPopup();
    await click(popup, '${row(pencil)} [data-action="archive"]');
    await popup.waitForSelector(row(pencil), hidden: true);
    await popup.close();
    await waitOnServer(pencil, where: (link) => link.archivedAt != null);

    // --- The account is full ----------------------------------------------

    expect(await onServer(), hasLength(limit));
    // The full account keeps the save in the outbox, and the popup shows
    // the message of the server (GH40-AC19, GH-77 decision 28).
    await saveInExtension(birdSongs, badge: '…');
    popup = await openPopup();
    await waitForText(
      popup,
      '[data-test="notice"]',
      'The account holds at most $limit links.',
    );
    await waitForText(
      popup,
      '[data-test="sync-status"]',
      '1 save waits for the server.',
    );
    await popup.waitForSelector('${row(birdSongs)}[data-waiting="true"]');
    await capture(popup, 'extension-popup-account-full.png');
    await popup.close();

    // --- The web app --------------------------------------------------------

    final context = await chrome.browser.createIncognitoBrowserContext();
    addTearDown(context.close);
    final page = await sized(await context.newPage(), Surface.web, height: 700);

    Future<void> scheme(String value) => schemeOf(page, value);

    /// Takes the light image [name]`-light.png`, and the dark one too when
    /// the list has it.
    Future<void> captureWeb(String name) async {
      await scheme('light');
      await capture(page, '$name-light.png');
      if (shots.any((shot) => shot.file == '$name-dark.png')) {
        await scheme('dark');
        await capture(page, '$name-dark.png');
        await scheme('light');
      }
    }

    Future<void> signIn() async {
      await page.bringToFront();
      await Future.wait([
        page.waitForNavigation(wait: Until.networkIdle),
        page.click('[data-action="sign-in"]'),
      ]);
    }

    await page.goto(server.url, wait: Until.networkIdle);
    await page.waitForSelector('[data-test="sign-in"]');
    await captureWeb('web-signed-out');

    github
      ..userId = 2
      ..login = 'guest';
    await signIn();
    await waitForText(page, '[data-test="notice"]', 'not invited');
    await captureWeb('web-not-invited');

    github
      ..userId = 1
      ..login = 'demo';
    await signIn();
    await page.waitForSelector('[data-test="link"]');
    expect(await textOf(page, '[data-test="login"]'), 'demo');

    await captureWeb('web-signed-in');
    await openWebSettings(page);
    const label = '[data-test="client-label"]';
    const panel = '[data-test="token-panel"]';
    String device(String name) => '[data-test="client"][data-label="$name"]';

    await page.type(label, 'Old phone');
    await click(page, '[data-action="add-client"]');
    await page.waitForSelector(panel);
    await click(page, '[data-action="close-token"]');
    await page.waitForSelector(panel, hidden: true);
    await click(page, '${device('Old phone')} [data-action="revoke"]');
    await click(page, '${device('Old phone')} [data-action="confirm"]');
    await page.waitForSelector('${device('Old phone')}.revoked');
    await fill(page, label, '');
    await page.type(label, 'Work laptop');
    await click(page, '[data-action="add-client"]');
    await page.waitForSelector(panel);
    // The same text node gets the placeholder, so the app can still remove
    // the panel.
    await page.evaluate<void>(
      '(token) => { document.querySelector(\'[data-test="token"]\')'
      '.firstChild.nodeValue = token; }',
      args: [placeholderToken],
    );
    await fill(page, label, '');
    await captureWeb('web-add-device');
    await click(page, '[data-action="close-token"]');
    await page.waitForSelector(panel, hidden: true);

    await click(page, '${device('Work laptop')} [data-action="revoke"]');
    await page.waitForSelector(
      '${device('Work laptop')} [data-action="confirm"]',
      visible: true,
    );
    await captureWeb('web-revoke-confirm');
    await click(page, '${device('Work laptop')} [data-action="cancel"]');

    // A name of one space: the field looks empty, and the app gets an input
    // event, which a backspace in an empty field does not send.
    await page.type(label, ' ');
    await click(page, '[data-action="add-client"]');
    await waitForText(page, '[data-test="notice"]', 'Give the client a name');
    await captureWeb('web-error');

    // The offline demo has no Atode server (GH-147).
    final demo = await DemoSite.start(root);
    addTearDown(demo.close);
    await page.goto(demo.url, wait: Until.networkIdle);
    await page.waitForSelector('[data-test="link"]');
    await captureWeb('web-demo');

    // --- The admin site (GH-65) -------------------------------------------

    final adminPage = await sized(
      await context.newPage(),
      Surface.admin,
      height: 700,
    );
    await adminPage.goto(server.adminUrl, wait: Until.networkIdle);
    await adminPage.waitForSelector('[data-action="sign-in"]', visible: true);
    github
      ..userId = 1
      ..login = 'demo';
    await adminPage.bringToFront();
    await Future.wait([
      adminPage.waitForNavigation(wait: Until.networkIdle),
      adminPage.click('[data-action="sign-in"]'),
    ]);
    await adminPage.waitForSelector('td.login', visible: true);
    await captureBoth(
      adminPage,
      'admin-accounts-light.png',
      'admin-accounts-dark.png',
    );
    await adminPage.close();

    // --- The sign-in page of a client (GH-65) ----------------------------

    final signInPage = await sized(
      await context.newPage(),
      Surface.signIn,
      height: 600,
    );
    final authorize = Uri.parse(server.url)
        .resolve('/oauth/authorize')
        .replace(
          queryParameters: {
            'response_type': 'code',
            // The extension: a loopback client would show an IP address.
            'client_id': 'atode-chrome-extension',
            'redirect_uri': 'https://$extensionId.chromiumapp.org/oauth',
            'state': 'gh65-screenshot-state',
            // The base64url SHA-256 of a verifier that this run never uses.
            'code_challenge': 'yCXFS0Ys8We3uTuvCuwJfvf1d495GTL-VdRq8AbsC5s',
            'code_challenge_method': 'S256',
            'label': 'Chrome on macOS',
          },
        );
    await signInPage.goto('$authorize', wait: Until.networkIdle);
    await signInPage.waitForSelector('#client', visible: true);
    // The scan takes the 32 letters of the ID for a token, so the page shows
    // a placeholder in its place.
    await signInPage.evaluate<void>(
      '''(id) => { for (const dd of document.querySelectorAll('dd')) {
        dd.textContent = dd.textContent.replaceAll(id, '<extension id>');
      } }''',
      args: [extensionId],
    );
    await captureBoth(
      signInPage,
      'sign-in-page-light.png',
      'sign-in-page-dark.png',
    );
    await signInPage.close();

    // --- The Flutter apps (GH-66) ------------------------------------------

    // scripts/screenshots.sh ran the widget tests of e2e/capture/flutter
    // first. Each of them wrote an image and its text.
    final flutterShots = Platform.environment['ATODE_FLUTTER_SHOTS'];
    if (flutterShots == null) {
      fail('ATODE_FLUTTER_SHOTS is not set. Run `mise run screenshots`.');
    }
    for (final shot in shots.where((shot) => shot.surface.flutter != null)) {
      final image = File(p.join(flutterShots, shot.file));
      final record = File(p.setExtension(image.path, '.txt'));
      if (!image.existsSync() || !record.existsSync()) {
        fail('The Flutter capture did not write ${shot.file} and its text.');
      }
      final text = record.readAsStringSync().trim();
      final findings = shot.checkText(text);
      if (findings.isNotEmpty) {
        fail('${shot.file} would show ${findings.join(', ')}. Not taken.');
      }
      expect(text, isNotEmpty, reason: shot.file);
      final bytes = image.readAsBytesSync();
      expect(
        pngSize(bytes).width,
        shot.surface.width * scale,
        reason: shot.file,
      );
      File(p.join(work.path, shot.file)).writeAsBytesSync(bytes);
      texts[shot.file] = forRecording(text);
    }

    // --- Write the gallery --------------------------------------------------

    expect(texts.keys.toSet(), {for (final shot in shots) shot.file});
    final chromeVersion = await chrome.browser.version;
    String version(String pubspec) => RegExp(
      r'^version: (\S+)$',
      multiLine: true,
    ).firstMatch(File(p.join(root, pubspec)).readAsStringSync())!.group(1)!;
    // GH-90: the page names the version of each component in this
    // checkout, with its release state. The checkout is clean, so the
    // commit is the one that made the images.
    ({int exitCode, String stdout}) git(List<String> arguments) {
      final result = Process.runSync('git', arguments, workingDirectory: root);
      return (exitCode: result.exitCode, stdout: '${result.stdout}');
    }

    final madeFrom = [
      'Made on ${DateTime.now().toUtc().toIso8601String().substring(0, 10)} '
          'from commit `${Platform.environment['ATODE_SCREENSHOTS_COMMIT'] ?? 'unknown'}`:',
      '',
      for (final component in releasedComponents)
        '- ${component.name} '
            '${galleryVersion(component, version(component.pubspec), git)}',
      '- $chromeVersion',
      '- Flutter ${Platform.environment['ATODE_FLUTTER_VERSION'] ?? 'unknown'}',
    ].join('\n');

    gallery.createSync(recursive: true);
    // Copy first, then delete: a copy that fails leaves the old images.
    for (final shot in shots) {
      File(p.join(work.path, shot.file))
          .copySync(p.join(gallery.path, shot.file));
    }
    final listed = {for (final shot in shots) shot.file};
    for (final old in gallery.listSync().whereType<File>()) {
      if (p.extension(old.path) == '.png' &&
          !listed.contains(p.basename(old.path))) {
        old.deleteSync();
      }
    }
    File(p.join(gallery.path, 'README.md'))
        .writeAsStringSync(galleryPage(madeFrom: madeFrom));
    File(p.join(gallery.path, 'visible-text.txt')).writeAsStringSync(
      renderVisibleText({
        for (final shot in shots) shot.file: texts[shot.file]!,
      }),
    );
  });
}
