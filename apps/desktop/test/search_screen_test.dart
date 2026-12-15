/// GH-97: the filter panel, "Show more", and the note of the desktop
/// screen (GH97-AC15 to AC17).
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support.dart';

LinkState serverLink(
  String path,
  String title, {
  int minutes = 0,
  List<String> tags = const [],
}) => LinkState.created(
  Link.capture(
    url: 'https://example.com/$path',
    title: title,
    savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: minutes)),
    source: LinkSource.chromeExtension,
  ).copyWith(tags: tags),
);

void main() {
  String? clipboardText;
  final opened = <String>[];

  Future<void> show(WidgetTester tester, TestApp app) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return clipboardText == null ? null : {'text': clipboardText};
        }
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    useBundledFonts();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: app.controller, openUrl: opened.add),
    );
    await app.controller.load();
    await tester.pumpAndSettle();
    // google_fonts loads Inter from the assets in real time. Wait for it,
    // so that no load ends after the test.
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
    await tester.pumpAndSettle();
  }

  testWidgets('GH97-AC15: the filter panel asks link.find with the tags', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    app.server.put(serverLink('rail', 'Rail maps', tags: ['travel']));
    app.server.put(serverLink('sea', 'Sea maps', minutes: 1));
    await show(tester, app);

    await tester.tap(find.byKey(const Key('search-filters')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('filter-tags')), 'travel');
    await tester.tap(find.byKey(const Key('apply-filters')));
    await tester.pumpAndSettle();

    expect(app.server.findCalls.last.query.tags, ['travel']);
    expect(find.text('Rail maps'), findsOneWidget);
    expect(find.text('Sea maps'), findsNothing);
    expect(find.text('Filters (on)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clear-filters')));
    await tester.pumpAndSettle();
    expect(app.controller.search.hasFilters, isFalse);
  });

  testWidgets('GH97-AC15: a date that is not valid shows an error', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    await show(tester, app);
    await tester.tap(find.byKey(const Key('search-filters')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('filter-from')), '2026-13-40');
    await tester.tap(find.byKey(const Key('apply-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Write the from date as YYYY-MM-DD.'), findsOneWidget);
    expect(app.server.findCalls, isEmpty);
  });

  testWidgets('GH97-AC16: "Show more" adds the next page', (tester) async {
    final app = TestApp();
    await app.signInBefore();
    for (var i = 0; i < 60; i++) {
      app.server.put(serverLink('p$i', 'Paged $i', minutes: i));
    }
    await show(tester, app);
    await tester.enterText(find.byKey(const Key('search')), 'paged');
    await tester.pumpAndSettle();
    expect(app.controller.links, hasLength(50));

    await tester.dragUntilVisible(
      find.byKey(const Key('show-more')),
      find.byType(ListView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('show-more')));
    await tester.pumpAndSettle();
    expect(app.server.findCalls.last.cursor, '50');
    expect(app.controller.links, hasLength(60));
    expect(find.byKey(const Key('show-more')), findsNothing);
  });

  testWidgets('GH97-AC17: the note says why the filters are off', (
    tester,
  ) async {
    final app = TestApp();
    await app.signInBefore();
    app.server.offline = true;
    await show(tester, app);
    await tester.tap(find.byKey(const Key('search-filters')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('filter-tags')), 'travel');
    await tester.tap(find.byKey(const Key('apply-filters')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('search-note'))).data,
      startsWith('The server did not answer.'),
    );
  });
}
