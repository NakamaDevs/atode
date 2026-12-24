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
File checkedStoreZip(String version) => checkedZip(
  File(p.join(storeDir, 'atode-chrome-extension-$version-store.zip')),
);

/// The GitHub ZIP of this version, after its line in SHA256SUMS matches.
File checkedGitHubZip(String version) => checkedZip(
  File(p.join(root, 'build', 'atode-chrome-extension-$version.zip')),
);

/// [zip], after its line in build/store/SHA256SUMS matches.
File checkedZip(File zip) {
  final name = p.basename(zip.path);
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
  group(
    'GH84-AC12',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    ac12,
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

  test('a click with no server keeps the save in the outbox', () async {
    final page = await chrome.openPage('store-a');
    expect(await chrome.saveThroughWorker(page), '…');
    final links = await chrome.waitingLinks();
    expect(links, hasLength(1));
    expect(jsonEncode(links), contains('Atode E2E store-a'));
    await page.close();
  });

  test('a second save of the page shows = and keeps one link', () async {
    final page = await chrome.openPage('store-a');
    expect(await chrome.saveThroughWorker(page), '=');
    expect(await chrome.waitingLinks(), hasLength(1));
    await page.close();
  });

  test('the waiting saves stay after the service worker restarts', () async {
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
  });
}

/// The options page of one loaded extension, and its sign-in steps.
final class OptionsPage {
  OptionsPage(this.chrome, this.page, this.serverUrl);

  final ExtensionHarness chrome;
  final Page page;
  final String serverUrl;

  static Future<OptionsPage> open(
    ExtensionHarness chrome,
    String serverUrl,
  ) async {
    final page = await chrome.browser.newPage();
    await page.goto(chrome.extensionUrl('options.html'));
    return OptionsPage(chrome, page, serverUrl);
  }

  Future<void> waitForText(String selector, String part) =>
      ExtensionHarness.eventually(() async {
        final found = await page.evaluate<String?>(
          '(s) => document.querySelector(s)?.textContent ?? null',
          args: [selector],
        );
        return found?.contains(part) ?? false;
      }, reason: 'Expected "$part" in $selector.');

  Future<bool> get signedIn async =>
      (await page.$$('[data-test="signed-in-as"]')).isNotEmpty;

  /// Types the server URL, selects "Sign in", and returns the window.
  Future<Page> startSignIn() async {
    await page.bringToFront();
    await page.waitForSelector('[data-test="server-url"]');
    await page.click('[data-test="server-url"]', clickCount: 3);
    await page.keyboard.press(Key.backspace);
    await page.type('[data-test="server-url"]', serverUrl);
    final opened = chrome.browser.onTargetCreated
        .where(
          (target) =>
              target.url.contains('/oauth/authorize') &&
              target.url.contains(chrome.extensionId),
        )
        .first
        .timeout(const Duration(seconds: 30));
    await page.click('[data-action="sign-in"]');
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

  /// A full sign-in as [login].
  Future<void> signIn(String login) async {
    final window = await consentPage();
    await window.click('#allow');
    await waitForText('[data-test="signed-in-as"]', login);
  }
}

/// Saves the page [name] through [chrome] and checks the badge.
Future<void> save(ExtensionHarness chrome, String name, String badge) async {
  final page = await chrome.openPage(name);
  expect(await chrome.saveThroughWorker(page), badge, reason: name);
  await page.close();
}

/// Every value in chrome.storage.local and chrome.storage.session of
/// [chrome].
Future<String> allStorage(ExtensionHarness chrome) async =>
    (await chrome.inWorker<String>(
      '() => Promise.all([chrome.storage.local.get(null), '
      'chrome.storage.session.get(null)]).then(JSON.stringify)',
    )) ??
    '';

/// Starts the stub GitHub and a local server that allows [extensionIds],
/// for this run only.
Future<(StubGitHub, AtodeServerHarness)> startServer(
  List<String> extensionIds,
) async {
  final web = p.join(root, 'build', 'web');
  if (!File(p.join(web, 'main.dart.js')).existsSync()) {
    fail('Run `mise run web:build` first: $web is not built.');
  }
  final github = await StubGitHub.start();
  github
    ..userId = gitHubId
    ..login = gitHubLogin;
  final server = AtodeServerHarness(
    root,
    serverEnvironment: {
      ...github.serverEnvironment,
      'ATODE_ALLOWED_GITHUB_IDS': '$gitHubId',
      'ATODE_WEB_DIR': web,
      'ATODE_EXTENSION_IDS': extensionIds.join(','),
    },
  );
  await server.setUp();
  await server.start();
  return (github, server);
}

/// GH84-AC11: the optional account flows of the Store load, against a
/// local server with a new database and the stub GitHub.
void ac11() {
  late ExtensionHarness chrome;
  late AtodeServerHarness server;
  late StubGitHub github;
  late OptionsPage options;
  Directory? unpacked;
  var chromeStarted = false;
  var serverStarted = false;

  setUpAll(() async {
    final folder = unpacked = await unpack(checkedStoreZip(pubspecVersion()));
    // Chrome first: the server must allow the ID of this load.
    chrome = ExtensionHarness(root, buildDir: folder.path);
    await chrome.setUp();
    chromeStarted = true;
    (github, server) = await startServer([chrome.extensionId]);
    serverStarted = true;
    options = await OptionsPage.open(chrome, server.url);
  });

  tearDownAll(() async {
    if (chromeStarted) await chrome.tearDown();
    if (serverStarted) {
      await server.tearDown();
      await github.close();
    }
    unpacked?.deleteSync(recursive: true);
  });

  test('a save with no sign-in waits in the outbox', () async {
    await save(chrome, 'ac11-a', '…');
    expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
  });

  test('a refused sign-in shows an error and keeps the waiting save', () async {
    final window = await options.consentPage();
    await window.click('#deny');
    await options.waitForText('[data-test="notice"]', 'Not invited');
    expect(await options.signedIn, isFalse);
    expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
  });

  test(
    'a closed sign-in window shows an error and keeps the waiting save',
    () async {
      final window = await options.startSignIn();
      await window.close();
      await options.waitForText('[data-test="notice"]', 'canceled');
      expect(await options.signedIn, isFalse);
      expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-a')]);
    },
  );

  test('a sign-in sends the waiting save, and a new save reaches the server', () async {
    await options.signIn(gitHubLogin);
    await ExtensionHarness.eventually(
      () async => (await chrome.waitingLinks()).isEmpty,
      reason: 'The waiting save did not go to the server.',
    );
    await save(chrome, 'ac11-b', '✓');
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
      await allStorage(chrome),
      anyOf(contains('atode_rt_'), contains('atode_at_')),
      reason: 'the signed-in extension keeps its device tokens',
    );
    // With the server down, a new save waits.
    await server.stop();
    try {
      await save(chrome, 'ac11-c', '…');
      await options.page.bringToFront();
      await options.page.click('[data-action="sign-out"]');
      await ExtensionHarness.eventually(
        () async => !await options.signedIn,
        reason: 'The options page still shows the account.',
        timeout: const Duration(seconds: 30),
      );
      final storage = await allStorage(chrome);
      expect(storage, isNot(contains('atode_rt_')));
      expect(storage, isNot(contains('atode_at_')));
      expect((await chrome.waitingLinks()).keys, [chrome.pageUrl('ac11-c')]);
    } finally {
      await server.start();
    }
  });
}

/// GH84-AC12: move from the unpacked GitHub build to the Store build
/// through the server, with both in one profile.
void ac12() {
  late ExtensionHarness github;
  late ExtensionHarness store;
  late AtodeServerHarness server;
  late StubGitHub stub;
  late OptionsPage githubOptions;
  late OptionsPage storeOptions;
  final unpacked = <Directory>[];
  var githubStarted = false;
  var storeStarted = false;
  var serverStarted = false;
  final names = ['ac12-a', 'ac12-b', 'ac12-c'];

  setUpAll(() async {
    final version = pubspecVersion();
    final githubFolder = await unpack(checkedGitHubZip(version));
    unpacked.add(githubFolder);
    final storeFolder = await unpack(checkedStoreZip(version));
    unpacked.add(storeFolder);
    github = ExtensionHarness(root, buildDir: githubFolder.path);
    await github.setUp();
    githubStarted = true;
    store = ExtensionHarness.sameBrowser(github, storeFolder.path);
    await store.setUp();
    storeStarted = true;
    (stub, server) = await startServer([github.extensionId, store.extensionId]);
    serverStarted = true;
    githubOptions = await OptionsPage.open(github, server.url);
    storeOptions = await OptionsPage.open(store, server.url);
  });

  tearDownAll(() async {
    if (storeStarted) await store.tearDown();
    if (githubStarted) await github.tearDown();
    if (serverStarted) {
      await server.tearDown();
      await stub.close();
    }
    for (final folder in unpacked) {
      folder.deleteSync(recursive: true);
    }
  });

  test('both builds run side by side in one profile', () {
    expect(github.extensionId, unpackedId);
    expect(store.extensionId, isNot(unpackedId));
    expect(github.manifest.containsKey('key'), isTrue);
    expect(store.manifest.containsKey('key'), isFalse);
    // GH131-AC4, AC4b: the two release ZIPs have the default name.
    expect(github.manifest['name'], 'Atode');
    expect(store.manifest['name'], 'Atode');
  });

  test('the GitHub build sends its waiting saves after a sign-in', () async {
    for (final name in names) {
      await save(github, name, '…');
    }
    expect(await github.waitingLinks(), hasLength(names.length));
    await githubOptions.signIn(gitHubLogin);
    await ExtensionHarness.eventually(
      () async => (await github.waitingLinks()).isEmpty,
      reason: 'The GitHub build did not send its waiting saves.',
    );
  });

  test('the Store build lists every save of the GitHub build and changes nothing in it', () async {
    final before = await allStorage(github);
    expect(await store.waitingLinks(), isEmpty);
    await storeOptions.signIn(gitHubLogin);
    final popup = await store.openPopup();
    for (final name in names) {
      await popup.waitForSelector(
        '[data-test="link-row"]:not([data-waiting])[data-url="${github.pageUrl(name)}"]',
      );
    }
    await popup.close();
    expect(await allStorage(github), before);
    // The GitHub build still runs and still saves.
    await save(github, 'ac12-after', '✓');
    expect(await githubOptions.signedIn, isTrue);
  });
}
