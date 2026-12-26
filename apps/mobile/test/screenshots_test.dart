/// GH60-AC16: draws the screens of the mobile app in the light and the
/// dark theme, with synthetic links on atode.example, and writes a PNG
/// file for each. It opens no window, and it needs no device.
///
/// It runs only when ATODE_SHOTS names a folder:
///
///     ATODE_SHOTS=/path/to/folder flutter test test/screenshots_test.dart
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _shots = Platform.environment['ATODE_SHOTS'];
final _frame = GlobalKey();

const _url = 'https://atode.example';
const _token = 'synthetic-token-0123456789-abcdefghijklmnop';

/// A widget test has only its test font. This loads each font of the font
/// manifest (the Lucide icons). Inter comes from google_fonts and the
/// assets of the theme package, as in the app.
Future<void> _loadFonts() async {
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
}

const _links = [
  ('dart-on-the-phone', 'Dart on the phone'),
  ('flutter-share-sheet', 'A share sheet in Flutter'),
  ('offline-first', 'Offline first, sync later'),
  ('reading-list', 'A reading list that stays'),
];

void main() {
  /// Draws one screen in each brightness. [connected] starts the app with
  /// saved sync settings and four links on the server. [act] brings the
  /// app to the screen.
  void screen(
    String name, {
    bool connected = false,
    Map<String, List<String>> tags = const {},
    Size size = const Size(390, 780),
    double text = 1,
    Future<void> Function(WidgetTester tester)? act,
  }) {
    for (final brightness in Brightness.values) {
      testWidgets('GH60-AC16 $name, ${brightness.name}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        debugDisableShadows = false;
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.runAsync(_loadFonts);
        useBundledFonts();

        final secrets = memoryArea();
        final server = FakeServer();
        if (connected) {
          secrets.values[StorageAreaSyncSettings.key] = jsonEncode({
            'serverUrl': '$_url/',
            'token': _token,
          });
          var minute = 0;
          for (final (path, title) in _links) {
            server.put(
              LinkState.created(
                Link.capture(
                  url: '$_url/$path',
                  title: title,
                  savedAt: DateTime.utc(2026, 12, 14, 8, minute++),
                  source: LinkSource.manual,
                ).copyWith(tags: tags[path]),
              ),
            );
          }
        }
        final MobileController controller = controllerFor(
          memoryArea(),
          secrets: secrets,
          server: server,
        );
        answerPendingShare(tester, null);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            // A synthetic default server, so no image shows a real host
            // (GH-87).
            child: AtodeMobileApp(
              controller: controller,
              defaultServerUrl: 'https://atode.example.com/',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await act?.call(tester);
        await tester.pumpAndSettle();
        await settleFonts(tester);

        await tester.runAsync(() async {
          final boundary =
              _frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('${_shots!}/$name-${brightness.name}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });
        debugDisableShadows = true;
        debugDefaultTargetPlatformOverride = null;
      }, skip: _shots == null);
    }
  }

  screen('mobile-empty');

  screen(
    'mobile-links',
    connected: true,
    act: (tester) async {
      await sendShare(
        tester,
        SharedItem(text: 'Share to Atode $_url/share-to-atode'),
      );
      await settleSync(tester);
    },
  );

  // GH-126: the session label, the filter, the sessions, and one session.
  const tags = {
    'dart-on-the-phone': ['session:Phone research', 'dart'],
    'flutter-share-sheet': ['session:Phone research', 'dart'],
    'offline-first': ['session:2026-12-14-080200'],
  };
  screen('mobile-session-label', connected: true, tags: tags);

  screen(
    'mobile-tag-filter',
    connected: true,
    tags: tags,
    act: (tester) async {
      await tester.tap(find.byKey(const ValueKey('open-filter')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('filter-tags')), 'dart');
      await tester.tap(find.byKey(const ValueKey('apply-filter')));
    },
  );

  screen(
    'mobile-sessions',
    connected: true,
    tags: tags,
    act: (tester) => goTo(tester, 'sessions'),
  );

  // GH-136: the menu and the archive.
  screen(
    'mobile-menu',
    connected: true,
    tags: tags,
    act: (tester) => tester.tap(find.byKey(const ValueKey('open-menu'))),
  );

  for (final (name, size, text) in [
    ('mobile-landscape', const Size(780, 390), 1.0),
    ('mobile-tabs', const Size(844, 390), 1.0),
    ('mobile-large-text', const Size(390, 780), 2.0),
  ]) {
    screen(name, connected: true, tags: tags, size: size, text: text);
  }

  screen(
    'mobile-archive',
    connected: true,
    act: (tester) => tester.tap(find.byKey(const ValueKey('open-archive'))),
  );

  screen(
    'mobile-session',
    connected: true,
    tags: tags,
    act: (tester) async {
      await goTo(tester, 'sessions');
      await tester.tap(find.text('Phone research'));
    },
  );

  screen('mobile-sync', act: (tester) => goTo(tester, 'settings'));

  screen(
    'mobile-sync-connected',
    act: (tester) async {
      await goTo(tester, 'settings');
      await tester.enterText(find.byKey(const ValueKey('server-url')), _url);
      await tester.enterText(find.byKey(const ValueKey('token')), _token);
      await tester.tap(find.byKey(const ValueKey('save-sync')));
    },
  );
}
