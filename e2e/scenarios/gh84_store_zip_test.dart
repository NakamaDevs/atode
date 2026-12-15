/// GH84-AC10: the exact Chrome Web Store ZIP in a clean profile.
///
/// `mise run e2e` runs `mise run extension:release` first. This test checks
/// the Store ZIP against build/store/SHA256SUMS, unpacks it to a new
/// temporary folder, and loads that folder in a new headless Chrome with a
/// new profile. The pages are synthetic. Local only, not in CI.
///
/// A load of the Store ZIP is not a Store install. The Store ZIP has no
/// manifest `key`, so Chrome gives this load an ID from its folder. The
/// Store ID comes only from a draft upload by the owner (GH84-AC13).
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:puppeteer/puppeteer.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final storeDir = p.join(root, 'build', 'store');
final evidence = p.join(root, 'build', 'evidence', 'gh84-store-zip.txt');

/// The ID of the unpacked GitHub build, fixed by its manifest key.
const unpackedId = 'hcmmleoimidfhekojfiemiehkocohfod';

String pubspecVersion() {
  final pubspec = File(p.join(root, 'apps', 'chrome_extension', 'pubspec.yaml'))
      .readAsStringSync();
  return RegExp(
    r'^version:\s*(\S+)\s*$',
    multiLine: true,
  ).firstMatch(pubspec)!.group(1)!;
}

/// The Store ZIP of this version, after its line in SHA256SUMS matches.
File checkedStoreZip(String version) {
  final name = 'atode-chrome-extension-$version-store.zip';
  final zip = File(p.join(storeDir, name));
  final sums = File(p.join(storeDir, 'SHA256SUMS'));
  if (!zip.existsSync() || !sums.existsSync()) {
    throw StateError(
      '${zip.path} or its SHA256SUMS is missing. Run mise run extension:release first.',
    );
  }
  final line = sums.readAsLinesSync().firstWhere(
    (line) => line.endsWith('  $name'),
    orElse: () => throw StateError('SHA256SUMS has no line for $name.'),
  );
  final actual = sha256.convert(zip.readAsBytesSync()).toString();
  if (line.split('  ').first != actual) {
    throw StateError('$name does not match its SHA-256 in SHA256SUMS.');
  }
  return zip;
}

/// Unpacks [zip] to a new temporary folder.
Future<Directory> unpack(File zip) async {
  final folder = Directory.systemTemp.createTempSync('atode-store-zip-');
  final unzip = await Process.run('unzip', ['-q', zip.path, '-d', folder.path]);
  if (unzip.exitCode != 0) throw StateError('unzip failed: ${unzip.stderr}');
  return folder;
}

/// A deployed server cannot use the stub GitHub (GH53).
final deployedRun = Platform.environment['ATODE_E2E_SERVER_URL'] != null;

/// The synthetic person who signs in with the stub GitHub.
const gitHubId = 84;
const gitHubLogin = 'atode-e2e-store';

void main() {
  group('GH84-AC10', ac10);
  group(
    'GH84-AC11',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    ac11,
  );
}

