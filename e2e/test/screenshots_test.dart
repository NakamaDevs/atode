/// Unit tests for the screenshot gallery (GH-46): the list, the committed
/// images, the gallery page, and the check of the text that the images show.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:atode_e2e/screenshot_list.dart';
import 'package:atode_e2e/screenshot_text.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final gallery = Directory(p.join(root, 'docs', 'screenshots'));

/// The first bytes of a PNG with this size: the signature and the IHDR
/// chunk start.
Uint8List pngHeader(int width, int height) {
  final bytes = ByteData(24);
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < 8; i++) {
    bytes.setUint8(i, signature[i]);
  }
  bytes.setUint32(8, 13);
  const ihdr = [0x49, 0x48, 0x44, 0x52];
  for (var i = 0; i < 4; i++) {
    bytes.setUint8(12 + i, ihdr[i]);
  }
  bytes.setUint32(16, width);
  bytes.setUint32(20, height);
  return bytes.buffer.asUint8List();
}

void main() {
  test('GH46-AC1: the PNG files are exactly the files of the list', () {
    final files = [
      for (final file in gallery.listSync().whereType<File>())
        if (p.extension(file.path) == '.png') p.basename(file.path),
    ]..sort();
    final listed = [for (final shot in shots) shot.file]..sort();
    expect(files, listed);
    expect(listed.toSet(), hasLength(listed.length), reason: 'a name twice');
  });

  test('GH46-AC1: the gallery holds no other file', () {
    final others = [
      for (final entry in gallery.listSync())
        if (p.extension(entry.path) != '.png') p.basename(entry.path),
    ]..sort();
    expect(others, ['README.md', 'visible-text.txt']);
  });

  test('GH46-AC2: the gallery page is the text that the list renders', () {
    final page = File(p.join(gallery.path, 'README.md')).readAsStringSync();
    expect(galleryPage(madeFrom: madeFromOf(page)), page);
    for (final shot in shots) {
      expect(page, contains('![${shot.shows}](${shot.file})'));
    }
  });

  test('GH46-AC2: a page without the "Made from" block is refused', () {
    expect(() => madeFromOf('# Screenshots\n'), throwsFormatException);
  });

  test('GH46-AC3: each PNG has the width of its surface at scale 2', () {
    for (final shot in shots) {
      final size = pngSize(
        File(p.join(gallery.path, shot.file)).readAsBytesSync(),
      );
      expect(size.width, shot.surface.width * scale, reason: shot.file);
      expect(size.height, greaterThan(100), reason: shot.file);
    }
  });

  test('GH46-AC3: the surfaces have fixed widths', () {
    expect(Surface.popup.width, 360);
    expect(Surface.options.width, 800);
    expect(Surface.web.width, 1000);
    expect(Surface.admin.width, 1000);
    expect(Surface.signIn.width, 600);
    expect(Surface.desktop.width, 1200);
    expect(Surface.mobile.width, 390);
    expect(scale, 2);
  });

  test('GH46-AC3: pngSize reads the header and refuses other data', () {
    expect(pngSize(pngHeader(720, 1234)), (width: 720, height: 1234));
    expect(
      () => pngSize(Uint8List.fromList('<html>'.codeUnits)),
      throwsFormatException,
    );
    expect(
      () => pngSize(pngHeader(1, 1).sublist(0, 20)),
      throwsFormatException,
    );
  });

  group('GH46-AC4: the text check', () {
    test('accepts the synthetic text', () {
      const text =
          'Atode\nSynced at 14:05.\nA field guide to tide pools\n'
          'www.example.com\nhttps://atode.example.com/\n'
          'Added 2026-12-09 · last used never\n'
          'The server keeps at most 6 links. Delete links to make room.';
      expect(privateText(text), isEmpty);
      expect(privateText('Token\n$placeholderToken\nDone'), isEmpty);
      expect(privateText('docs.example.org and example.net'), isEmpty);
    });

    test('only Options may show the exact Chrome shortcut hint', () {
      const hint = 'Open chrome://extensions/shortcuts.';
      final options = shots.firstWhere((s) => s.surface == Surface.options);
      expect(options.checkText(hint), isEmpty);
      expect(shots.first.checkText(hint), isNotEmpty);
      for (final text in [
        'https://extensions/shortcuts.',
        'chrome://extensions/shortcuts?name=value',
        'chrome://extensions/another',
        '$hint https://local-server/',
      ]) {
        expect(options.checkText(text), isNotEmpty, reason: text);
      }
    });

    test('refuses a host that is not a placeholder', () {
      expect(privateText('github.com'), hasLength(1));
      expect(privateText('see https://news.ycombinator.com/item'), [
        contains('news.ycombinator.com'),
      ]);
      expect(privateText('notexample.com'), hasLength(1));
      expect(privateText('example.com.evil.io'), hasLength(1));
    });

    test('allows another host only when the screen names it', () {
      const text = 'Server URL\nhttps://atode.nakamadevs.com/';
      expect(privateText(text), hasLength(1));
      expect(
        privateText(text, allowedHosts: {'atode.nakamadevs.com'}),
        isEmpty,
      );
    });

    test('refuses a token that is not the placeholder, without its value', () {
      final token = 'atode_${'b' * 20}${'C' * 23}';
      final findings = privateText('Token for Work laptop\n$token');
      expect(findings, hasLength(1));
      expect(findings.single, isNot(contains(token)));
    });

    test('refuses a host next to other characters, or in another script', () {
      for (final text in [
        'github.com-mirror',
        'github.com_x',
        '-secret.corp.com',
        'my_box.corp.internal',
        'сайт.рф',
        'example.xn--p1ai',
        'bücher.de',
      ]) {
        expect(privateText(text), isNotEmpty, reason: text);
      }
    });

    test('refuses a URL with a host of one label, and an IPv6 address', () {
      expect(privateText('http://buildbox:8080/'), isNotEmpty);
      expect(privateText('http://[::1]:8080/'), isNotEmpty);
      expect(privateText('fe80::1ff:fe23:4567:890a'), isNotEmpty);
      expect(privateText('Cannot reach 192.168.1.20.'), isNotEmpty);
    });

    test('refuses a long text that can be a token, without its value', () {
      final hex = 'a1' * 32;
      final findings = privateText('Token\n$hex');
      expect(findings, hasLength(1));
      expect(findings.single, isNot(contains(hex)));
      expect(privateText('ATODE_${'x' * 43}'), isNotEmpty);
    });

    test('accepts a time, a date, and a version number', () {
      expect(privateText('Synced at 14:43. Added 2026-12-09. 0.5.0'), isEmpty);
    });

    test('refuses an IPv4 address and localhost', () {
      expect(privateText('http://127.0.0.1:8080/'), isNotEmpty);
      expect(privateText('203.0.113.9'), isNotEmpty);
      expect(privateText('http://localhost:54321/'), isNotEmpty);
    });
  });

  group('GH46-AC5: visible-text.txt', () {
    late Map<String, String> sections;

    setUpAll(() {
      sections = parseVisibleText(
        File(p.join(gallery.path, 'visible-text.txt')).readAsStringSync(),
      );
    });

    test('has one section for each list entry', () {
      expect(sections.keys, [for (final shot in shots) shot.file]);
      for (final text in sections.values) {
        expect(text.trim(), isNotEmpty);
      }
    });

    test('passes the text check', () {
      for (final shot in shots) {
        expect(
          shot.checkText(fromRecorded(sections[shot.file]!)),
          isEmpty,
          reason: shot.file,
        );
      }
    });

    test('never holds the placeholder token in the token form', () {
      for (final text in sections.values) {
        expect(text, isNot(contains(placeholderToken)));
      }
    });

    test('renders and parses to the same sections', () {
      final again = parseVisibleText(renderVisibleText(sections));
      expect(again, sections);
    });
  });

  test('GH46-AC5: forRecording and fromRecorded are inverse', () {
    final text = 'Token\n$placeholderToken\nDone';
    expect(forRecording(text), 'Token\natode_<placeholder>\nDone');
    expect(fromRecorded(forRecording(text)), text);
  });

  test('GH66-AC1: the desktop and mobile surfaces have images', () {
    for (final surface in [Surface.desktop, Surface.mobile]) {
      final files = [
        for (final shot in shots)
          if (shot.surface == surface) shot.file,
      ];
      expect(files, isNotEmpty, reason: surface.title);
      expect(files.where((f) => f.endsWith('-light.png')), isNotEmpty);
      expect(files.where((f) => f.endsWith('-dark.png')), isNotEmpty);
    }
  });

  test('GH66-AC2: each surface has a light and a dark image', () {
    for (final surface in Surface.values) {
      final files = [
        for (final shot in shots)
          if (shot.surface == surface) shot.file,
      ];
      expect(
        files.where((f) => f.endsWith('-dark.png')),
        isNotEmpty,
        reason: surface.title,
      );
      expect(
        files.where((f) => !f.endsWith('-dark.png')),
        isNotEmpty,
        reason: surface.title,
      );
    }
  });

  test('GH66-AC4: a host under .example is a placeholder', () {
    expect(privateText('https://atode.example/ and atode.example'), isEmpty);
    expect(privateText('docs.atode.example'), isEmpty);
    expect(privateText('notexample'), isEmpty);
    expect(privateText('atode.notexample'), hasLength(1));
    expect(privateText('atode.example.io'), hasLength(1));
    expect(privateText('https://example.evil.io/'), isNotEmpty);
  });

  test('GH66-AC6: the README shows each surface, and a dark image', () {
    final readme = File(p.join(root, 'README.md')).readAsStringSync();
    final shown = RegExp(r'\]\(docs/screenshots/([a-z0-9-]+\.png)\)')
        .allMatches(readme)
        .map((m) => m.group(1)!)
        .toList();
    final surfaces = {for (final file in shown) shotFor(file).surface};
    expect(
      surfaces,
      containsAll([
        Surface.popup,
        Surface.web,
        Surface.admin,
        Surface.desktop,
        Surface.mobile,
      ]),
    );
    expect(shown.where((f) => f.endsWith('-dark.png')), isNotEmpty);
    expect(readme, isNot(contains('they are plain')));
  });

  test('GH46-AC7: the README shows the gallery', () {
    final readme = File(p.join(root, 'README.md')).readAsStringSync();
    expect(readme, contains('\n## Screenshots\n'));
    expect(readme, contains('(docs/screenshots/README.md)'));
    final shown = RegExp(r'\]\(docs/screenshots/([a-z0-9-]+\.png)\)')
        .allMatches(readme)
        .map((m) => m.group(1))
        .toList();
    expect(shown, isNotEmpty);
    expect([for (final shot in shots) shot.file], containsAll(shown));
  });
}
