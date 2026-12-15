/// GH-76 end-to-end check: the Chrome extension keeps and syncs 150,000
/// links with GoodLinks `customAttributes` (GH76-AC1, AC7, AC8).
///
/// `mise run e2e` builds the extension and starts Postgres first. The check
/// seeds a local database, so a deployed run skips it.
@Timeout(Duration(minutes: 20))
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

/// The size of the owner's GoodLinks library, rounded up (#76).
const libraryLinks = 150000;

/// The start of the key of each link in the extension store.
const linkPrefix = 'atode.link/';

/// How many keys of `chrome.storage.local` start with [prefix].
Future<int> storedLinkKeys([String prefix = linkPrefix]) async =>
    (await chrome.inWorker<int>(
      '''async (prefix) => {
      const keys = chrome.storage.local.getKeys
        ? await chrome.storage.local.getKeys()
        : Object.keys(await chrome.storage.local.get(null));
      return keys.filter((k) => k.startsWith(prefix)).length;
    }''',
      [prefix],
    ))!;

/// Seeds [count] links with a `goodlinks` namespace of about 1 KiB into
/// the account of the token, in one SQL statement. The local database has
/// one token. Every clock is the `savedAt` of the link, as for a new link:
/// a clock before it is not a valid state.
Future<void> seedLibrary(int count) => server.sql('''
WITH owner AS (
  SELECT c."accountId", c.id AS "clientId"
  FROM api_token t JOIN client c ON c.id = t."clientId" LIMIT 1
)
INSERT INTO link (url, "normalizedUrl", title, "savedAt", tags, favorite,
  "readAt", "archivedAt", source, "readChangedAt", "archivedChangedAt",
  "tagsChangedAt", "favoriteChangedAt", "attributesChangedAt", "deletedAt",
  "changeSeq", "accountId", "clientId", "customAttributes")
SELECT
  'https://example.com/gh76/' || g,
  'https://example.com/gh76/' || g,
  'Synthetic GoodLinks link ' || g,
  saved,
  '[]'::json, false, NULL, NULL, 'manual',
  saved, saved, saved, saved, saved, NULL,
  nextval('link_id_seq'),
  owner."accountId",
  owner."clientId",
  jsonb_build_object('goodlinks', jsonb_build_object(
    'fields', jsonb_build_object(
      'id', 'synthetic-' || g,
      'summary', repeat('s', 300),
      'author', 'Synthetic Author',
      'tags', jsonb_build_array('one', 'two'),
      'wordCount', 1234),
    'highlights', jsonb_build_array(jsonb_build_object(
      'id', 'h' || g, 'content', repeat('h', 300), 'note', '')),
    'source', 'goodlinks',
    'importedAt', '2026-12-15T00:00:00.000Z'))
FROM generate_series(1, $count) AS g, owner,
  LATERAL (SELECT timestamp '2020-01-01' + g * interval '1 minute' AS saved) AS t;
''');

/// Opens the options page, saves the server URL and token, and waits for
/// "Connected.".
Future<void> connect() async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-test="server-url"]');
  for (final (selector, value) in [
    ('[data-test="server-url"]', server.url),
    ('[data-test="token"]', server.token),
  ]) {
    await options.click(selector, clickCount: 3);
    await options.keyboard.press(Key.backspace);
    await options.type(selector, value);
  }
  await options.click('[data-action="save"]');
  await ExtensionHarness.eventually(
    () async =>
        (await options.evaluate<String?>(
          '() => document.querySelector(\'[data-test="notice"]\')'
          '?.textContent ?? null',
        ))?.contains('Connected.') ??
        false,
    reason: 'The options page did not say "Connected.".',
  );
  await options.close();
}

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await chrome.setUp();
  });

  tearDownAll(() async {
    if (deployedRun) return;
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  test(
    'GH76-AC1: the manifest asks for unlimitedStorage, and Chrome gives the '
    'same install warnings as without it',
    skip: deployedRun ? 'runs on the local build only' : false,
    () async {
      final manifest = chrome.manifest;
      expect(manifest['permissions'], contains('unlimitedStorage'));
      final without = {
        ...manifest,
        'permissions': [
          for (final permission in manifest['permissions']! as List)
            if (permission != 'unlimitedStorage') permission,
        ],
      };
      final warnings = await chrome.inWorker<List<Object?>>(
        '''async (withIt, withoutIt) => {
          const a = await chrome.management.getPermissionWarningsByManifest(withIt);
          const b = await chrome.management.getPermissionWarningsByManifest(withoutIt);
          return [a, b];
        }''',
        [jsonEncode(manifest), jsonEncode(without)],
      );
      print('install warnings with and without unlimitedStorage: $warnings');
      expect(warnings![0], warnings[1]);
    },
  );

  test(
    'GH76-AC8: links of the old single value stay after the update',
    skip: deployedRun ? 'runs on the local build only' : false,
    () async {
      final old = {
        for (final name in ['one', 'two', 'three'])
          'https://example.com/gh76-old/$name': Link.capture(
            url: 'https://example.com/gh76-old/$name',
            title: 'Old store $name',
            savedAt: DateTime.utc(2026, 12, 1),
            source: LinkSource.manual,
          ).toJson(),
      };
      // The data of an extension before 0.12.0. Then the worker stops, and
      // the next event starts a new one, as after an update.
      await chrome.inWorker<void>(
        "async (old) => { await chrome.storage.local.set({'atode.links.v1': old}); }",
        [old],
      );
      await chrome.stopWorker();
      final popup = await chrome.openPopup();
      for (final name in ['one', 'two', 'three']) {
        expect(
          await popup.$OrNull(
            '[data-test="link-row"]'
            '[data-url="https://example.com/gh76-old/$name"]',
          ),
          isNotNull,
        );
      }
      // A message from the popup is an event, so Chrome starts the worker.
      await popup.evaluate<Object?>(
        '() => chrome.runtime.sendMessage({type: "ping"})',
      );
      await popup.close();
      await ExtensionHarness.eventually(
        () async => await chrome.stored('atode.links.v1') == null,
        reason: 'The new worker did not move atode.links.v1.',
      );
      expect(await storedLinkKeys(), 3);
    },
  );

  test(
    'GH76-AC7: the extension syncs $libraryLinks links with GoodLinks '
    'attributes, and a later save is fast',
    skip: deployedRun ? 'seeds a local database' : false,
    () async {
      await seedLibrary(libraryLinks);
      final sync = Stopwatch()..start();
      await connect();
      await ExtensionHarness.eventually(
        () async =>
            await storedLinkKeys('${linkPrefix}https://example.com/gh76/') ==
            libraryLinks,
        reason: 'The extension did not store $libraryLinks links.',
        timeout: const Duration(minutes: 15),
      );
      print('first sync of $libraryLinks links: ${sync.elapsed}');
      final bytes = await chrome.inWorker<int>(
        'async () => await chrome.storage.local.getBytesInUse(null)',
      );
      print('chrome.storage.local bytes in use: $bytes');
      expect(bytes, greaterThan(10 * 1024 * 1024));

      final page = await chrome.openPage('gh76-after-sync');
      final save = Stopwatch()..start();
      expect(await chrome.saveThroughWorker(page), '✓');
      print('one save after the sync: ${save.elapsedMilliseconds} ms');
      expect(save.elapsed, lessThan(const Duration(seconds: 1)));
      await page.close();
    },
  );
}
