import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

DateTime day(int d, [int hour = 0]) => DateTime.utc(2026, 12, d, hour);

Link link({String title = 'a', int saved = 1}) => Link.capture(
  url: 'https://example.com/a',
  title: title,
  savedAt: day(saved),
  source: LinkSource.chromeExtension,
);

void main() {
  group('LinkState', () {
    test('M11-AC1: a new state has every clock at savedAt', () {
      final state = LinkState.created(link());
      expect(state.readChangedAt, day(1));
      expect(state.archivedChangedAt, day(1));
      expect(state.tagsChangedAt, day(1));
      expect(state.favoriteChangedAt, day(1));
      expect(state.deletedAt, isNull);
      expect(state.isDeleted, isFalse);
    });

    test('M11-AC8: a clock or deletedAt before savedAt is refused', () {
      final base = link(saved: 5);
      expect(
        () => LinkState(
          link: base,
          readChangedAt: day(4),
          archivedChangedAt: day(5),
          tagsChangedAt: day(5),
          favoriteChangedAt: day(5),
        ),
        throwsArgumentError,
      );
      expect(
        () => LinkState.created(base).copyWith(deletedAt: day(4)),
        throwsArgumentError,
      );
    });

    test('M11-AC8: clampTo sets times after the limit to now', () {
      final future = Link.capture(
        url: 'https://example.com/a',
        title: 'a',
        savedAt: day(20),
        source: LinkSource.manual,
      );
      final state = LinkState.created(future).copyWith(deletedAt: day(21));
      final clamped = state.clampTo(day(10), slack: Duration(minutes: 5));
      expect(clamped.link.savedAt, day(10));
      expect(clamped.readChangedAt, day(10));
      expect(clamped.deletedAt, day(10));
      final near = LinkState.created(link(saved: 10));
      expect(near.clampTo(day(10), slack: Duration(minutes: 5)), near);
    });

    test('M11-AC8: clampTo never puts a time before the kept savedAt', () {
      // A clock 4 minutes fast keeps savedAt, but a read 2 minutes later is
      // past the limit.
      final now = day(10);
      final saved = now.add(Duration(minutes: 4));
      final read = now.add(Duration(minutes: 6));
      final base = Link.capture(
        url: 'https://example.com/a',
        title: 'a',
        savedAt: saved,
        source: LinkSource.manual,
      );
      final state = LinkState.created(base)
          .copyWith(link: base.markRead(read), readChangedAt: read);
      final clamped = state.clampTo(now, slack: Duration(minutes: 5));
      expect(clamped.link.savedAt, saved);
      expect(clamped.readChangedAt, saved);
      final gone = LinkState.created(base).copyWith(deletedAt: read);
      expect(gone.clampTo(now, slack: Duration(minutes: 5)).deletedAt, saved);
    });
  });

  group('mergeLinkStates', () {
    final base = LinkState.created(link());

    test('M11-AC1: the later clock wins for each field', () {
      final read = base.copyWith(
        link: base.link.markRead(day(3)),
        readChangedAt: day(3),
      );
      final tagged = base.copyWith(
        link: base.link.copyWith(tags: ['x'], favorite: true),
        tagsChangedAt: day(2),
        favoriteChangedAt: day(2),
      );
      final merged = mergeLinkStates(read, tagged);
      expect(merged.link.readAt, day(3));
      expect(merged.readChangedAt, day(3));
      expect(merged.link.tags, ['x']);
      expect(merged.link.favorite, isTrue);
      expect(merged.tagsChangedAt, day(2));

      final unread = read.copyWith(
        link: read.link.markUnread(),
        readChangedAt: day(4),
      );
      expect(mergeLinkStates(read, unread).link.readAt, isNull);
      expect(mergeLinkStates(unread, read).link.readAt, isNull);
    });

    test(
      'M11-AC1: url, title, savedAt, and source stay from the first save',
      () {
        final later = LinkState.created(link(title: 'later', saved: 2));
        expect(mergeLinkStates(base, later).link.title, 'a');
        expect(mergeLinkStates(later, base).link.title, 'a');
        expect(mergeLinkStates(later, base).link.savedAt, day(1));
      },
    );

    test('M11-AC1: merging a state with itself changes nothing', () {
      final read = base.copyWith(
        link: base.link.markRead(day(3)),
        readChangedAt: day(3),
      );
      expect(mergeLinkStates(read, read), read);
      expect(mergeLinkStates(base, base), base);
    });

    test('M11-AC1: two keys cannot merge', () {
      final other = LinkState.created(
        Link.capture(
          url: 'https://example.com/b',
          title: 'b',
          savedAt: day(1),
          source: LinkSource.manual,
        ),
      );
      expect(() => mergeLinkStates(base, other), throwsArgumentError);
    });

    test('M11-AC2: a delete beats changes to a link saved before it', () {
      final deleted = base.copyWith(deletedAt: day(3));
      final readLater = base.copyWith(
        link: base.link.markRead(day(4)),
        readChangedAt: day(4),
      );
      expect(mergeLinkStates(deleted, readLater).deletedAt, day(3));
      expect(mergeLinkStates(readLater, deleted).deletedAt, day(3));
      expect(mergeLinkStates(readLater, deleted).isDeleted, isTrue);
    });

    test('M11-AC2: a save after the delete brings the link back', () {
      final deleted = base.copyWith(deletedAt: day(3));
      final saved = LinkState.created(link(title: 'again', saved: 4));
      expect(mergeLinkStates(deleted, saved), saved);
      expect(mergeLinkStates(saved, deleted), saved);
      final sameTime = LinkState.created(link(saved: 3));
      expect(mergeLinkStates(deleted, sameTime).isDeleted, isTrue);
    });

    test('M11-AC2: two tombstones keep the later deletedAt', () {
      final first = base.copyWith(deletedAt: day(3));
      final second = base.copyWith(deletedAt: day(5));
      expect(mergeLinkStates(first, second).deletedAt, day(5));
      expect(mergeLinkStates(second, first).deletedAt, day(5));
    });

    test('M11-AC3: every merge order of states of one save agrees', () {
      final states = [
        base.copyWith(link: base.link.markRead(day(2)), readChangedAt: day(2)),
        base.copyWith(link: base.link.markRead(day(3)), readChangedAt: day(2)),
        base.copyWith(
          link: base.link.archive(day(4)),
          archivedChangedAt: day(4),
        ),
        base.copyWith(
          link: base.link.copyWith(tags: ['b']),
          tagsChangedAt: day(3),
        ),
        base.copyWith(
          link: base.link.copyWith(tags: ['a']),
          tagsChangedAt: day(3),
        ),
        base.copyWith(
          link: base.link.copyWith(favorite: true),
          favoriteChangedAt: day(5),
        ),
        base.copyWith(favoriteChangedAt: day(5)),
        base.copyWith(deletedAt: day(6)),
        base.copyWith(deletedAt: day(7)),
      ];
      final random = Random(7);
      LinkState? expected;
      for (var run = 0; run < 2000; run++) {
        final order = List<int>.generate(states.length, (i) => i)
          ..shuffle(random);
        final merged = order
            .map((i) => states[i])
            .reduce((stored, incoming) => mergeLinkStates(stored, incoming));
        expected ??= merged;
        expect(merged, expected, reason: 'order $order');
      }
      expect(expected!.deletedAt, day(7));
      // Also without the deletes.
      final live = states.where((s) => !s.isDeleted).toList();
      LinkState? expectedLive;
      for (final order in _permutations(live.length)) {
        final merged = order
            .map((i) => live[i])
            .reduce((stored, incoming) => mergeLinkStates(stored, incoming));
        expectedLive ??= merged;
        expect(merged, expectedLive, reason: 'order $order');
      }
      expect(expectedLive!.link.readAt, day(3));
      expect(expectedLive.link.tags, ['b']);
      expect(expectedLive.link.favorite, isTrue);
    });
  });

  group('GH-111: a save of a link that exists', () {
    const attributes = {
      'atode': {'note': 'n'},
    };
    final fresh = LinkState.created(link());
    // Saved on day 1, and each field changed on day 2.
    final full = LinkState(
      link: fresh.link
          .copyWith(
            tags: ['dart', 'session:work'],
            favorite: true,
            customAttributes: attributes,
          )
          .markRead(day(2))
          .archive(day(2)),
      readChangedAt: day(2),
      archivedChangedAt: day(2),
      tagsChangedAt: day(2),
      favoriteChangedAt: day(2),
      attributesChangedAt: day(2),
    );
    final again = LinkState.created(link(title: 'again', saved: 5));

    test('GH111-AC1: a later save changes no field, in either order', () {
      expect(mergeLinkStates(full, again), full);
      expect(mergeLinkStates(again, full), full);
    });

    test('GH111-AC1: values that came with the first save stay too', () {
      final imported = LinkState.created(full.link);
      expect(mergeLinkStates(imported, again), imported);
      expect(mergeLinkStates(again, imported), imported);
    });

    test('GH111-AC2: a later change that clears each field wins', () {
      final cleared = LinkState(
        link: fresh.link,
        readChangedAt: day(6),
        archivedChangedAt: day(6),
        tagsChangedAt: day(6),
        favoriteChangedAt: day(6),
        attributesChangedAt: day(6),
      );
      expect(mergeLinkStates(full, cleared), cleared);
      expect(mergeLinkStates(cleared, full), cleared);
      // A new save does not hide that the person cleared the fields.
      expect(mergeLinkStates(cleared, again), cleared);
      expect(mergeLinkStates(again, cleared), cleared);
    });

    test('GH111-AC3: two saves with no change give the earlier one', () {
      expect(mergeLinkStates(fresh, again), fresh);
      expect(mergeLinkStates(again, fresh), fresh);
    });

    test('GH111-AC4: every merge order of different saves agrees', () {
      final states = [
        again,
        LinkState.created(link(title: 'third', saved: 3)),
        full,
        again.copyWith(
          link: again.link.copyWith(tags: ['late']),
          tagsChangedAt: day(6),
        ),
        again.copyWith(favoriteChangedAt: day(7)),
        LinkState.created(
          link(saved: 4).copyWith(tags: ['saved']).markRead(day(4)),
        ),
      ];
      LinkState? expected;
      for (final order in _permutations(states.length)) {
        final merged = order.map((i) => states[i]).reduce(mergeLinkStates);
        expected ??= merged;
        expect(merged, expected, reason: 'order $order');
      }
      expect(expected!.link.savedAt, day(1));
      expect(expected.link.tags, ['late']);
      expect(expected.link.favorite, isFalse);
      expect(expected.link.readAt, day(4));
      expect(expected.link.archivedAt, day(2));
      expect(expected.link.customAttributes, attributes);
    });
  });
}

/// Every order of 0 to n - 1.
Iterable<List<int>> _permutations(int n) sync* {
  final items = List<int>.generate(n, (i) => i);
  Iterable<List<int>> go(List<int> rest, List<int> prefix) sync* {
    if (rest.isEmpty) {
      yield prefix;
      return;
    }
    for (var i = 0; i < rest.length; i++) {
      yield* go(
        [...rest.sublist(0, i), ...rest.sublist(i + 1)],
        [...prefix, rest[i]],
      );
    }
  }

  yield* go(items, []);
}
