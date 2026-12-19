@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/web/web_files.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('atode-web-');
    addTearDown(() => dir.delete(recursive: true));
  });

  void write(String name, String text) {
    final file = File('${dir.path}/$name')..createSync(recursive: true);
    file.writeAsStringSync(text);
  }

  String typeOf(WebFile file) =>
      '${file.mimeType.primaryType}/${file.mimeType.subType}';

  group('M10-AC1 to AC3: the files are read once at start', () {
    test('/ and /index.html are index.html', () {
      write('index.html', '<title>Atode</title>');
      final files = WebFiles.load(dir.path)!;
      for (final path in ['/', '/index.html']) {
        final file = files.lookup(path)!;
        expect(utf8.decode(file.bytes), '<title>Atode</title>');
        expect(typeOf(file), 'text/html');
        expect(file.cacheControl, 'no-cache');
      }
    });

    test('GH53: /invite and /recover are index.html too', () {
      write('index.html', '<title>Atode</title>');
      write('main.dart.js', 'x');
      final files = WebFiles.load(dir.path)!;
      for (final path in ['/invite', '/recover']) {
        final file = files.lookup(path)!;
        expect(utf8.decode(file.bytes), '<title>Atode</title>');
        expect(file.cacheControl, 'no-cache');
      }
      expect(files.lookup('/invite/x'), isNull);
      expect(files.length, 2);
    });

    test('/delete-account is index.html too, with no sign-in', () {
      write('index.html', '<title>Atode</title>');
      final files = WebFiles.load(dir.path)!;
      final file = files.lookup('/delete-account')!;
      expect(utf8.decode(file.bytes), '<title>Atode</title>');
      expect(files.lookup('/delete-account/x'), isNull);
    });

    test('each file has the content type of its extension', () {
      write('index.html', '');
      write('main.dart.js', 'x');
      write('styles.css', 'x');
      write('icons/icon.svg', 'x');
      write('icons/icon.png', 'x');
      final files = WebFiles.load(dir.path)!;
      expect(typeOf(files.lookup('/main.dart.js')!), 'text/javascript');
      expect(typeOf(files.lookup('/styles.css')!), 'text/css');
      expect(typeOf(files.lookup('/icons/icon.svg')!), 'image/svg+xml');
      expect(typeOf(files.lookup('/icons/icon.png')!), 'image/png');
    });

    test('GH65-AC4 a font has the type font/ttf', () {
      write('index.html', '');
      write('fonts/Inter-Regular.ttf', 'x');
      final files = WebFiles.load(dir.path)!;
      expect(typeOf(files.lookup('/fonts/Inter-Regular.ttf')!), 'font/ttf');
    });

    test('GH65-AC5 each file has a strong ETag from its SHA-256', () {
      write('index.html', 'a');
      final files = WebFiles.load(dir.path)!;
      expect(
        files.lookup('/')!.etag,
        '"ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb"',
      );
    });

    test('a path that is not a file at start is not found', () {
      write('index.html', '');
      final outside = File('${dir.parent.path}/atode-outside.txt')
        ..writeAsStringSync('secret');
      addTearDown(outside.deleteSync);
      final files = WebFiles.load(dir.path)!;
      write('late.js', 'added after start');
      for (final path in [
        '/../atode-outside.txt',
        '/%2e%2e/atode-outside.txt',
        '/missing.js',
        '/late.js',
        '',
        'index.html',
        '/icons/',
      ]) {
        expect(files.lookup(path), isNull, reason: path);
      }
    });

    test('a link in the directory is not served', () {
      write('index.html', '');
      final target = File('${dir.parent.path}/atode-link-target.txt')
        ..writeAsStringSync('secret');
      addTearDown(target.deleteSync);
      Link('${dir.path}/linked.txt').createSync(target.path);
      expect(WebFiles.load(dir.path)!.lookup('/linked.txt'), isNull);
    });
  });

  group('M10-AC5: the start log names the web app', () {
    test('with files', () {
      write('index.html', '');
      write('main.dart.js', 'x');
      expect(
        describeWebApp(dir.path, WebFiles.load(dir.path)),
        'Web app: 2 files from ${dir.path}.',
      );
    });

    test('with none', () {
      expect(
        describeWebApp(dir.path, null),
        'WARNING Web app: no index.html in ${dir.path}, so GET / goes on '
        'to Serverpod.',
      );
    });
  });

  group('M10-AC5: no web app', () {
    test('a missing directory', () {
      expect(WebFiles.load('${dir.path}/missing'), isNull);
    });

    test('a directory without index.html', () {
      write('main.dart.js', 'x');
      expect(WebFiles.load(dir.path), isNull);
    });
  });
}
