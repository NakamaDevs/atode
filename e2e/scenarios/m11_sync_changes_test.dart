/// M11 end-to-end checks: changes and deletes sync between the extension and
/// a real Atode server (M11-AC20, and M11-AC21 against a deployed server).
///
/// `mise run e2e` builds the extension and starts Postgres first. The tests
/// run in order and share one browser, one server, and one database.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
const linksKey = 'atode.links.v1';

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

/// Every state the server has for the token's account, by normalized url.
Future<Map<String, LinkState>> serverStates() async {
  final client = server.client();
  try {
    final states = await pullAllChanges(ServerpodSyncBackend(client.link));
    return {for (final state in states.states) state.key: state};
  } finally {
    client.close();
  }
}

/// Waits until the server's state of [url] passes [check].
Future<LinkState> serverStateOf(
  String url,
  bool Function(LinkState state) check,
  String reason,
) async {
  LinkState? last;
  await ExtensionHarness.eventually(() async {
    last = (await serverStates())[normalizeUrl(url)];
    return last != null && check(last!);
  }, reason: reason);
  return last!;
}

/// Sends [states] with `update`, as another client would.
Future<void> otherClientUpdates(List<LinkState> states) async {
  final client = server.client();
  try {
    await ServerpodSyncBackend(client.link).pushStates(states);
  } finally {
    client.close();
  }
}

/// The links the extension stores, by normalized url.
Future<Map<String, Object?>> localLinks() async =>
    Map<String, Object?>.from((await chrome.stored(linksKey) ?? {}) as Map);

String row(String url) => '[data-test="link-row"][data-url="$url"]';

Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

Future<void> waitForText(Page page, String selector, String text) async {
  await page.bringToFront();
  await ExtensionHarness.eventually(
    () async => (await textOf(page, selector))?.contains(text) ?? false,
    reason:
        'Expected "$text" in $selector, got '
        '"${await textOf(page, selector)}".',
  );
}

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
  await waitForText(options, '[data-test="notice"]', 'Connected.');
  await options.close();
}

/// Turns sync off on the options page.
Future<void> turnOff() async {
  final options = await chrome.browser.newPage();
  await options.goto(chrome.extensionUrl('options.html'));
  await options.waitForSelector('[data-action="turn-off"]');
  await options.click('[data-action="turn-off"]');
  await waitForText(options, '[data-test="notice"]', 'Sync is off.');
  await options.close();
}

/// Saves the page [name] in the extension and waits until the server has
/// it. Returns its url.
Future<String> saveAndSync(String name) async {
  final page = await chrome.openPage(name);
  expect(await chrome.saveThroughWorker(page), '✓');
  await page.close();
  final url = chrome.pageUrl(name);
  await serverStateOf(url, (s) => !s.isDeleted, 'The server never got $url.');
  return url;
}

/// Opens the popup, clicks [action] on the row of [url], and closes it.
/// Sends [message] to the worker from the popup page, as an extension page
/// can. The popup has no Delete since GH-69, so a delete comes this way.
Future<Map<String, Object?>> sendToWorker(Map<String, Object?> message) async {
  final popup = await chrome.openPopup();
  try {
    final reply = await popup.evaluate<Map<dynamic, dynamic>>(
      '(m) => chrome.runtime.sendMessage(m)',
      args: [message],
    );
    return reply.cast<String, Object?>();
  } finally {
    await popup.close();
  }
}

Future<void> clickInPopup(String url, String action) async {
  final popup = await chrome.openPopup();
  await popup.bringToFront();
  await popup.waitForSelector(row(url));
  await popup.click('${row(url)} [data-action="$action"]');
  await Future<void>.delayed(const Duration(milliseconds: 300));
  await popup.close();
}

