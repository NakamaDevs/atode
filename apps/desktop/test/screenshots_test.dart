/// GH60-AC10: draws the five screens of the release evidence in the light
/// and the dark theme, with synthetic links on atode.example, and writes a
/// PNG file for each. It opens no window.
///
/// It runs only when ATODE_SHOTS names a folder:
///
///     ATODE_SHOTS=/path/to/folder flutter test test/screenshots_test.dart
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

final _shots = Platform.environment['ATODE_SHOTS'];
final _frame = GlobalKey();

/// The Material app on macOS draws text in the system font and its icons
/// in MaterialIcons. A widget test has neither until they are loaded.
Future<void> _loadFonts() async {
  final cache = p.join(
    Platform.environment['FLUTTER_ROOT']!,
    'bin/cache/artifacts/material_fonts',
  );
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  await (FontLoader(
    '.AppleSystemUIFont',
  )..addFont(bytes('/System/Library/Fonts/SFNS.ttf'))).load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(bytes(p.join(cache, 'MaterialIcons-Regular.otf')))).load();
  await (FontLoader(
    'monospace',
  )..addFont(bytes('/System/Library/Fonts/SFNSMono.ttf'))).load();
}

Future<void> _openSave(WidgetTester tester) =>
    tester.tap(find.byTooltip('Save a link'));

Future<void> _openSettings(WidgetTester tester) =>
    tester.tap(find.byTooltip('Settings'));

const _links = [
  ('https://atode.example/dart-on-the-desktop', 'Dart on the desktop'),
  ('https://atode.example/flutter-on-linux', 'Flutter on Linux'),
  ('https://atode.example/offline-first', 'Offline first, sync later'),
  ('https://atode.example/reading-list', 'A reading list that stays'),
];

void main() {
  /// Draws one screen in each brightness. [arrange] prepares the data
  /// before the app starts, and [act] brings the app to the screen.
  void screen(
    String name, {
    Future<void> Function(TestApp app)? arrange,
    Future<void> Function(WidgetTester tester, TestApp app)? act,
  }) {
    for (final brightness in Brightness.values) {
      testWidgets('GH60-AC10 $name, ${brightness.name}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        debugDisableShadows = false;
        tester.view.physicalSize = const Size(2400, 1520);
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.runAsync(_loadFonts);
        // The save dialog reads the clipboard. It is empty here.
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );

        final app = TestApp();
        await arrange?.call(app);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: AtodeDesktopApp(controller: app.controller, openUrl: (_) {}),
          ),
        );
        await app.controller.load();
        await tester.pumpAndSettle();
        await act?.call(tester, app);
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          final boundary =
              _frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File(p.join(_shots!, '$name-${brightness.name}.png'));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });
        debugDisableShadows = true;
        debugDefaultTargetPlatformOverride = null;
      }, skip: _shots == null);
    }
  }

  Future<void> signedInWithLinks(TestApp app) async {
    await app.signInBefore();
    for (final (url, title) in _links) {
      await app.service.save(url, title: title);
    }
  }

  screen('desktop-sign-in');

  screen(
    'desktop-not-synced',
    arrange: (app) async {
      await signedInWithLinks(app);
      app.server.offline = true;
    },
    act: (tester, app) async {
      await app.timers.elapse(const Duration(seconds: 2));
    },
  );

  screen(
    'desktop-search-details',
    arrange: signedInWithLinks,
    act: (tester, app) async {
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search')), 'offline');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('link-tile')));
    },
  );

  screen(
    'desktop-unread',
    arrange: signedInWithLinks,
    act: (tester, app) async {
      await app.controller.syncNow();
    },
  );

  screen(
    'desktop-save',
    arrange: signedInWithLinks,
    act: (tester, app) async {
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await _openSave(tester);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('url')),
        'https://atode.example/a-new-link',
      );
    },
  );

  screen(
    'desktop-settings',
    arrange: signedInWithLinks,
    act: (tester, app) async {
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await _openSettings(tester);
    },
  );
}
