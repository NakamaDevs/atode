/// GH-108: the list of the desktop app holds only the links near the
/// screen, and keeps its place.
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/desktop_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Link link(int i) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Title $i',
  savedAt: DateTime.utc(2026).add(Duration(minutes: i)),
  source: LinkSource.manual,
);

void main() {
  late TestApp app;
  DesktopController controller() => app.controller;

  Future<void> start(Iterable<Link> links) async {
    app = TestApp();
    await app.service.store.writeAll(put: links.toList());
    await app.controller.load();
  }

  test('GH108-AC8: the app holds only the pages near the screen', () async {
    await start([for (var i = 0; i < 3000; i++) link(i)]);
    expect(controller().window.length, 3000);
    expect(controller().links.length, lessThanOrEqualTo(200));
    expect(controller().links.first.title, 'Title 2999');
  });

  test('GH108-AC9 and AC10: each tab keeps its place', () async {
    await start([
      for (var i = 0; i < 1000; i++) link(i),
      for (var i = 1000; i < 2000; i++) link(i).markRead(DateTime.utc(2027)),
    ]);
    final window = controller().window;
    window.visible(500, 520, 11);
    await pumpEventQueue();
    expect(window[500]!.title, 'Title 499');
    await controller().keepPlace();

    await controller().setFilter(LinkFilter.read);
    expect(window.move.index, 0);
    expect(window[0]!.title, 'Title 1999');

    await app.service.store.writeAll(
      put: [for (var i = 2000; i < 2050; i++) link(i)],
    );
    await controller().setFilter(LinkFilter.unread);
    expect(window.move.index, 550);
    expect(window.move.pixel, 11);
    expect(window[550]!.title, 'Title 499');

    // A change keeps the place too.
    await controller().setRead(window[540]!, true);
    expect(window[window.move.index]!.title, 'Title 499');
  });

  test(
    'the next link is selected also when its page is not in memory',
    () async {
      await start([for (var i = 0; i < 3000; i++) link(i)]);
      controller().select(controller().window[99]);
      controller()
        ..selectNext()
        ..selectNext();
      expect(controller().selectedLink!.title, 'Title 2898');

      controller().window.visible(2500, 2520, 0);
      await pumpEventQueue();
      for (var first = 1500; first < 2900; first += 100) {
        controller().window.visible(first, first + 20, 0);
        await pumpEventQueue();
      }
      expect(
        controller().window.loadedIndexOf(link(2898).normalizedUrl),
        isNull,
      );
      controller().selectNext();
      await pumpEventQueue();
      expect(controller().selectedLink!.title, 'Title 2897');
      controller().selectPrevious();
      await pumpEventQueue();
      expect(controller().selectedLink!.title, 'Title 2898');
    },
  );

  test(
    '"Select all" checks every archived link, also those not in memory',
    () async {
      await start([
        for (var i = 0; i < 1500; i++) link(i).archive(DateTime.utc(2027)),
      ]);
      await controller().setFilter(LinkFilter.archived);
      expect(controller().window.hasAll, isFalse);
      await controller().checkAll();
      expect(controller().shownChecked, hasLength(1500));
      await controller().deleteArchived(controller().shownChecked);
      expect(controller().window.length, 0);
      expect(controller().checked, isEmpty);
    },
  );

  test('GH94-AC5: a search with no server pages its result', () async {
    await start([for (var i = 0; i < 2000; i++) link(i)]);
    await controller().setQuery('title');
    expect(controller().window.length, 2000);
    expect(controller().window[0]!.title, 'Title 1999');
    expect(controller().links.length, lessThanOrEqualTo(1000));
    await controller().setQuery('title 1234');
    expect(controller().links.single.title, 'Title 1234');
    await controller().setQuery('');
    expect(controller().window.length, 2000);
  });

  test('GH94-AC5: a search with no server hides a checked link from the '
      'delete', () async {
    await start([
      for (var i = 0; i < 5; i++) link(i).archive(DateTime.utc(2027)),
    ]);
    await controller().setFilter(LinkFilter.archived);
    await controller().checkAll();
    await controller().setQuery('title 3');
    expect(controller().shownChecked, [link(3).normalizedUrl]);
    await controller().deleteArchived(controller().shownChecked);
    await controller().setQuery('');
    expect(controller().window.length, 4);
    expect(controller().shownChecked, hasLength(4));
  });

  test('a link that leaves the tab closes its details', () async {
    await start([for (var i = 0; i < 5; i++) link(i)]);
    final first = controller().window[0]!;
    controller().select(first);
    await controller().setRead(first, true);
    expect(controller().selectedLink, isNull);
    await controller().setFilter(LinkFilter.read);
    expect(controller().selectedLink!.isRead, isTrue);
  });
}
