/// Shared code of the two Flutter gallery tests (GH-66). A test draws a
/// screen of an app to `<name>.png` in the folder that ATODE_GALLERY_OUT
/// names, and it writes the text of the screen to `<name>.txt`.
///
/// These files are not part of the `e2e` package: they run with
/// `flutter test` in the folder of an app, with the packages of that app.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// The folder for the images, or null when the test must not run.
final galleryOut = Platform.environment['ATODE_GALLERY_OUT'];

/// The key of the RepaintBoundary around the app.
final frame = GlobalKey();

/// A widget test has only its test font. This loads each font of the font
/// manifest (the Lucide icons), and for the set-up line of the desktop app
/// a fixed-width font of macOS. Inter comes from google_fonts and the
/// assets of the theme package, as in the app.
Future<void> loadFonts({bool monospace = false}) async {
  final manifest = jsonDecode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<Object?>;
  for (final entry in manifest.cast<Map<String, Object?>>()) {
    final loader = FontLoader(entry['family']! as String);
    for (final font
        in (entry['fonts']! as List<Object?>).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
  if (monospace) {
    await (FontLoader('monospace')..addFont(
          File('/System/Library/Fonts/SFNSMono.ttf')
              .readAsBytes()
              .then(ByteData.sublistView),
        ))
        .load();
  }
}

/// Waits until google_fonts has loaded each font that the screen asked for.
Future<void> settleFonts(WidgetTester tester) async {
  for (var round = 0; round < 2; round++) {
    var done = false;
    void finish([Object? _]) => done = true;
    GoogleFonts.pendingFonts().then(finish, onError: finish);
    for (var i = 0; i < 400 && !done; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(done, isTrue, reason: 'the font loads did not end');
    await tester.pumpAndSettle();
  }
}

/// The text that the screen shows, from top to bottom: each text, and the
/// text of each field that is not a password field. An icon is a glyph of
/// the Lucide font, and it is not text.
String visibleText(WidgetTester tester) {
  final found = <(Offset, String)>[];
  void add(Element element, String text) {
    if (text.trim().isEmpty) return;
    final box = element.renderObject! as RenderBox;
    found.add((box.localToGlobal(Offset.zero), text.trim()));
  }

  for (final element in find.byType(RichText).evaluate()) {
    final span = (element.widget as RichText).text;
    if (span.style?.fontFamily?.contains('Lucide') ?? false) continue;
    add(element, span.toPlainText());
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final field = element.widget as EditableText;
    if (!field.obscureText) add(element, field.controller.text);
  }
  found.sort((a, b) {
    final rows = a.$1.dy.compareTo(b.$1.dy);
    return rows != 0 ? rows : a.$1.dx.compareTo(b.$1.dx);
  });
  return [for (final (_, text) in found) text].join('\n');
}

/// Writes the image of the app and its text.
Future<void> writeShot(WidgetTester tester, String name) async {
  final text = visibleText(tester);
  await tester.runAsync(() async {
    final boundary =
        frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = Directory(galleryOut!);
    await out.create(recursive: true);
    await File('${out.path}/$name.png').writeAsBytes(png!.buffer.asUint8List());
    await File('${out.path}/$name.txt').writeAsString('$text\n');
  });
}