void ac10() {
  late ExtensionHarness chrome;
  Directory? unpacked;
  var started = false;
  late File zip;
  late String digest;

  setUpAll(() async {
    zip = checkedStoreZip(pubspecVersion());
    digest = sha256.convert(zip.readAsBytesSync()).toString();
    final folder = unpacked = Directory.systemTemp.createTempSync(
      'atode-store-zip-',
    );
    final unzip = await Process.run('unzip', [
      '-q',
      zip.path,
      '-d',
      folder.path,
    ]);
    if (unzip.exitCode != 0) throw StateError('unzip failed: ${unzip.stderr}');
    // puppeteer.launch starts Chrome with a new temporary profile.
    chrome = ExtensionHarness(root, buildDir: folder.path);
    await chrome.setUp();
    started = true;
  });

  tearDownAll(() async {
    if (started) await chrome.tearDown();
    unpacked?.deleteSync(recursive: true);
  });

  test('the loaded files are the Store ZIP, with no key', () {
    expect(chrome.manifest.containsKey('key'), isFalse);
    expect(chrome.manifest['manifest_version'], 3);
    expect(chrome.manifest['version'], pubspecVersion());
  });

  test('the load has a random ID, not the unpacked or a Store ID', () {
    expect(chrome.extensionId, matches(RegExp(r'^[a-p]{32}$')));
    expect(chrome.extensionId, isNot(unpackedId));
    Directory(p.dirname(evidence)).createSync(recursive: true);
    File(evidence).writeAsStringSync(
      [
        'GH84-AC10: the exact Store ZIP in a clean profile',
        'zip:         ${p.basename(zip.path)}',
        'sha256:      $digest (matches build/store/SHA256SUMS)',
        'load ID:     ${chrome.extensionId} (random: from the temporary folder, not a Store ID)',
        'unpacked ID: $unpackedId (GitHub ZIP, manifest key)',
        'Store ID:    unknown until the owner uploads a draft (GH84-AC13)',
        '',
      ].join('\n'),
    );
  });

  test(
    'GH84-AC10: a click with no server keeps the save in the outbox',
    () async {
      final page = await chrome.openPage('store-a');
      expect(await chrome.saveThroughWorker(page), '…');
      final links = await chrome.waitingLinks();
      expect(links, hasLength(1));
      expect(jsonEncode(links), contains('Atode E2E store-a'));
      await page.close();
    },
  );

  test(
    'GH84-AC10: a second save of the page shows = and keeps one link',
    () async {
      final page = await chrome.openPage('store-a');
      expect(await chrome.saveThroughWorker(page), '=');
      expect(await chrome.waitingLinks(), hasLength(1));
      await page.close();
    },
  );

  test(
    'GH84-AC10: the waiting saves stay after the service worker restarts',
    () async {
      await chrome.stopWorker();
      // The outbox is in chrome.storage.local, which outlives the worker.
      final popup = await chrome.openPopup();
      expect(
        await popup.$OrNull(
          '[data-test="link-row"][data-waiting="true"]'
          '[data-url="${chrome.pageUrl('store-a')}"]',
        ),
        isNotNull,
      );
      // A message from the popup is an event, so Chrome starts a new worker.
      await popup.evaluate<Object?>(
        '() => chrome.runtime.sendMessage({type: "ping"})',
      );
      await popup.close();
      final page = await chrome.openPage('store-b');
      expect(await chrome.saveThroughWorker(page), '…');
      final links = await chrome.waitingLinks();
      expect(links, hasLength(2));
      expect(
        jsonEncode(links),
        allOf(contains('Atode E2E store-a'), contains('Atode E2E store-b')),
      );
      await page.close();
    },
  );
}

