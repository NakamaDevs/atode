// GH-108: the list stays fast with a large library.
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support.dart';

void main() {
  testWidgets('GH108-AC1 a jump to the end builds only the rows near it', (
    tester,
  ) async {
    useBundledFonts();
    final app = TestApp();
    await app.signInBefore();
    await app.controller.load();
    await tester.pumpWidget(
      AtodeDesktopApp(controller: app.controller, openUrl: (_) {}),
    );
    // google_fonts loads Inter in real time. No load may end after the test.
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
      await tester.pumpAndSettle();
    }

    // After the first sync, which reads the empty store again.
    await app.controller.window.show(
      MemoryLinkSnapshot([
        for (var i = 0; i < 150000; i++)
          Link(
            url: 'https://a.example/$i',
            normalizedUrl: 'https://a.example/$i',
            title: 'Title $i',
            savedAt: DateTime.utc(2026),
            source: LinkSource.manual,
          ),
      ]),
    );
    app.controller.select(null);
    await tester.pumpAndSettle();

    final built = <String>{};
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget case final LinkTile tile) built.add(tile.link.url);
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const Key('links')),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final watch = Stopwatch()..start();
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    // The page of the last rows loads.
    await tester.pump();
    printOnFailure('jump: ${watch.elapsedMilliseconds} ms');
    debugOnRebuildDirtyWidget = null;

    expect(find.text('Title 149999'), findsOneWidget);
    expect(built, contains('https://a.example/149999'));
    expect(built.length, lessThan(60));
    await tester.pumpAndSettle();
    await tester.pump(AnchoredList.settleTime);
  });
}
