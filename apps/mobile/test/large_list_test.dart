// GH-108: the lists stay fast with a large library.
import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  for (final archived in [false, true]) {
    final list = archived ? 'archived-links' : 'links';
    testWidgets('GH108-AC1 a jump to the end of "$list" builds only the rows '
        'near it', (tester) async {
      answerPendingShare(tester, null);
      final area = memoryArea();
      await tester.runAsync(
        () => KeyedLinkStore(area).writeAll(
          put: [
            for (var i = 0; i < 400; i++)
              () {
                final link = Link.capture(
                  url: 'https://a$i.example/',
                  title: 'Title $i',
                  savedAt: DateTime.utc(2026).add(Duration(minutes: i)),
                  source: LinkSource.manual,
                );
                return archived ? link.archive(DateTime.utc(2026, 2)) : link;
              }(),
          ],
        ),
      );
      await pumpApp(tester, AtodeMobileApp(controller: controllerFor(area)));
      if (archived) {
        await tester.tap(find.byKey(const ValueKey('open-archive')));
        await tester.pumpAndSettle();
      }

      final built = <String>{};
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget case Text(:final data?)
            when data.startsWith('Title ')) {
          built.add(data);
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(ValueKey(list)),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      // The page of the last rows loads.
      await tester.pump();
      await tester.pump();
      debugOnRebuildDirtyWidget = null;

      expect(find.text('Title 0'), findsOneWidget);
      expect(built, contains('Title 0'));
      expect(built.length, lessThan(60));
      await tester.pumpAndSettle();
      await tester.pump(AnchoredList.settleTime);
    });
  }

  testWidgets('GH108-AC9 and AC10: the list keeps its place when links come, '
      'and after a new start', (tester) async {
    answerPendingShare(tester, null);
    final area = memoryArea();
    Link link(int i) => Link.capture(
      url: 'https://a$i.example/',
      title: 'Title $i',
      savedAt: DateTime.utc(2026).add(Duration(minutes: i)),
      source: LinkSource.manual,
    );
    final store = KeyedLinkStore(area);
    await tester.runAsync(
      () => store.writeAll(put: [for (var i = 0; i < 400; i++) link(i)]),
    );
    final controller = controllerFor(area);
    await pumpApp(tester, AtodeMobileApp(controller: controller));
    tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('links')),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .jumpTo(10007);
    await tester.pumpAndSettle();
    await tester.pump(AnchoredList.settleTime);
    await tester.pumpAndSettle();
    final titles = find.textContaining('Title ');
    final shown = tester.widget<Text>(titles.at(2)).data!;
    final place = tester.getTopLeft(find.text(shown));

    // The store in memory waits with timers, so pump runs them.
    var loaded = false;
    unawaited(
      KeyedLinkStore(area)
          .writeAll(put: [for (var i = 400; i < 450; i++) link(i)])
          .then((_) => controller.load())
          .then((_) => loaded = true),
    );
    for (var i = 0; i < 100 && !loaded; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(loaded, isTrue);
    expect(controller.live.length, 450);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(shown)), place);

    // A new start of the app.
    await tester.pumpWidget(const SizedBox());
    answerPendingShare(tester, null);
    await pumpApp(tester, AtodeMobileApp(controller: controllerFor(area)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(shown)), place);
  });
}
