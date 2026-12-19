// GH-108: the lists stay fast with a large library.
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/ui/atode_app.dart';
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
      await tester.pump();
      debugOnRebuildDirtyWidget = null;

      expect(find.text('Title 0'), findsOneWidget);
      expect(built, contains('Title 0'));
      expect(built.length, lessThan(60));
      await tester.pumpAndSettle();
    });
  }
}
