// The window of links near the screen, and its anchor (GH-108).
import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:test/test.dart';

Link link(int i) => Link(
  url: 'https://a.example/$i',
  normalizedUrl: 'https://a.example/$i',
  title: 'Title $i',
  savedAt: DateTime.utc(2026).add(Duration(minutes: i)),
  source: LinkSource.manual,
);

/// Links [from] to [to], the newest first.
MemoryLinkSnapshot links(int from, int to, {Set<int> without = const {}}) =>
    MemoryLinkSnapshot([
      for (var i = to; i >= from; i--)
        if (!without.contains(i)) link(i),
    ]);

void main() {
  late LinkWindow window;
  var changes = 0;
  setUp(() {
    changes = 0;
    window = LinkWindow(onChange: () => changes++);
  });

  test('GH108-AC8: it never holds more than 1,000 links', () async {
    await window.show(links(0, 149999));
    var most = 0;
    for (var first = 0; first < 5000; first += 7) {
      window.visible(first, first + 20, 3);
      await pumpEventQueue(times: 3);
      expect(window[first]?.title, 'Title ${149999 - first}');
      expect(window[first + 20]?.title, 'Title ${149999 - first - 20}');
      if (window.loaded.length > most) most = window.loaded.length;
    }
    expect(most, 1000);
    // A far jump.
    expect(window[140000], isNull);
    window.visible(140000, 140020, 0);
    await pumpEventQueue();
    expect(window[140000]?.title, 'Title 9999');
    expect(window.loaded.length, lessThanOrEqualTo(1000));
  });

  test('GH108-AC9: new links do not move the first visible link', () async {
    await window.show(links(0, 999));
    window.visible(300, 320, 12);
    await pumpEventQueue();
    expect(window[300]!.title, 'Title 699');
    await window.show(links(0, 1049));
    expect(window.move.index, 350);
    expect(window.move.pixel, 12);
    expect(window[350]!.title, 'Title 699');
  });

  test('at the top, the list stays at the top and shows new links', () async {
    await window.show(links(0, 999));
    window.visible(0, 20, 0);
    await window.show(links(0, 1049));
    expect(window.move.index, 0);
    expect(window[0]!.title, 'Title 1049');
  });

  test(
    'GH108-AC10 and AC11: a list opens at its anchor, or at the next link',
    () async {
      await window.show(links(0, 999));
      window.visible(500, 520, 7.5);
      final stored = ListAnchor.fromJson((await window.anchor())!.toJson());

      final again = LinkWindow(onChange: () {});
      await again.show(links(0, 1009), another: true, at: stored);
      expect(again[again.move.index]!.title, 'Title 499');
      expect(again.move.pixel, 7.5);

      await again.show(
        links(0, 1009, without: {499}),
        another: true,
        at: stored,
      );
      expect(again[again.move.index]!.title, 'Title 498');
    },
  );

  test('an anchor after the last link shows the last link', () async {
    await window.show(
      links(500, 600),
      another: true,
      at: ListAnchor((savedAt: DateTime.utc(2000), normalizedUrl: 'x'), 0),
    );
    expect(window.move.index, 100);
    await window.show(links(0, -1), another: true);
    expect(window.length, 0);
    expect(await window.anchor(), isNull);
  });

  test('it waits for the end of a scroll', () async {
    await window.show(links(0, 999));
    window.scrolling = true;
    window.visible(100, 120, 0);
    var shown = false;
    final done = window.show(links(0, 1049)).then((_) => shown = true);
    await pumpEventQueue();
    expect(shown, isFalse);
    window.visible(200, 220, 5);
    window.scrolling = false;
    await done;
    expect(window.move.index, 250);
    expect(window.move.pixel, 5);
  });

  test('a later show replaces an earlier one', () async {
    final slow = _SlowSnapshot(links(0, 10));
    final first = window.show(slow);
    final second = window.show(links(0, 20));
    expect(await second, isTrue);
    slow.gate.complete();
    expect(await first, isFalse);
    expect(window.length, 21);
  });

  test(
    'a failed read leaves the row empty, and the next build tries again',
    () async {
      final failing = _FailingSnapshot(links(0, 999));
      await window.show(failing);
      failing.fails = true;
      expect(window[900], isNull);
      await pumpEventQueue();
      failing.fails = false;
      expect(window[900], isNull);
      await pumpEventQueue();
      expect(window[900]!.title, 'Title 99');
    },
  );

  test('the anchors are stored for each list', () async {
    final store = ListAnchorStore(FakeStorageArea());
    final anchor = ListAnchor((
      savedAt: DateTime.utc(2026, 12, 1, 2, 3, 4, 5, 6),
      normalizedUrl: 'https://a.example/1',
    ), 4.25);
    await store.write('live', anchor);
    await store.write('archived', anchor);
    expect((await store.read('live'))!.toJson(), anchor.toJson());
    expect((await store.read('live'))!.place, anchor.place);
    await store.write('live', null);
    expect(await store.read('live'), isNull);
    expect(await store.read('archived'), isNotNull);
    for (final bad in [
      1,
      'x',
      null,
      <String, Object?>{'savedAt': 'x'},
    ]) {
      expect(ListAnchor.fromJson(bad), isNull);
    }
  });
}

final class _SlowSnapshot implements LinkSnapshot {
  _SlowSnapshot(this.inner);

  final LinkSnapshot inner;
  final gate = Completer<void>();

  @override
  int get length => inner.length;

  @override
  Future<int> indexOf(LinkPlace place) => inner.indexOf(place);

  @override
  Future<LinkSnapshot> matching(LinkMatch match) => inner.matching(match);

  @override
  Future<List<Link?>> read(int start, int count) async {
    await gate.future;
    return inner.read(start, count);
  }
}

final class _FailingSnapshot implements LinkSnapshot {
  _FailingSnapshot(this.inner);

  final LinkSnapshot inner;
  var fails = false;

  @override
  int get length => inner.length;

  @override
  Future<int> indexOf(LinkPlace place) => inner.indexOf(place);

  @override
  Future<LinkSnapshot> matching(LinkMatch match) => inner.matching(match);

  @override
  Future<List<Link?>> read(int start, int count) async {
    if (fails) throw StateError('read');
    return inner.read(start, count);
  }
}
