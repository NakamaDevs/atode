/// GH-111 end-to-end check: a save with no server never clears the link
/// that the server already has (GH111-AC7).
///
/// The Chrome extension and the compiled `atode` binary each save a page
/// again while a real server is stopped. Every link is synthetic. A deployed
/// run does the extension check in the test account of GH-61.
@Timeout(Duration(minutes: 5))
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

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

/// A link saved one day ago, with each field changed one hour later.
LinkState fullState(String url) {
  final now = DateTime.now().toUtc();
  final saved = DateTime.utc(now.year, now.month, now.day - 1, now.hour);
  final changed = saved.add(const Duration(hours: 1));
  return LinkState(
    link:
        Link.capture(
              url: url,
              title: 'Synthetic: saved before',
              savedAt: saved,
              source: LinkSource.manual,
            )
            .copyWith(
              tags: ['dart', 'session:work'],
              favorite: true,
              customAttributes: const {
                'example': {'note': 'synthetic'},
              },
            )
            .markRead(changed)
            .archive(changed),
    readChangedAt: changed,
    archivedChangedAt: changed,
    tagsChangedAt: changed,
    favoriteChangedAt: changed,
    attributesChangedAt: changed,
  );
}

/// Sends [state] as another client would.
Future<void> put(LinkState state) async {
  final client = server.client();
  try {
    await ServerpodSyncBackend(client.link).pushStates([state]);
  } finally {
    client.close();
  }
}

/// The state that the server has for [key].
Future<LinkState> stateOnServer(String key) async {
  final client = server.client();
  try {
    final all = await pullAllChanges(ServerpodSyncBackend(client.link));
    return all.states.singleWhere((state) => state.key == key);
  } finally {
    client.close();
  }
}

void report(String client, LinkState state) => print(
  '$client: tags ${state.link.tags}, read ${state.link.readAt}, '
  'archived ${state.link.archivedAt}, favorite ${state.link.favorite}, '
  'customAttributes ${state.link.customAttributes}',
);

void main() {
  setUpAll(() async {
    await server.setUp();
    await server.start();
  });

  String? savedUnder;
  tearDownAll(() => server.tearDown(savedUnder: savedUnder));

  test('GH111-AC7: a page that the extension saves again with no server '
      'keeps each field', () async {
    await chrome.setUp();
    savedUnder = chrome.pageUrl('');
    addTearDown(chrome.tearDown);

    final options = await chrome.browser.newPage();
    await options.goto(chrome.extensionUrl('options.html'));
    await options.waitForSelector('[data-test="server-url"]');
    await ExtensionHarness.openTokenSection(options);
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

    final before = fullState(chrome.pageUrl('gh111'));
    await put(before);
    expect(await stateOnServer(before.key), before);

    await server.stop();
    final page = await chrome.openPage('gh111');
    expect(await chrome.saveThroughWorker(page), '…');
    expect((await chrome.waitingLinks()).keys, [before.key]);

    await server.start();
    // The popup sends the outbox before it reads the list.
    final popup = await chrome.openPopup();
    await ExtensionHarness.eventually(
      () async => (await chrome.waitingLinks()).isEmpty,
      reason: 'The save stayed in the outbox.',
    );
    await popup.close();

    final after = await stateOnServer(before.key);
    report('extension', after);
    expect(after, before);
  });

  test(
    'GH111-AC7: a link that the CLI saves again with no server keeps '
    'each field',
    skip: server.deployed != null
        ? 'the extension check is enough on a deployed server'
        : false,
    () async {
      final temp = Directory.systemTemp.createTempSync('atode-gh111-e2e-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final binary = p.join(temp.path, 'atode');
      final compiled = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'exe',
        '--output',
        binary,
        p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
      ]);
      expect(compiled.exitCode, 0, reason: '${compiled.stderr}');

      // The token comes from ATODE_TOKEN, so nothing goes to the Keychain.
      Future<ProcessResult> atode(List<String> arguments) => Process.run(
        binary,
        arguments,
        environment: {
          for (final entry in Platform.environment.entries)
            if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
          'ATODE_HOME': p.join(temp.path, 'home'),
          'ATODE_PROFILE': 'gh111',
          'ATODE_TOKEN': server.token,
        },
        includeParentEnvironment: false,
      );

      final login = await atode(['login', '--token', '--server', server.url]);
      expect(login.exitCode, 0, reason: '${login.stderr}');

      // The CLI does not pull this link before it saves the same address.
      final before = fullState('https://atode-e2e.example/gh111/cli');
      await put(before);

      await server.stop();
      final save = await atode(['save', before.link.url, '--title', 'Again']);
      expect(save.exitCode, 0, reason: '${save.stderr}');
      expect(save.stdout, contains('will sync later'));

      await server.start();
      final sync = await atode(['sync']);
      expect(sync.exitCode, 0, reason: '${sync.stderr}');
      expect(sync.stdout, startsWith('Synced: 1 sent, '));

      final after = await stateOnServer(before.key);
      report('cli', after);
      expect(after, before);
    },
  );
}
