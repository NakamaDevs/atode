/// GH35-AC7: the extension saves a link through the Aspire development
/// stack.
///
/// `python scripts/dev_stack.py check --extension` runs this file against a
/// running stack. It is not in `scenarios/`, so `mise run e2e` does not run
/// it: the E2E checks must not need Aspire (GH35-AC8).
///
/// `ATODE_DEV_SERVER_URL` is the server URL of the stack.
/// `ATODE_DEV_API_TOKEN_FILE` is its `build/dev/api-token` file. The test
/// never prints the token.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final chrome = ExtensionHarness(root);

String need(String name) {
  final value = Platform.environment[name] ?? '';
  if (value.isEmpty) {
    throw StateError(
      '$name is not set. Run this test with '
      '`python scripts/dev_stack.py check --extension`.',
    );
  }
  return value;
}

Future<List<String>> serverUrls(String url, String token) async {
  final client = Client(url)..authKeyProvider = ApiTokenAuth(token);
  try {
    final page = await client.link.list(null, 500, build: 'e2e/1.0.0');
    return [for (final link in page.links) link.url];
  } finally {
    client.close();
  }
}

void main() {
  late final String serverUrl;
  late final String token;

  setUpAll(() async {
    serverUrl = need('ATODE_DEV_SERVER_URL');
    token = File(need('ATODE_DEV_API_TOKEN_FILE')).readAsStringSync().trim();
    await chrome.setUp();
  });

  tearDownAll(chrome.tearDown);

  test(
    'GH35-AC7: a link saved in the extension reaches the server of the stack',
    () async {
      final page = await chrome.openPage('gh35-dev-stack');
      final saved = chrome.pageUrl('gh35-dev-stack');
      expect(await chrome.saveThroughWorker(page), '✓');
      await page.close();
      expect(await serverUrls(serverUrl, token), isNot(contains(saved)));

      final options = await chrome.browser.newPage();
      await options.goto(chrome.extensionUrl('options.html'));
      await options.waitForSelector('[data-test="server-url"]');
      await ExtensionHarness.openTokenSection(options);
      for (final (selector, value) in [
        ('[data-test="server-url"]', serverUrl),
        ('[data-test="token"]', token),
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
        reason: 'The options page never said "Connected.".',
      );
      await ExtensionHarness.eventually(
        () async => (await serverUrls(serverUrl, token)).contains(saved),
        reason: 'The server of the stack never got the link.',
      );
      await options.close();
    },
  );
}
