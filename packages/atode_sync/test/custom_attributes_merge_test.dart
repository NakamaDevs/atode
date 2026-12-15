import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

DateTime day(int d) => DateTime.utc(2026, 12, d);

Link link(Map<String, Object?> attributes, {int saved = 1}) => Link.capture(
  url: 'https://example.com/a',
  title: 'Synthetic link 000001',
  savedAt: day(saved),
  source: LinkSource.goodLinks,
).copyWith(customAttributes: attributes);

LinkState state(Map<String, Object?> attributes, {DateTime? clock}) =>
    LinkState(
      link: link(attributes),
      readChangedAt: day(1),
      archivedChangedAt: day(1),
      tagsChangedAt: day(1),
      favoriteChangedAt: day(1),
      attributesChangedAt: clock,
    );

const full = {
  'goodlinks': {
    'fields': {'id': 'g1'},
  },
};

void main() {
  test('GH41-AC5: the attributes clock defaults to savedAt', () {
    expect(LinkState.created(link(full)).attributesChangedAt, day(1));
    expect(state(full).attributesChangedAt, day(1));
    expect(
      () => state(full, clock: DateTime.utc(2026, 11, 30)),
      throwsArgumentError,
    );
  });

  test('GH41-AC5: copyWith and equality include the clock', () {
    final a = state(full);
    final b = a.copyWith(attributesChangedAt: day(2));
    expect(b.attributesChangedAt, day(2));
    expect(a == b, isFalse);
    expect(b.copyWith(), b);
  });

  group('mergeLinkStates', () {
    test('GH41-AC6: the later attributes clock wins the whole object', () {
      final older = state(full, clock: day(2));
      final newer = state(const {
        'other': {'x': 1},
      }, clock: day(3));
      for (final merged in [
        mergeLinkStates(older, newer),
        mergeLinkStates(newer, older),
      ]) {
        expect(merged.link.customAttributes, newer.link.customAttributes);
        expect(merged.attributesChangedAt, day(3));
      }
    });

    test('GH41-AC6: on equal clocks the longer text wins, in both orders', () {
      final empty = state(const {});
      final filled = state(full);
      expect(mergeLinkStates(empty, filled).link.customAttributes, full);
      expect(mergeLinkStates(filled, empty).link.customAttributes, full);

      final b = state(const {'b': {}});
      final a = state(const {'a': {}});
      expect(
        mergeLinkStates(a, b).link.customAttributes,
        mergeLinkStates(b, a).link.customAttributes,
      );
    });

    test('GH41-AC6: an old client with no attributes never removes them', () {
      final server = state(full, clock: day(4));
      final oldClient = state(const {}).copyWith(readChangedAt: day(5));
      final merged = mergeLinkStates(server, oldClient);
      expect(merged.link.customAttributes, full);
      expect(merged.attributesChangedAt, day(4));
      expect(merged.readChangedAt, day(5));
    });

    test('GH41-AC6: other fields merge as before', () {
      final a = state(full, clock: day(2)).copyWith(
        link: link(full).copyWith(tags: ['x']),
        tagsChangedAt: day(6),
      );
      final b = state(const {}, clock: day(3));
      final merged = mergeLinkStates(a, b);
      expect(merged.link.tags, ['x']);
      expect(merged.link.customAttributes, isEmpty);
    });
  });

  test('GH41-AC7: clampTo clamps the attributes clock', () {
    final now = day(10);
    final clamped = state(
      full,
      clock: DateTime.utc(2027),
    ).clampTo(now, slack: const Duration(minutes: 5));
    expect(clamped.attributesChangedAt, now);
    expect(clamped.link.customAttributes, full);
  });

  test('GH77-AC63: a state with a namespace left out removes nothing', () {
    const atode = {
      'atode': {'note': 'n'},
    };
    final stored = state({...full, ...atode}, clock: day(3));
    // The phone has the link with no goodlinks namespace, and marks it read.
    final phone = state(atode, clock: day(3));
    final incoming = phone.copyWith(
      link: phone.link.markRead(day(5)),
      readChangedAt: day(5),
    );
    for (final merged in [
      mergeLinkStates(stored, incoming),
      mergeLinkStates(incoming, stored),
    ]) {
      expect(merged.link.customAttributes, {...full, ...atode});
      expect(merged.attributesChangedAt, day(3));
      expect(merged.link.readAt, day(5));
    }
  });
}
