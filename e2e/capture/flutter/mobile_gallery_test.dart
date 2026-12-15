/// GH-66: draws the screens of the mobile app for the gallery, in the
/// light and the dark color scheme, with synthetic links. It needs no
/// device. Run it in `apps/mobile`, as `scripts/screenshots.sh` does:
///
///     ATODE_GALLERY_OUT=/path flutter test \
///         ../../e2e/capture/flutter/mobile_gallery_test.dart
library;

import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../apps/mobile/test/support.dart' hide settleFonts;
import 'gallery_support.dart';

const _url = 'https://atode.example.com';

/// A text of the right form that no server issued. The token field is a
/// password field, so no image and no text file shows it.
final _token = 'synthetic-${'x' * 33}';

const _links = [
  ('https://example.com/dart-on-the-phone', 'Dart on the phone'),
  ('https://example.org/flutter-share-sheet', 'A share sheet in Flutter'),
  ('https://example.net/offline-first', 'Offline first, sync later'),
  ('https://example.com/reading-list', 'A reading list that stays'),
];

void main() {
  /// Draws one screen in each brightness. [connected] starts the app with
  /// saved sync settings and four links on the server. [act] brings the
  /// app to the screen.
  void screen(
    String name, {
    bool connected = false,
    Future<void> Function(WidgetTester tester)? act,
  }) {
    for (final brightness in Brightness.values) {
      testWidgets('GH-66 $name, ${brightness.name}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        tester.view.physicalSize = const Size(780, 1560);
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.runAsync(loadFonts);
        useBundledFonts();

        final secrets = memoryArea();
        final server = FakeServer();
        if (connected) {
          secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
            'serverUrl': '$_url/',
            'token': _token,
          });
          var minute = 0;
          for (final (url, title) in _links) {
            server.put(
              LinkState.created(
                Link.capture(
                  url: url,
                  title: title,
                  savedAt: DateTime.utc(2026, 12, 14, 8, minute++),
                  source: LinkSource.manual,
                ),
              ),
            );
          }
        }
        final controller = controllerFor(
          memoryArea(),
          secrets: secrets,
          server: server,
        );
        answerPendingShare(tester, null);
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            // A synthetic default server: the gallery shows no real host
            // (GH46-AC9, GH-87).
            child: AtodeMobileApp(
              controller: controller,
              defaultServerUrl: '$_url/',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await act?.call(tester);
        await tester.pumpAndSettle();
        await settleFonts(tester);
        await writeShot(tester, '$name-${brightness.name}');
        debugDisableShadows = true;
        debugDefaultTargetPlatformOverride = null;
      }, skip: galleryOut == null);
    }
  }

  screen('mobile-empty');

  screen(
    'mobile-links',
    connected: true,
    act: (tester) async {
      await sendShare(
        tester,
        SharedItem(text: 'Share to Atode https://example.org/share-to-atode'),
      );
      await settleSync(tester);
    },
  );

  screen(
    'mobile-sync',
    act: (tester) => tester.tap(find.byKey(const ValueKey('open-sync'))),
  );

  screen(
    'mobile-sync-connected',
    act: (tester) async {
      await tester.tap(find.byKey(const ValueKey('open-sync')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('server-url')), _url);
      await tester.enterText(find.byKey(const ValueKey('token')), _token);
      await tester.tap(find.byKey(const ValueKey('save-sync')));
    },
  );
}
