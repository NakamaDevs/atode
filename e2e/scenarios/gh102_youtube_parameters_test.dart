/// GH-102, end to end: a YouTube plan page that gets a new `ybp` is one
/// link in the panel and on the server (GH102-AC6).
///
/// The check opens no YouTube page. It gives the addresses to the worker
/// handler that the popup uses.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

void main() {
  setUpAll(() async {
    if (deployedRun) return;
    await server.setUp();
    await server.start();
    await chrome.setUp();
    await chrome.connect(server.url, server.token);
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
    'GH102-AC6: three ybp values of one YouTube plan page are one entry',
    skip: deployedRun ? 'runs on the local build only' : false,
    () async {
      const page = 'https://www.youtube.com/premium/student?ybp=';
      Future<Object?> save(String url) => chrome.inWorker<Object?>(
        '''async (url) => (await globalThis.atodeSaveTab(
          {url, title: 'YouTube Premium'})).outcome''',
        [url],
      );
      expect(await save('${page}Sg0IBhIJdW5saW1pdGVk4AEB'), 'created');
      expect(await save('${page}IgsICxIHc3R1ZGVudDoCCA4%3D'), 'duplicate');
      expect(await save('${page}IgsICxIHc3R1ZGVudEoN'), 'duplicate');

      final popup = await chrome.openPopup();
      expect(await popup.$$('[data-test="link-row"]'), hasLength(1));
      await popup.close();
      final count = await server.sql(
        "SELECT count(*) FROM link WHERE url LIKE '$page%'",
      );
      expect(
        count.trim().split('\n').map((line) => line.trim()),
        contains('1'),
      );
    },
  );
}