/// GH84-AC11: the optional account flows of the Store load, against a
/// local server with a new database and the stub GitHub.
void ac11() {
  late ExtensionHarness chrome;
  late AtodeServerHarness server;
  late StubGitHub github;
  late Page options;
  Directory? unpacked;
  var chromeStarted = false;
  var serverStarted = false;
  var githubStarted = false;

  setUpAll(() async {
    final web = p.join(root, 'build', 'web');
    if (!File(p.join(web, 'main.dart.js')).existsSync()) {
      fail('Run `mise run web:build` first: $web is not built.');
    }
    final folder = unpacked = await unpack(checkedStoreZip(pubspecVersion()));
    // Chrome first: the server must allow the ID of this load, and only
    // for this run (ATODE_EXTENSION_IDS of the test server).
    chrome = ExtensionHarness(root, buildDir: folder.path);
    await chrome.setUp();
    chromeStarted = true;
    github = await StubGitHub.start();
    githubStarted = true;
    github
      ..userId = gitHubId
      ..login = gitHubLogin;
    server = AtodeServerHarness(
      root,
      serverEnvironment: {
        ...github.serverEnvironment,
        'ATODE_ALLOWED_GITHUB_IDS': '$gitHubId',
        'ATODE_WEB_DIR': web,
        'ATODE_EXTENSION_IDS': chrome.extensionId,
      },
    );
    await server.setUp();
    await server.start();
    serverStarted = true;
    options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
  });

  tearDownAll(() async {
    if (chromeStarted) await chrome.tearDown();
    if (serverStarted) await server.tearDown();
    if (githubStarted) await github.close();
    unpacked?.deleteSync(recursive: true);
  });

  Future<void> waitForText(Page page, String selector, String part) =>
      ExtensionHarness.eventually(() async {
        final found = await page.evaluate<String?>(
          '(s) => document.querySelector(s)?.textContent ?? null',
          args: [selector],
        );
        return found?.contains(part) ?? false;
      }, reason: 'Expected "$part" in $selector.');

  /// Types the server URL, selects "Sign in", and returns the window.
  Future<Page> startSignIn() async {
    await options.bringToFront();
    await options.waitForSelector('[data-test="server-url"]');
    await options.click('[data-test="server-url"]', clickCount: 3);
    await options.keyboard.press(Key.backspace);
    await options.type('[data-test="server-url"]', server.url);
    final opened = chrome.browser.onTargetCreated
        .where((target) => target.url.contains('/oauth/authorize'))
        .first
        .timeout(const Duration(seconds: 30));
    await options.click('[data-action="sign-in"]');
    return (await opened).page;
  }

  /// Signs in with the stub GitHub up to the consent page.
  Future<Page> consentPage() async {
    final window = await startSignIn();
    await window.waitForSelector('#github, #allow', visible: true);
    if (await window.$OrNull('#allow') == null) {
      await Future.wait([
        window.waitForNavigation(wait: Until.networkIdle),
        window.click('#github'),
      ]);
      await window.waitForSelector('#allow', visible: true);
    }
    return window;
  }

  Future<void> save(String name, String badge) async {
    final page = await chrome.openPage(name);
    expect(await chrome.saveThroughWorker(page), badge, reason: name);
    await page.close();
  }

  /// Every value in chrome.storage.local and chrome.storage.session.
  Future<String> allStorage() async =>
      (await chrome.inWorker<String>(
        '() => Promise.all([chrome.storage.local.get(null), '
        'chrome.storage.session.get(null)]).then(JSON.stringify)',
      )) ??
      '';

  test('a save with no sign-in waits in the outbox', () async {
    await save('ac11-a', '…');
    expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
  });

  test('a refused sign-in shows an error and keeps the waiting save', () async {
    final window = await consentPage();
    await window.click('#deny');
    await waitForText(options, '[data-test="notice"]', 'Not invited');
    expect(await options.$$('[data-test="signed-in-as"]'), isEmpty);
    expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
  });

  test(
    'a closed sign-in window shows an error and keeps the waiting save',
    () async {
      final window = await startSignIn();
      await window.close();
      await waitForText(options, '[data-test="notice"]', 'canceled');
      expect(await options.$$('[data-test="signed-in-as"]'), isEmpty);
      expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
    },
  );

  test('a sign-in sends the waiting save, and a new save reaches the server', () async {
    final window = await consentPage();
    await window.click('#allow');
    await waitForText(options, '[data-test="signed-in-as"]', gitHubLogin);
    await ExtensionHarness.eventually(
      () async => (await chrome.waitingLinks()).isEmpty,
      reason: 'The waiting save did not go to the server.',
    );
    await save('ac11-b', '✓');
    expect(await chrome.waitingLinks(), isEmpty);
    // The popup reads the links from the server (GH-77).
    final popup = await chrome.openPopup();
    for (final name in ['ac11-a', 'ac11-b']) {
      await popup.waitForSelector(
        '[data-test="link-row"]:not([data-waiting])[data-url="${chrome.pageUrl(name)}"]',
      );
    }
    await popup.close();
  });

  test('a sign-out removes the tokens and keeps the waiting saves', () async {
    expect(
      await allStorage(),
      anyOf(contains('atode_rt_'), contains('atode_at_')),
      reason: 'the signed-in extension keeps its device tokens',
    );
    // With the server down, a new save waits.
    await server.stop();
    try {
      await save('ac11-c', '…');
      await options.bringToFront();
      await options.click('[data-action="sign-out"]');
      await ExtensionHarness.eventually(
        () async => (await options.$$('[data-test="signed-in-as"]')).isEmpty,
        reason: 'The options page still shows the account.',
        timeout: const Duration(seconds: 30),
      );
      final storage = await allStorage();
      expect(storage, isNot(contains('atode_rt_')));
      expect(storage, isNot(contains('atode_at_')));
      expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-c')]);
    } finally {
      await server.start();
    }
  });
}
