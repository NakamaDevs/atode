/// GH-77 Part 4, end to end: the Chrome extension keeps no link library and
/// reads from a server with 150,000 links with GoodLinks `customAttributes`
/// (GH77-AC35 to AC38, AC41, AC42, AC45).
///
/// `mise run e2e` builds the extension and starts Postgres first. The check
/// seeds a local database, so a deployed run skips it.
@Timeout(Duration(minutes: 10))
library;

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

/// The size of the owner's GoodLinks library, rounded up (#77).
const libraryLinks = 150000;

/// The most time of one step of the person (GH77-AC45).
const stepLimit = Duration(seconds: 3);

const seeded = 'https://example.com/gh77/';

String row(String url) => '[data-test="link-row"][data-url="$url"]';

/// Each key of `chrome.storage.local`.
Future<List<String>> storageKeys() async => [
  ...(await chrome.inWorker<List<dynamic>>(
    'async () => Object.keys(await chrome.storage.local.get(null))',
  ))!.cast<String>(),
];

/// True when the server has a live link with [url]. It reads the database,
/// because a feed call for 150,000 links is slow, and the check of the
/// server log below must see only the calls of the extension.
Future<bool> onServer(String url) async => (await server.sql(
  "SELECT count(*) FROM link WHERE url = '$url' AND \"deletedAt\" IS NULL",
)).trim().split('\n').any((line) => line.trim() == '1');

