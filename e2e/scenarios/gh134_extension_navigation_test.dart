/// GH-134: the destinations, the keyboard focus, and the two themes of the
/// built extension pages, in a headless Chrome (GH134-AC1 to AC5).
///
/// The popup runs as a page. A script in the page answers in place of the
/// worker with synthetic links, so this check needs no server. GH-109
/// checks "Save all tabs" with the real worker and a real server.
///
/// It writes the images of each page to build/evidence/gh134/.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final chrome = ExtensionHarness(root);
final images = Directory(p.join(root, 'build', 'evidence', 'gh134'));

Map<String, Object?> link(
  String url,
  String title, {
  bool read = false,
  List<String> tags = const [],
}) {
  final at = DateTime.utc(2026, 12, 20);
  final one = Link(
    url: url,
    normalizedUrl: normalizeUrl(url),
    title: title,
    savedAt: at,
    source: LinkSource.chromeExtension,
    tags: tags,
  );
  return {'link': (read ? one.markRead(at) : one).toJson()};
}

final links = [
  link(
    'https://typecase.example/field-guide',
    'A field guide to city typography',
    tags: ['session:Field notes', 'session:Studio references'],
  ),
  link(
    'https://tideline.example/tables',
    'How to read a tide table',
    tags: ['session:Field notes'],
  ),
  link(
    'https://gridline.example/color',
    'Building a color system for maps, with a long title that needs a '
        'second line and then stops',
    read: true,
    tags: ['session:A session name that is too long for one line of a row'],
  ),
  link('https://waypoint.example/coast', 'The small stations along the coast'),
];

/// Answers in place of the worker, and gives the popup a tab to save.
const fakeWorker = '''(links) => {
  window.sent = [];
  window.optionsOpened = 0;
  chrome.tabs.getCurrent = async () => undefined;
  chrome.tabs.query = async () =>
    [{id: 1, url: 'https://typecase.example/', title: 'A page'}];
  chrome.runtime.openOptionsPage = async () => { window.optionsOpened++; };
  chrome.runtime.sendMessage = async (message) => {
    window.sent.push(message.type);
    await new Promise((done) => setTimeout(done, 50));
    switch (message.type) {
      case 'account': return {name: 'Demo reader', signedIn: true};
      case 'list': return {states: links, waiting: [], on: true};
      case 'search': return {on: true, waiting: [], states: links.filter(
        (one) => one.link.title.includes(message.query))};
      case 'save': return {outcome: 'created'};
      case 'saveSession': return {tag: 'session:Field notes', saved: 4, closed: 3};
      case 'sessions': return {complete: true, sessions: [
        {tag: 'session:Field notes', count: 4},
        {tag: 'session:Studio references', count: 1},
        {tag: 'session:A session name that is too long for one line of a row', count: 12},
      ]};
      default: return {ok: true};
    }
  };
}''';

/// Each visible text whose contrast is less than 4.5 to 1. It paints each
/// background of the ancestors, and then the text, on one pixel.
const lowContrast = '''() => {
  const canvas = new OffscreenCanvas(1, 1).getContext('2d');
  const pixel = (colors) => {
    canvas.clearRect(0, 0, 1, 1);
    for (const color of colors) {
      canvas.fillStyle = color;
      canvas.fillRect(0, 0, 1, 1);
    }
    return [...canvas.getImageData(0, 0, 1, 1).data].slice(0, 3);
  };
  const light = (rgb) => {
    const [r, g, b] = rgb.map((v) => v / 255)
      .map((v) => v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const found = [];
  let checked = 0;
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const text = walker.currentNode.textContent.trim();
    const element = walker.currentNode.parentElement;
    if (!text || !element.checkVisibility() || element.closest('[aria-disabled=true]')) continue;
    const under = [];
    for (let one = element; one; one = one.parentElement) {
      under.unshift(getComputedStyle(one).backgroundColor);
    }
    under.unshift('Canvas');
    const back = light(pixel(under));
    const front = light(pixel([...under, getComputedStyle(element).color]));
    const ratio = (Math.max(back, front) + 0.05) / (Math.min(back, front) + 0.05);
    checked++;
    if (ratio < 4.5) found.push(`\${text}: \${ratio.toFixed(2)}`);
  }
  return {checked, found};
}''';

String action(String name) => '[data-action="$name"]';

Future<Page> openPopup() async {
  final popup = await chrome.browser.newPage();
  await popup.setViewport(
    const DeviceViewport(width: 360, height: 600, deviceScaleFactor: 2),
  );
  await popup.evaluateOnNewDocument(fakeWorker, args: [links]);
  await popup.goto(chrome.extensionUrl('index.html'));
  await popup.waitForSelector('[data-test="link-row"]');
  await popup.waitForSelector(action('save-page'));
  return popup;
}

Future<void> waitFor(Page page, String condition) =>
    ExtensionHarness.eventually(
      () => page.evaluate<bool>('() => Boolean($condition)'),
      timeout: const Duration(seconds: 5),
      reason: 'Never true: $condition',
    );

/// The control that has the focus.
Future<String> focused(Page page) => page.evaluate<String>('''() => {
  const {dataset, tagName, id} = document.activeElement;
  return dataset.action ?? dataset.test ?? (id || tagName);
}''');

Future<String> current(Page page) => page.evaluate<String>(
  '() => [...document.querySelectorAll("[aria-current]")]'
  '.map((one) => one.dataset.action).join()',
);

Future<void> theme(Page page, String name) =>
    page.devTools.client.send('Emulation.setEmulatedMedia', {
      'features': [
        {'name': 'prefers-color-scheme', 'value': name},
      ],
    });

