/// The offline demo of the web app under the base path of the Genkan site
/// (GH-147). It needs `mise run web:demo` first, and no Atode server.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_e2e/demo_site.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/web_navigation.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

void main() {
  group('GH-147 web demo', skip: deployedRun ? 'needs no server' : false, () {
    late DemoSite site;
    late Browser browser;
    late Page page;
    late List<String> requests;
    late List<String> problems;
    const row = '[data-test="link"]';
    const idle = 'main[aria-busy="false"]';
    const short = Duration(seconds: 4);

    setUpAll(() async {
      site = await DemoSite.start(root);
      browser = await puppeteer.launch(
        executablePath: ExtensionHarness.chromePath(),
        headless: true,
        defaultViewport: const DeviceViewport(width: 1000, height: 900),
      );
    });

    tearDownAll(() async {
      await browser.close();
      await site.close();
    });

    Future<void> see(String selector) =>
        page.waitForSelector(selector, visible: true, timeout: short);

    Future<void> gone(String selector) => page.waitForFunction(
      '(s) => !document.querySelector(s)',
      args: [selector],
      timeout: short,
    );

    Future<List<String>> texts(String selector) async => [
      for (final text in await page.evaluate<List<dynamic>>(
        '(s) => [...document.querySelectorAll(s)].map((e) => e.innerText)',
        args: [selector],
      ))
        '$text'.trim(),
    ];

    Future<void> at(String address, String heading) => page.waitForFunction(
      '''(url, name) => location.href === url &&
        document.querySelector('main h1')?.textContent === name &&
        !document.querySelector('[aria-busy="true"]')''',
      args: [site.url + address, heading],
      timeout: short,
    );

    Future<void> open() async {
      await page.goto(site.url, wait: Until.networkIdle);
      await see(row);
    }

    Future<void> reload() async {
      await page.reload(wait: Until.networkIdle);
      await see(idle);
    }

    Future<void> save(String url, String title) async {
      await page.type('#demo-url', url);
      await page.type('#demo-title', title);
      await page.click('[data-action="demo-save"]');
      await see('$row[data-url="$url"]');
    }

    setUp(() async {
      final context = await browser.createIncognitoBrowserContext();
      addTearDown(context.close);
      page = await context.newPage();
      requests = [];
      site.missing.clear();
      problems = [];
      final watches = [
        page.onError.listen((error) => problems.add('$error')),
        page.onConsole.listen((message) {
          // A refused file or a policy violation is a console error.
          if (message.type == ConsoleMessageType.error) {
            problems.add('${message.text}');
          }
        }),
        page.onRequest.listen((request) => requests.add(request.url)),
      ];
      addTearDown(() async {
        for (final watch in watches) {
          await watch.cancel();
        }
        expect(problems, isEmpty);
        expect(site.missing, isEmpty, reason: 'Each file is in the bundle.');
        // GH147-AC1a holds in every scenario.
        for (final url in requests) {
          expect(url, anyOf(startsWith(site.url), startsWith('data:')));
        }
      });
    });

    test('GH147-AC1a no request leaves the bundle', () async {
      await open();
      await openWebSettings(page);
      await page.click('#nav-sessions');
      await see('[data-test="session"]');
      await openSavedLinks(page);
      await page.type('#search-text', 'tide');
      await page.click('[data-action="search"]');
      await see('[data-test="result-count"]');
      await page.click('[data-action="open-archive"]');
      await see('[data-test="archived-link"]');
      expect(requests, isNotEmpty);
      // The policy of the page refuses a request that a script tries.
      expect(
        await page.evaluate<String>('''() => new Promise((done) => {
          document.addEventListener('securitypolicyviolation',
            (e) => done(e.effectiveDirective), {once: true});
          const image = new Image();
          image.src = 'https://other.example/a.png';
        })'''),
        'img-src',
      );
      // Chrome reports the refused request, and sends nothing.
      requests.removeWhere((url) => url.startsWith('https://other.example/'));
      expect(problems.single, contains('Content Security Policy'));
      problems.clear();
    });

    test('GH147-AC2a the sample links show with the new navigation', () async {
      await open();
      expect(await texts('nav a[data-page]'), [
        'Saved links',
        'Sessions',
        'Settings',
      ]);
      await see('nav a[data-page="links"][aria-current="page"]');
      await see('[data-layout="tabs"]');
      expect((await texts(row)).length, greaterThan(8));
      final banner = (await texts('[data-test="demo-banner"]')).single;
      expect(banner, contains('demo'));
      expect(banner, contains('stay in this browser'));

      // The account actions of the real app have no place here.
      await openWebSettings(page);
      for (final test in [
        'passkeys',
        'email',
        'account-data',
        'sign-out-form',
      ]) {
        expect(await page.$$('[data-test="$test"]'), isEmpty, reason: test);
      }
      await openSavedLinks(page);

      await page.setViewport(
        const DeviceViewport(width: 1000, height: 700, deviceScaleFactor: 2),
      );
      await page.devTools.client.send('Emulation.setEmulatedMedia', {
        'features': [
          {'name': 'prefers-color-scheme', 'value': 'light'},
        ],
      });
      final evidence = Directory(p.join(root, 'build', 'evidence'))
        ..createSync(recursive: true);
      File(p.join(evidence.path, 'gh147-web-demo.png'))
          .writeAsBytesSync(await page.screenshot(fullPage: true));
    });

    test('GH147-AC2b a phone has the drawer and no overflow', () async {
      await page.setViewport(const DeviceViewport(width: 390, height: 844));
      await open();
      expect(
        await page.evaluate<bool>(
          '() => document.documentElement.scrollWidth <= innerWidth',
        ),
        isTrue,
      );
      // Rows of one height keep the window of GH-108 correct.
      expect(
        await page.evaluate<int>(
          '''() => new Set([...document.querySelectorAll('[data-test="link"]')]
            .map((e) => e.getBoundingClientRect().height)).size''',
        ),
        1,
      );
      File(p.join(root, 'build', 'evidence', 'gh147-web-demo-phone.png'))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(await page.screenshot());
      await page.click('#menu-trigger');
      await see('#drawer #nav-sessions');
      await page.click('#nav-sessions');
      await see('[data-test="session"]');
      await gone('#drawer[open]');
    });

    test('GH147-AC3a a saved link stays after a reload', () async {
      await open();
      const url = 'https://kites.example/first-flight';
      await save(url, 'First flight of a paper kite');
      await reload();
      expect(
        await page.evaluate<String>(
          '(s) => document.querySelector(s).dataset.url',
          args: [row],
        ),
        url,
      );
    });

    test('GH147-AC3b read and archived stay after a reload', () async {
      await open();
      final urls = await page.evaluate<List<dynamic>>(
        '''() => [...document.querySelectorAll('.link.unread')]
          .map((e) => e.dataset.url)''',
      );
      String link(int i) => '$row[data-url="${urls[i]}"]';
      await page.click('${link(0)} [data-action="demo-read"]');
      await see('${link(0)}.read');
      // The keyboard stays on the control that changed.
      await expectWebFocus(page, '${link(0)} [data-action="demo-read"]');
      await page.click('${link(1)} [data-action="demo-archive"]');
      await see('${link(1)}.archived');
      await reload();
      await see('${link(0)}.read');
      await page.click('[data-action="open-archive"]');
      await see('[data-test="archived-link"][data-url="${urls[1]}"]');
    });

    test('GH147-AC3c a session keeps its new name', () async {
      await open();
      await page.click('#nav-sessions');
      await see('#session-0');
      await page.click('#session-0');
      await see('[data-action="rename-session"]');
      final links = (await texts(row)).length;
      await page.click('[data-action="rename-session"]');
      await see('[data-test="session-name"]');
      await page.click('[data-test="session-name"]', clickCount: 3);
      await page.type('[data-test="session-name"]', 'Picnic');
      await page.click('[data-action="save-session-name"]');
      await at('?tag=session%3APicnic#sessions', 'Picnic');
      await reload();
      await at('?tag=session%3APicnic#sessions', 'Picnic');
      expect(await texts(row), hasLength(links));
    });

    test('GH147-AC3d a reset shows the sample links again', () async {
      await open();
      final before = await texts('$row .story-title');
      await save('https://kites.example/', 'Kites');
      await page.click('[data-action="demo-reset"]');
      await gone('$row[data-url="https://kites.example/"]');
      await reload();
      expect(await texts('$row .story-title'), before);
    });

    test('GH147-AC3e a refused storage does not stop the demo', () async {
      await page.evaluateOnNewDocument('''() => {
        for (const name of ['localStorage', 'sessionStorage']) {
          Object.defineProperty(window, name, {
            get() { throw new DOMException('refused', 'SecurityError'); }
          });
        }
      }''');
      await open();
      await save('https://kites.example/', 'Kites');
    });

    test('GH147-AC4a every address stays under the base path', () async {
      await open();
      final first = await page.evaluate<String>(
        "() => document.querySelector('nav a[data-page=\"sessions\"]').href",
      );
      expect(first, '${site.url}#sessions');
      await page.click('#nav-sessions');
      await at('#sessions', 'Sessions');
      final session = await page.evaluate<List<dynamic>>('''() => {
        const link = document.querySelector('#session-0');
        return [link.getAttribute('href'),
          link.querySelector('.story-title').textContent];
      }''');
      expect('${session[0]}', startsWith('${DemoSite.base}?tag='));
      await page.click('#session-0');
      final address = '${session[0]}'.substring(DemoSite.base.length);
      await at(address, '${session[1]}');
      await reload();
      await at(address, '${session[1]}');
      await page.goBack();
      await at('#sessions', 'Sessions');
      await page.goBack();
      await at('', 'Saved links');
      await page.goForward();
      await at('#sessions', 'Sessions');
      await page.click('#nav-settings');
      await at('#settings', 'Settings');
      await page.goto('${site.url}index.html?q=tide', wait: Until.networkIdle);
      await at('?q=tide', 'Saved links');
    });
  });
}
