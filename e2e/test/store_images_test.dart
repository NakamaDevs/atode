/// GH84-AC6: the committed Chrome Web Store images, and their checks.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:atode_e2e/screenshot_text.dart';
import 'package:atode_e2e/store_images.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final folder = Directory(p.join(root, storeImagesFolder));

/// The start of a PNG with this color type, and then a chunk [next].
Uint8List png(int colorType, String next) {
  final bytes = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add([0, 0, 0, 13, ...'IHDR'.codeUnits])
    ..add([0, 0, 0, 1, 0, 0, 0, 1, 8, colorType, 0, 0, 0])
    ..add([0, 0, 0, 0])
    ..add([0, 0, 0, 0, ...next.codeUnits, 0, 0, 0, 0]);
  return bytes.takeBytes();
}

void main() {
  test('GH84-AC6: the list has 5 screenshots, a small tile, and a marquee '
      'tile', () {
    final sizes = [for (final one in storeImages) (one.width, one.height)];
    expect(sizes, [
      for (var i = 0; i < 5; i++) (1280, 800),
      (440, 280),
      (1400, 560),
    ]);
  });

  test('GH84-AC6: the folder holds exactly the files of the list', () {
    final files = [
      for (final entry in folder.listSync()) p.basename(entry.path),
    ]..sort();
    expect(
      files,
      [for (final one in storeImages) one.file, storeTextFile]..sort(),
    );
  });

  test('GH84-AC6: each file has its exact size and no alpha', () {
    for (final one in storeImages) {
      final bytes = File(p.join(folder.path, one.file)).readAsBytesSync();
      expect(pngSize(bytes), (
        width: one.width,
        height: one.height,
      ), reason: one.file);
      expect(pngHasAlpha(bytes), isFalse, reason: one.file);
    }
  });

  test('GH84-AC6: the visible text has the headline, and no local build, '
      'private host, address, or token', () {
    final texts = parseVisibleText(
      File(p.join(folder.path, storeTextFile)).readAsStringSync(),
    );
    expect(texts.keys, [for (final one in storeImages) one.file]);
    for (final one in storeImages) {
      expect(texts[one.file], contains(one.headline), reason: one.file);
      expect(storeTextFindings(texts[one.file]!), isEmpty, reason: one.file);
    }
  });

  test('GH84-AC6: listing.md names each file and its headline, in order', () {
    final listing = File(
      p.join(root, 'apps', 'chrome_extension', 'store', 'listing.md'),
    ).readAsStringSync();
    var last = -1;
    for (final one in storeImages) {
      final at = listing.indexOf('`${one.file}` | ${one.headline} |');
      expect(at, greaterThan(last), reason: one.file);
      last = at;
    }
  });

  test('the text check refuses a local build and private text', () {
    expect(storeTextFindings('Atode\nSave this page'), isEmpty);
    expect(storeTextFindings('https://atode.nakamadevs.com/'), isEmpty);
    expect(storeTextFindings('A device name'), isEmpty);
    for (final text in [
      'Atode Dev',
      'http://localhost:8190/',
      'https://github.com/',
      '127.0.0.1',
      'reader@mail.test',
    ]) {
      expect(storeTextFindings(text), isNotEmpty, reason: text);
    }
  });

  test('the alpha check reads the color type and the tRNS chunk', () {
    expect(pngHasAlpha(png(2, 'IDAT')), isFalse);
    expect(pngHasAlpha(png(6, 'IDAT')), isTrue);
    expect(pngHasAlpha(png(4, 'IDAT')), isTrue);
    expect(pngHasAlpha(png(2, 'tRNS')), isTrue);
    expect(
      () => pngHasAlpha(Uint8List.fromList('<html>'.codeUnits)),
      throwsFormatException,
    );
  });

  test('the page of an image escapes its text', () {
    final page = storeImagePage(
      const StoreImage(
        'x.png',
        width: 1280,
        height: 800,
        headline: 'a <b> & c',
        picture: StorePicture.popup,
      ),
      picture: 'popup.png',
    );
    expect(page, contains('a &lt;b&gt; &amp; c'));
    expect(page, contains('src="popup.png"'));
  });
}
