import 'package:atode_desktop/src/ui/atode_app.dart';
import 'package:atode_desktop/src/ui/reader_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'show_app.dart';
import 'support.dart';

/// Whether the control with the focus is [target] or is in it.
bool focusIn(Finder target) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  return find
      .descendant(
        of: target,
        matching: find.byElementPredicate((element) => element == focused),
        matchRoot: true,
      )
      .evaluate()
      .isNotEmpty;
}

/// The row whose own focus node has the focus. A button in the row does not
/// count.
String? focusedRow() {
  final focused = FocusManager.instance.primaryFocus;
  if (focused?.debugLabel != 'link row') return null;
  return focused!.context!
      .findAncestorWidgetOfExactType<LinkTile>()!
      .link
      .title;
}

final reader = find.byType(ReaderView);
final search = find.byKey(const Key('search'));

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// Shows three links, uses the search field, and selects the second link.
Future<TestApp> selectAfterSearch(WidgetTester tester) async {
  final app = await showApp(
    tester,
    links: [
      savedLink('one', minutes: 3),
      savedLink('two', minutes: 2),
      savedLink('three', minutes: 1),
    ],
  );
  await tester.tap(search);
  await tester.pumpAndSettle();
  expect(focusIn(search), isTrue);
  await tester.tap(find.text('Title two'));
  await tester.pumpAndSettle();
  expect(app.controller.selectedLink!.title, 'Title two');
  return app;
}

void main() {
  final opens = <String, Future<void> Function(WidgetTester)>{
    '"Read"': (tester) => tapKey(tester, 'details-reader'),
    'Return': (tester) => press(tester, LogicalKeyboardKey.enter),
  };
  for (final MapEntry(key: name, value: open) in opens.entries) {
    testWidgets('GH151-AC1 GH151-AC2 the reader that $name opens has the '
        'focus, and Escape returns it to the row', (tester) async {
      final app = await selectAfterSearch(tester);
      await open(tester);
      expect(reader, findsOneWidget);
      expect(focusIn(search), isFalse);
      expect(focusIn(reader), isTrue);

      await press(tester, LogicalKeyboardKey.escape);
      expect(reader, findsNothing);
      expect(app.controller.selectedLink!.title, 'Title two');
      expect(focusedRow(), 'Title two');
    });
  }

  testWidgets('GH151-AC2 the list keys work from the row after Escape', (
    tester,
  ) async {
    final app = await selectAfterSearch(tester);
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.enter);
    expect(app.controller.reader!.link.title, 'Title two');

    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(app.controller.selectedLink!.title, 'Title three');
    expect(focusedRow(), isNull, reason: 'no ring stays on the old row');
    await press(tester, LogicalKeyboardKey.enter);
    expect(app.controller.reader!.link.title, 'Title three');
  });

  testWidgets('GH151-AC2 "Back" returns the focus to the row', (tester) async {
    await selectAfterSearch(tester);
    await press(tester, LogicalKeyboardKey.enter);
    await tapKey(tester, 'reader-back');
    expect(reader, findsNothing);
    expect(focusedRow(), 'Title two');
  });

  /// Shows 60 links and scrolls the list down by 2000 pixels.
  Future<TestApp> scrolled(WidgetTester tester, {int? select}) async {
    final app = await showApp(
      tester,
      links: [for (var i = 0; i < 60; i++) savedLink('$i', minutes: i)],
    );
    if (select != null) {
      await tester.tap(find.byType(LinkTile).at(select));
      await tester.pumpAndSettle();
    }
    await tester.drag(find.byKey(const Key('links')), const Offset(0, -2000));
    await tester.pumpAndSettle();
    return app;
  }

  double place(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('links')),
          matching: find.byType(Scrollable),
        ),
      )
      .position
      .pixels;

  testWidgets('GH151-AC2 a row far down the list gets the focus', (
    tester,
  ) async {
    final app = await scrolled(tester);
    final at = place(tester);
    expect(at, greaterThan(1000));
    await tester.tapAt(tester.getCenter(find.byKey(const Key('links'))));
    await tester.pumpAndSettle();
    final title = app.controller.selectedLink!.title;
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.escape);
    expect(place(tester), at);
    expect(focusedRow(), title);
  });

  testWidgets('GH151-AC2 the last row shows in full after Escape', (
    tester,
  ) async {
    await scrolled(tester);
    await tester.drag(find.byKey(const Key('links')), const Offset(0, -9000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title 0'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.escape);
    expect(focusedRow(), 'Title 0');
    final row = tester.getRect(find.byType(LinkTile).last);
    final list = tester.getRect(find.byKey(const Key('links')));
    expect(row.bottom, moreOrLessEquals(list.bottom));
  });

  testWidgets('GH151-AC2 the list has the focus when the selected row is far '
      'from the screen', (tester) async {
    final app = await scrolled(tester, select: 0);
    final at = place(tester);
    await tapKey(tester, 'details-reader');
    await press(tester, LogicalKeyboardKey.escape);
    expect(place(tester), at);
    expect(focusedRow(), isNull);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(app.controller.selectedLink!.title, 'Title 58');
  });
}
