/// GH-66: draws the screens of the desktop app for the gallery, in the
/// light and the dark color scheme, with synthetic links. It opens no
/// window. Run it in `apps/desktop`, as `scripts/screenshots.sh` does:
///
///     ATODE_GALLERY_OUT=/path flutter test \
///         ../../e2e/capture/flutter/desktop_gallery_test.dart
library;

import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shad/shad.dart';

import '../../../apps/desktop/test/support.dart';
import 'gallery_support.dart';

const _links = [
  ('https://example.com/dart-on-the-desktop', 'Dart on the desktop'),
  ('https://example.org/flutter-on-linux', 'Flutter on Linux'),
  ('https://example.net/offline-first', 'Offline first, sync later'),
  ('https://example.com/reading-list', 'A reading list that stays'),
];

void main() {
  /// Draws one screen in each brightness. [signedIn] starts the app with a
  /// session, four links, and a good sync. [act] brings the app to the
  /// screen.
  void screen(
    String name, {
    bool signedIn = true,
    Future<void> Function(WidgetTester tester)? act,
  }) {
    for (final brightness in Brightness.values) {
      testWidgets('GH-66 $name, ${brightness.name}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        tester.view.physicalSize = const Size(2400, 1520);
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.runAsync(() => loadFonts(monospace: true));
        // The save dialog reads the clipboard. It is empty here.
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
        useBundledFonts();

        final app = TestApp();
        if (signedIn) {
          await app.signInBefore();
          for (final (url, title) in _links) {
            await app.service.save(url, title: title);
          }
        }
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: AtodeDesktopApp(controller: app.controller, openUrl: (_) {}),
          ),
        );
        await app.controller.load();
        await tester.pumpAndSettle();
        if (signedIn) {
          await app.controller.syncNow();
          await tester.pumpAndSettle();
        }
        await act?.call(tester);
        await tester.pumpAndSettle();
        await settleFonts(tester);
        await writeShot(tester, '$name-${brightness.name}');
        debugDisableShadows = true;
        debugDefaultTargetPlatformOverride = null;
      }, skip: galleryOut == null);
    }
  }

  screen('desktop-sign-in', signedIn: false);

  screen('desktop-links');

  screen(
    'desktop-details',
    act: (tester) async {
      await tester.enterText(find.byKey(const Key('search')), 'offline');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('link-tile')));
    },
  );

  screen(
    'desktop-save',
    act: (tester) async {
      // The button is pressed without a pointer: a pointer on the button
      // shows its tooltip behind the dialog.
      tester
          .widget<ShadIconButton>(find.byKey(const Key('save-link')))
          .onPressed!();
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('url')),
        'https://example.org/a-new-link',
      );
    },
  );

  screen(
    'desktop-settings',
    act: (tester) => tester.tap(find.byKey(const Key('open-settings'))),
  );
}
