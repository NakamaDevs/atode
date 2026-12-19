// The list that keeps its place (GH-108).
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rows of 50 pixels with the numbers of [rows].
class _Rows extends ChangeNotifier {
  _Rows(this.rows, {int index = 0, double pixel = 0})
    : move = (number: 1, index: index, pixel: pixel);

  List<int> rows;
  ({int number, int index, double pixel}) move;
  var first = 0;
  var pixel = 0.0;
  var scrolling = false;
  var settled = 0;

  void show(List<int> next, {required int index, required double pixel}) {
    rows = next;
    move = (number: move.number + 1, index: index, pixel: pixel);
    notifyListeners();
  }

  Widget list({double height = 50}) => Directionality(
    textDirection: TextDirection.ltr,
    child: ListenableBuilder(
      listenable: this,
      builder: (context, _) => AnchoredList(
        changes: this,
        move: () => move,
        length: () => rows.length,
        prototype: SizedBox(height: height),
        itemBuilder: (context, i) => Text('row ${rows[i]}'),
        onVisible: (first, last, pixel) {
          this.first = first;
          this.pixel = pixel;
        },
        onScrolling: (value) => scrolling = value,
        onSettled: () => settled++,
      ),
    ),
  );
}

List<int> count(int from, int to) => [for (var i = from; i < to; i++) i];

void main() {
  double top(WidgetTester tester, int row) =>
      tester.getTopLeft(find.text('row $row')).dy;

  testWidgets('GH108-AC10 it opens at its place', (tester) async {
    final rows = _Rows(count(0, 100000), index: 70000, pixel: 13);
    await tester.pumpWidget(rows.list());
    await tester.pump();
    expect(top(tester, 70000), -13);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
    expect((rows.first, rows.pixel), (70000, 13));
  });

  testWidgets('GH108-AC9 new rows above do not move the visible rows', (
    tester,
  ) async {
    final rows = _Rows(count(0, 1000), index: 300, pixel: 20);
    await tester.pumpWidget(rows.list());
    await tester.pump();
    rows.show(count(-50, 1000), index: 350, pixel: 20);
    await tester.pump();
    expect(top(tester, 300), -20);

    // Past the old end, and back into a shorter list.
    rows.show(count(-5000, 1000), index: 5300, pixel: 20);
    await tester.pump();
    expect(top(tester, 300), -20);
    await tester.pumpAndSettle();
    expect(top(tester, 300), -20);
    rows.show(count(295, 1000), index: 5, pixel: 20);
    await tester.pump();
    expect(top(tester, 300), -20);
  });

  testWidgets('the same number of rows with other rows keeps the place', (
    tester,
  ) async {
    final rows = _Rows(count(0, 1000), index: 300, pixel: 20);
    await tester.pumpWidget(rows.list());
    await tester.pump();
    rows.show([-1, ...count(0, 999)], index: 301, pixel: 20);
    await tester.pump();
    expect(top(tester, 300), -20);
  });

  testWidgets('a place after the end shows the last rows', (tester) async {
    final rows = _Rows(count(0, 1000), index: 999, pixel: 30);
    await tester.pumpWidget(rows.list());
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('row 999')).dy, 600);
  });

  testWidgets('it tells the place, the scroll, and its end', (tester) async {
    final rows = _Rows(count(0, 1000));
    await tester.pumpWidget(rows.list());
    await tester.pump();
    final finger = await tester.startGesture(const Offset(100, 500));
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -215));
    await tester.pump();
    expect(rows.scrolling, isTrue);
    await finger.up();
    await tester.pumpAndSettle();
    expect(rows.scrolling, isFalse);
    expect(top(tester, rows.first), -rows.pixel);
    expect(rows.first, greaterThan(3));
    expect(rows.settled, 0);
    await tester.pump(AnchoredList.settleTime);
    expect(rows.settled, 1);
  });

  testWidgets('a pull at the top that comes back stores nothing', (
    tester,
  ) async {
    final rows = _Rows(count(0, 1000));
    await tester.pumpWidget(rows.list());
    await tester.pump();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    position
      ..jumpTo(30)
      ..jumpTo(0);
    await tester.pump(AnchoredList.settleTime);
    expect(rows.settled, 0);
  });

  testWidgets('a list that goes away after a scroll tells it', (tester) async {
    final rows = _Rows(count(0, 1000));
    await tester.pumpWidget(rows.list());
    await tester.pump();
    tester.state<ScrollableState>(find.byType(Scrollable)).position.jumpTo(90);
    await tester.pumpWidget(const SizedBox());
    expect(rows.settled, 1);
  });

  testWidgets('another row height keeps the row at the top', (tester) async {
    final rows = _Rows(count(0, 1000), index: 300);
    await tester.pumpWidget(rows.list());
    await tester.pump();
    await tester.pumpWidget(rows.list(height: 80));
    await tester.pump();
    expect(top(tester, 300), 0);
  });
}