/// Checks [page] in both themes, and writes its images.
Future<void> checkThemes(Page page, String name) async {
  final backgrounds = <String>{};
  for (final scheme in ['light', 'dark']) {
    await theme(page, scheme);
    backgrounds.add(
      await page.evaluate<String>(
        '() => getComputedStyle(document.body).backgroundColor',
      ),
    );
    final contrast = await page.evaluate<Map<dynamic, dynamic>>(lowContrast);
    expect(contrast['checked'], greaterThan(5));
    expect(contrast['found'], isEmpty, reason: '$name, $scheme');
    expect(
      await page.evaluate<bool>(
        '() => document.documentElement.scrollWidth <= innerWidth',
      ),
      isTrue,
      reason: '$name scrolls sideways',
    );
    File(p.join(images.path, '$name-$scheme.png'))
        .writeAsBytesSync(await page.screenshot(fullPage: true));
  }
  expect(backgrounds, {'rgb(255, 255, 255)', 'rgb(9, 9, 11)'});
  await theme(page, 'light');
}

void main() {
  setUpAll(() async {
    images.createSync(recursive: true);
    await chrome.setUp();
  });
  tearDownAll(chrome.tearDown);

  test('GH134-AC1, AC2: the destinations change the view, and a search shows '
      'Saved links', () async {
    final popup = await openPopup();
    expect(await current(popup), 'links');
    await popup.click(action('sessions'));
    await popup.waitForSelector('[data-test="session-row"]');
    expect(await current(popup), 'sessions');
    expect(await popup.$$('[data-test="link-row"]'), isEmpty);
    for (final name in ['save-page', 'save-tabs', 'search', 'open-atode']) {
      await popup.waitForSelector(action(name), visible: true);
    }

    await popup.click(action('open-options'));
    expect(await popup.evaluate<int>('() => window.optionsOpened'), 1);
    expect(await current(popup), 'sessions');

    await popup.type('[data-test="search"]', 'tide');
    await popup.keyboard.press(Key.enter);
    await waitFor(
      popup,
      'document.querySelectorAll(\'[data-test="link-row"]\').length === 1',
    );
    expect(await current(popup), 'links');
    expect(await focused(popup), 'search');
    await popup.close();
  });

  test('the controls for one save, all tabs, and a search show without a '
      'scroll', () async {
    final popup = await openPopup();
    for (final view in ['links', 'sessions']) {
      await popup.click(action(view));
      for (final name in ['save-page', 'save-tabs', 'search']) {
        expect(
          await popup.evaluate<num>(
            '(s) => document.querySelector(s).getBoundingClientRect().bottom',
            args: [action(name)],
          ),
          lessThan(300),
          reason: '$name in $view',
        );
      }
    }
    await popup.close();
  });

  test('GH134-AC4: Tab follows the page, and Enter keeps the focus', () async {
    final popup = await openPopup();
    const order = [
      'open-atode',
      'sign-out',
      'links',
      'sessions',
      'open-options',
      'save-page',
      'session-name',
      'save-tabs',
      'search',
      'search',
      'open',
      'read',
      'archive',
    ];
    for (final name in order) {
      await popup.keyboard.press(Key.tab);
      expect(await focused(popup), name);
      expect(
        await popup.evaluate<bool>('''() => {
          const shown = (one) => {
            const {outlineStyle, boxShadow} = getComputedStyle(one);
            return outlineStyle !== 'none' || boxShadow !== 'none';
          };
          const one = document.activeElement;
          return shown(one) || shown(one.parentElement);
        }'''),
        isTrue,
        reason: 'no focus indicator on $name',
      );
    }

    for (final (name, done) in [
      ('sessions', 'document.querySelector(\'[data-test="session-row"]\')'),
      (
        'save-tabs',
        'document.querySelector(\'[data-test="session-notice"]\')'
            '?.textContent.includes("Saved 4 tabs")',
      ),
      ('links', 'document.querySelector(\'[data-test="link-row"]\')'),
      (
        'save-page',
        'document.querySelector(\'[data-test="notice"]\')'
            '?.textContent === "Saved."',
      ),
    ]) {
      await popup.focus(action(name));
      await popup.keyboard.press(Key.enter);
      expect(await focused(popup), name, reason: '$name, at once');
      await waitFor(popup, done);
      expect(await focused(popup), name, reason: '$name, after the answer');
    }

    await popup.focus(action('sign-out'));
    await popup.keyboard.press(Key.enter);
    await waitFor(popup, 'document.activeElement.dataset.action === "links"');
    await popup.close();
  });

  test('GH134-AC5: the popup and Options follow the system theme', () async {
    final popup = await openPopup();
    await checkThemes(popup, 'popup-links');
    await popup.click(action('sessions'));
    await popup.waitForSelector('[data-test="session-row"]');
    await checkThemes(popup, 'popup-sessions');
    await popup.click(action('save-tabs'));
    await waitFor(
      popup,
      'document.querySelectorAll(\'[data-test="session-row"]\').length === 3'
      ' && document.querySelector(\'[data-test="session-notice"]\')',
    );
    await checkThemes(popup, 'popup-saved');
    await popup.close();

    final options = await chrome.browser.newPage();
    await options.setViewport(
      const DeviceViewport(width: 800, height: 700, deviceScaleFactor: 2),
    );
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="close-pinned"]');
    await checkThemes(options, 'options');
    await ExtensionHarness.openTokenSection(options);
    await checkThemes(options, 'options-token');
    await options.close();
  });
}
