/// GH60-AC10: draws the five screens of the release evidence in the light
/// and the dark theme, with synthetic links on atode.example, and writes a
/// PNG file for each. It opens no window.
///
/// It runs only when ATODE_SHOTS names a folder:
///
///     ATODE_SHOTS=/path/to/folder flutter test test/screenshots_test.dart
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

final _shots = Platform.environment['ATODE_SHOTS'];
final _frame = GlobalKey();

/// A widget test has only its test font. This loads each font of the font
/// manifest (the Lucide icons), and a fixed-width font of the system for
/// the set-up line. Inter comes from google_fonts and the assets of the
/// theme package, as in the app.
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
  await (FontLoader('monospace')..addFont(
        File('/System/Library/Fonts/SFNSMono.ttf')
            .readAsBytes()
            .then(ByteData.sublistView),
      ))
      .load();
  // The serif font of the reader (GH73-AC9).
  final georgia = FontLoader('Georgia');
  for (final face in ['', ' Bold', ' Italic', ' Bold Italic']) {
    georgia.addFont(
      File('/System/Library/Fonts/Supplemental/Georgia$face.ttf')
          .readAsBytes()
          .then(ByteData.sublistView),
    );
  }
  await georgia.load();
}

/// Waits until google_fonts has loaded each font that the screen asked for.
Future<void> _settleFonts(WidgetTester tester) async {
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
  }
}

Future<void> _openSave(WidgetTester tester) =>
    tester.tap(find.byKey(const Key('save-link')));

Future<void> _openSettings(WidgetTester tester) =>
    tester.tap(find.byKey(const Key('open-settings')));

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

        useBundledFonts();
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
        await _settleFonts(tester);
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

  // GH-126: the session label, the list of sessions, and one session.
  Future<void> withSessions(TestApp app) async {
    await signedInWithLinks(app);
    for (final (i, (url, _)) in _links.indexed) {
      if (i == 3) continue;
      await app.service.setTags(url, [
        i == 0 ? 'session:Desktop research' : 'session:2026-12-19-143205',
      ]);
    }
    await app.service.archive(_links[2].$1);
  }

  screen(
    'desktop-session-label',
    arrange: withSessions,
    act: (tester, app) => app.controller.syncNow(),
  );

  screen(
    'desktop-sessions',
    arrange: withSessions,
    act: (tester, app) async {
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-sessions')));
    },
  );

  screen(
    'desktop-session',
    arrange: withSessions,
    act: (tester, app) async {
      await app.controller.syncNow();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-sessions')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2026-12-19-143205'));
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

  Future<void> longRead(TestApp app) async {
    await signedInWithLinks(app);
    const url = 'https://atode.example/a-long-read';
    app.server.put(
      LinkState.created(
        Link(
          url: url,
          normalizedUrl: url,
          title: 'A long read about offline sync',
          savedAt: DateTime.utc(2026, 12, 14, 9),
          source: LinkSource.manual,
          customAttributes: {
            'goodlinks': {
              'source': 'goodlinks',
              'importedAt': '2026-12-14T00:00:00.000Z',
              'fields': {
                'summary':
                    'Why a local copy first, and a sync later, keeps a '
                    'reading list fast on every device.',
                'author': 'Synthetic Author',
                'wordCount': 1150,
              },
              'highlights': [
                {
                  'id': 'h1',
                  'content':
                      'A change goes to the local copy first, so it works '
                      'with no network.',
                  'note': 'The rule of the desktop app.',
                  'createdAt': 1765000100,
                },
              ],
            },
          },
        ),
      ),
    );
    app.server.articles[url] = '''
# The local copy comes first

Each change goes to the local copy of the device first. The sync sends it
later, when the network is there.

> A reader that waits for the network is a reader that waits.

## What the sync keeps

- The read and archived state of each link
- The tags and the favorite mark
- The GoodLinks data of an import
''';
  }

  Future<void> openLongRead(WidgetTester tester, TestApp app) async {
    await app.controller.syncNow();
    await tester.pumpAndSettle();
    await tester.tap(find.text('A long read about offline sync'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('details-reader')));
  }

  screen('desktop-reader', arrange: longRead, act: openLongRead);

  screen(
    'desktop-reader-article-failed',
    arrange: (app) async {
      await longRead(app);
      app.server.articleFailures.add(const SocketException('offline'));
    },
    act: (tester, app) async {
      await openLongRead(tester, app);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('reader-article-retry')));
    },
  );

  screen(
    'desktop-reader-search',
    arrange: longRead,
    act: (tester, app) async {
      await openLongRead(tester, app);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reader-search')),
        'local copy',
      );
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
    },
  );

  screen(
    'desktop-reader-notes',
    arrange: longRead,
    act: (tester, app) async {
      await openLongRead(tester, app);
      await tester.pumpAndSettle();
      await app.controller.saveNote(
        'Read again before the sync review. The queue part matters most.',
      );
      await app.controller.addTag('sync');
      await app.controller.addTag('offline');
    },
  );

  screen(
    'desktop-reader-highlights',
    arrange: longRead,
    act: (tester, app) async {
      await openLongRead(tester, app);
      await tester.pumpAndSettle();
      await app.controller.addHighlight(
        'The sync sends it later, when the network is there.',
      );
      final made = app.controller.reader!.highlights.firstWhere(
        (highlight) => !highlight.fromGoodLinks,
      );
      await app.controller.saveHighlightNote(
        made.id!,
        'This is the part to explain in the review.',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(Key('reader-highlight-${made.id}')),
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