void main() {
  setUpAll(() async {
    await server.setUp();
    await server.start();
    await chrome.setUp();
    await connect();
  });

  tearDownAll(() async {
    final savedUnder = chrome.pageUrl('');
    try {
      await chrome.tearDown();
    } finally {
      await server.tearDown(savedUnder: savedUnder);
    }
  });

  // The links that the tests below delete, for the reset check.
  final deletedHere = <String>[];
  final deletedThere = <String>[];
  final deletedLinks = <String, Object?>{};

  test(
    'M11-AC20 (1): read and archive in the popup reach the server',
    () async {
      final url = await saveAndSync('m11-read');
      await clickInPopup(url, 'read');
      await serverStateOf(
        url,
        (s) => s.link.isRead,
        'The server never got the read state.',
      );
      await clickInPopup(url, 'archive');
      final state = await serverStateOf(
        url,
        (s) => s.link.isArchived,
        'The server never got the archive state.',
      );
      expect(state.link.isRead, isTrue);
      expect(state.readChangedAt.isAfter(state.link.savedAt), isTrue);
    },
  );

  test('M11-AC20 (2): read, tags, and favorite from another client reach the '
      'popup and the local store', () async {
    final url = await saveAndSync('m11-remote-change');
    final stored = (await serverStates())[normalizeUrl(url)]!;
    final now = DateTime.now().toUtc();
    await otherClientUpdates([
      stored.copyWith(
        link: stored.link
            .markRead(now)
            .copyWith(tags: ['e2e', 'm11'], favorite: true),
        readChangedAt: now,
        tagsChangedAt: now,
        favoriteChangedAt: now,
      ),
    ]);
    final popup = await chrome.openPopup();
    await popup.bringToFront();
    await popup.waitForSelector('${row(url)}.read');
    await popup.close();
    final local = (await localLinks())[normalizeUrl(url)]! as Map;
    expect(local['tags'], ['e2e', 'm11']);
    expect(local['favorite'], isTrue);
    expect(local['readAt'], isNotNull);
  });

  test(
    'M11-AC20 (3): a delete in the extension is a tombstone on the server',
    () async {
      final url = await saveAndSync('m11-delete-here');
      // GH69-AC14: the worker refuses a live link, then deletes it when
      // it is archived.
      expect(
        await sendToWorker({
          'type': 'delete',
          'normalizedUrl': normalizeUrl(url),
        }),
        {'error': 'Archive the link first.'},
      );
      await clickInPopup(url, 'archive');
      await serverStateOf(
        url,
        (s) => s.link.isArchived,
        'The server never got the archive.',
      );
      deletedLinks[normalizeUrl(url)] = (await localLinks())[normalizeUrl(url)];
      expect(
        await sendToWorker({
          'type': 'delete',
          'normalizedUrl': normalizeUrl(url),
        }),
        {'ok': true},
      );
      await serverStateOf(
        url,
        (s) => s.isDeleted,
        'The server never got the delete.',
      );
      expect((await localLinks()).containsKey(normalizeUrl(url)), isFalse);
      expect(await server.serverUrls(), isNot(contains(url)));
      deletedHere.add(url);
    },
  );

  test('M11-AC20 (4): a delete from another client leaves the popup', () async {
    final url = await saveAndSync('m11-delete-there');
    deletedLinks[normalizeUrl(url)] = (await localLinks())[normalizeUrl(url)];
    final stored = (await serverStates())[normalizeUrl(url)]!;
    await otherClientUpdates([
      stored.copyWith(deletedAt: DateTime.now().toUtc()),
    ]);
    final popup = await chrome.openPopup();
    await popup.bringToFront();
    await ExtensionHarness.eventually(
      () async => await popup.$OrNull(row(url)) == null,
      reason: 'The row of the deleted link stayed in the popup.',
    );
    await popup.close();
    expect((await localLinks()).containsKey(normalizeUrl(url)), isFalse);
    deletedThere.add(url);
  });

  test('M11-AC20 (5): after a reset the deleted links stay deleted, also when '
      'the extension still had them', () async {
    expect(deletedLinks, hasLength(2));
    // A client that missed both deletes: the links are back in the store.
    await chrome.inWorker<void>(
      '''async (key, links) => {
          const stored = (await chrome.storage.local.get(key))[key] ?? {};
          await chrome.storage.local.set({[key]: {...stored, ...links}});
        }''',
      [linksKey, deletedLinks],
    );
    expect((await localLinks()).keys, containsAll(deletedLinks.keys));

    // Turning sync off and on starts the sync over: every local link is
    // pushed again, and the pull starts from no cursor.
    await turnOff();
    await connect();

    await ExtensionHarness.eventually(() async {
      final local = await localLinks();
      return deletedLinks.keys.every((key) => !local.containsKey(key));
    }, reason: 'A deleted link came back in the extension after the reset.');
    final states = await serverStates();
    for (final url in [...deletedHere, ...deletedThere]) {
      expect(states[normalizeUrl(url)]!.isDeleted, isTrue, reason: url);
    }
    final listed = await server.serverUrls();
    expect(listed, isNot(contains(deletedHere.single)));
    expect(listed, isNot(contains(deletedThere.single)));
  });
}
