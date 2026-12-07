/// M6 end-to-end check: Chrome loads every Atode icon at its size.
///
/// `mise run e2e` builds the extension first.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:atode_e2e/extension_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final chrome = ExtensionHarness(
  p.normalize(p.join(Directory.current.path, '..')),
);

void main() {
  setUpAll(chrome.setUp);
  tearDownAll(chrome.tearDown);

  test('M6-AC6: each icon loads in Chrome with its size', () async {
    final icons = chrome.manifest['icons']! as Map;
    expect(icons.keys.toSet(), {'16', '32', '48', '128'});
    expect((chrome.manifest['action']! as Map)['default_icon'], icons);

    // An extension page can load the extension's own files.
    final page = await chrome.browser.newPage();
    await page.goto(chrome.extensionUrl('options.html'));
    for (final MapEntry(key: size, value: path) in icons.entries) {
      final dimensions = await page.evaluate<List<dynamic>>(
        '''(src) => new Promise((done, fail) => {
          const image = new Image();
          image.onload = () => done([image.naturalWidth, image.naturalHeight]);
          image.onerror = () => fail(new Error('Could not load ' + src));
          image.src = src;
        })''',
        args: [chrome.extensionUrl(path as String)],
      );
      expect(dimensions, [int.parse(size as String), int.parse(size)]);
    }
    await page.close();
  });
}
