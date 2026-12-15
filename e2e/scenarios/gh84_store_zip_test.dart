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

import 'package:atode_e2e/extension_harness.dart';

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

void main() {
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

  test('GH84-AC10: the loaded files are the Store ZIP, with no key', () {
    expect(chrome.manifest.containsKey('key'), isFalse);
    expect(chrome.manifest['manifest_version'], 3);
    expect(chrome.manifest['version'], pubspecVersion());
  });

  test('GH84-AC10: the load has a random ID, not the unpacked or a Store ID', () {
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