Future<int> rowCount(Page popup) async =>
    (await popup.$$('[data-test="link-row"]')).length;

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
  '$seeded' || g,
  '$seeded' || g,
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

  const old = 'https://example.com/gh77-old/';

  test(
    'GH77-AC42: the first start after the update removes the old library '
    'and keeps the change that the old sync did not send',
    skip: deployedRun ? 'runs on the local build only' : false,
    () async {
      Map<String, Object?> link(String name) => Link.capture(
        url: '$old$name',
        title: 'Old store $name',
        savedAt: DateTime.utc(2026, 12, 1),
        source: LinkSource.manual,
      ).toJson();
      // The worker of this install sets the flag at its first start. Wait
      // for it, or it can set the flag after the old data is in place.
      await ExtensionHarness.eventually(
        () async => await chrome.stored('atode.store.v2') == true,
        reason: 'The worker did not end its first start.',
      );
      // The data of extension 0.12.0 after a sync: one link for each key,
      // the cursor of the sync, and one save that it did not send. Plus
      // the single value of 0.11.0. The flag of the new version goes, as
      // if the new worker never ran.
      await chrome.inWorker<void>(
        '''async (items) => {
          await chrome.storage.local.remove('atode.store.v2');
          await chrome.storage.local.set(items);
        }''',
        [
          {
            'atode.link/${old}one': link('one'),
            'atode.link/${old}two': link('two'),
            'atode.links.v1': {'${old}three': link('three')},
            'atode.sync.v1': {
              'cursor': 'link:12',
              'pending': ['${old}one'],
              'changes': <String, Object?>{},
              'syncedAt': '2026-12-14T10:00:00.000Z',
            },
          },
        ],
      );
      await chrome.stopWorker();
      // The popup is an event, so Chrome starts a new worker, as after an
      // update.
      final popup = await chrome.openPopup();
      await ExtensionHarness.eventually(
        () async => await chrome.stored('atode.store.v2') == true,
        reason: 'The new worker did not remove the old library.',
      );
      await popup.close();

      final keys = await storageKeys();
      expect(keys.where((key) => key.startsWith('atode.link')), isEmpty);
      expect(keys, isNot(contains('atode.sync.v1')));
      expect((await chrome.waitingLinks()).keys, ['${old}one']);

      final after = await chrome.openPopup();
      expect(await rowCount(after), 1);
      expect(
        await after.$OrNull('${row('${old}one')}[data-waiting="true"]'),
        isNotNull,
      );
      await after.close();
    },
  );

  test(
    'GH77-AC45: the popup lists, searches, saves, and changes a link with '
    '$libraryLinks links on the server, and the extension keeps no library',
    skip: deployedRun ? 'seeds a local database' : false,
    () async {
      await seedLibrary(libraryLinks);
      // The start of the server made one feed call of its own. Only the
      // calls from here are those of the extension.
      final logStart = server.log.length;
      // Sign-in sends the save that waited from the old library.
      await connect();
      await ExtensionHarness.eventually(
        () async => (await chrome.waitingLinks()).isEmpty,
        reason: 'The save of the old library stayed in the outbox.',
      );
      expect(await onServer('${old}one'), isTrue);

      // GH77-AC35: the popup opens with the 50 newest links.
      var watch = Stopwatch()..start();
      final popup = await chrome.openPopup();
      final open = watch.elapsed;
      print('popup open with $libraryLinks links on the server: $open');
      expect(open, lessThan(stepLimit));
      expect(await rowCount(popup), 50);
      expect(await popup.$OrNull(row('${old}one')), isNotNull);
      expect(await popup.$OrNull(row('$seeded$libraryLinks')), isNotNull);

      watch = Stopwatch()..start();
      await popup.click('[data-action="more"]');
      await ExtensionHarness.eventually(
        () async => await rowCount(popup) == 100,
        reason: '"More" did not add the next 50 links.',
      );
      print('"More": ${watch.elapsed}');
      expect(watch.elapsed, lessThan(stepLimit));

      // GH77-AC36: a search for one link, and the worst case: no match,
      // so the server reads each title.
      Future<Duration> search(
        String query,
        Future<bool> Function() done,
      ) async {
        await popup.click('[data-test="search"]', clickCount: 3);
        await popup.keyboard.press(Key.backspace);
        await popup.type('[data-test="search"]', query);
        final watch = Stopwatch()..start();
        await popup.keyboard.press(Key.enter);
        await ExtensionHarness.eventually(
          done,
          reason: 'The search for "$query" did not end.',
        );
        return watch.elapsed;
      }

      final target = '$seeded${libraryLinks ~/ 2}';
      final found = await search(
        'goodlinks ${libraryLinks ~/ 2}',
        () async =>
            await rowCount(popup) == 1 &&
            await popup.$OrNull(row(target)) != null,
      );
      print('search with one match: $found');
      expect(found, lessThan(stepLimit));

      // GH77-AC41: a change of a link that came with no customAttributes
      // keeps them on the server.
      await popup.click('${row(target)} [data-action="read"]');
      await popup.waitForSelector('${row(target)} [data-action="unread"]');
      expect(
        (await server.sql(
          'SELECT ("readAt" IS NOT NULL)::text || \' \' || '
          '("customAttributes"->\'goodlinks\'->\'fields\'->>\'id\') '
          "FROM link WHERE url = '$target'",
        )).trim(),
        contains('true synthetic-${libraryLinks ~/ 2}'),
      );

      final none = await search(
        'no-link-has-this-word',
        () async => await popup.$OrNull('[data-test="empty"]') != null,
      );
      print('search with no match: $none');
      expect(none, lessThan(stepLimit));
      await popup.close();

      // GH77-AC37: a save goes to the server at once.
      final page = await chrome.openPage('gh77-after');
      watch = Stopwatch()..start();
      expect(await chrome.saveThroughWorker(page), '✓');
      print('one save: ${watch.elapsed}');
      expect(watch.elapsed, lessThan(stepLimit));
      expect(await onServer(chrome.pageUrl('gh77-after')), isTrue);
      await page.close();

      // No library in the browser: the settings, the cache of 50 links,
      // and small flags.
      final bytes = await chrome.inWorker<int>(
        'async () => await chrome.storage.local.getBytesInUse(null)',
      );
      print('chrome.storage.local bytes in use: $bytes');
      expect(bytes, lessThan(1024 * 1024));
      final keys = await storageKeys();
      print('chrome.storage.local keys: $keys');
      expect(keys.where((key) => key.startsWith('atode.link')), isEmpty);
      expect(keys, isNot(contains('atode.sync.v1')));
      expect(
        (await chrome.stored('atode.recent.v1'))! as List,
        hasLength(lessThanOrEqualTo(50)),
      );

      // The extension asked for pages only: no feed call of the old sync.
      final calls = RegExp(r'link\.(\w+)')
          .allMatches(server.log.substring(logStart));
      final methods = {for (final call in calls) call[1]};
      print('link methods in the server log: $methods');
      expect(methods, containsAll(['recent', 'search', 'save', 'update']));
      expect(methods, isNot(contains('list')));
      expect(methods, isNot(contains('changes')));
    },
  );
}
