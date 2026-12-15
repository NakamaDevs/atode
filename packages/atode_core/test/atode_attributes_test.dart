import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 12, 15, 9);
String iso(DateTime time) => time.toUtc().toIso8601String();
DateTime at(int minutes) => t0.add(Duration(minutes: minutes));

Map<String, Object?> live(
  String id,
  int created, {
  String? content,
  String? note,
  int? updated,
}) => {
  'id': id,
  'content': content ?? 'Text $id',
  'note': ?note,
  'createdAt': iso(at(created)),
  if (updated != null) 'updatedAt': iso(at(updated)),
};

Map<String, Object?> tomb(String id, int deleted) => {
  'id': id,
  'deletedAt': iso(at(deleted)),
};

List<Object?> highlightsOf(Map<String, Object?> value) =>
    (value['highlights'] as List?) ?? const [];

void main() {
  group('GH82-AC1: the writes set the times', () {
    test('withNote sets noteChangedAt, and an empty note keeps it', () {
      final noted = withNote(const {}, '  Read.  ', at: at(1));
      expect(noted, {'note': 'Read.', 'noteChangedAt': iso(at(1))});
      final removed = withNote(noted, '   ', at: at(2));
      expect(removed, {'noteChangedAt': iso(at(2))});
      expect(
        () => withNote(const {}, 'n' * (maxNoteLength + 1), at: at(1)),
        throwsA(isA<NoteTooLong>()),
      );
    });

    test('withHighlight adds a trimmed highlight with createdAt', () {
      final value = withHighlight(
        {'note': 'Kept', 'noteChangedAt': iso(at(0))},
        '  A line.  ',
        id: 'h00000000000000ff',
        at: at(3),
      );
      expect(value['note'], 'Kept');
      expect(highlightsOf(value), [
        {
          'id': 'h00000000000000ff',
          'content': 'A line.',
          'createdAt': iso(at(3)),
        },
      ]);
      expect(
        () => withHighlight(const {}, '  ', id: 'h1', at: at(3)),
        throwsA(isA<HighlightNotValid>()),
      );
      expect(
        () => withHighlight(
          const {},
          'x' * (maxHighlightLength + 1),
          id: 'h1',
          at: at(3),
        ),
        throwsA(isA<HighlightNotValid>()),
      );
    });

    test('withHighlightNote sets updatedAt, and an empty note removes it', () {
      final value = {
        'highlights': [live('ha', 1), live('hb', 2, note: 'Old')],
      };
      expect(highlightsOf(withHighlightNote(value, 'ha', ' New ', at: at(5))), [
        {...live('ha', 1), 'note': 'New', 'updatedAt': iso(at(5))},
        live('hb', 2, note: 'Old'),
      ]);
      expect(highlightsOf(withHighlightNote(value, 'hb', ' ', at: at(6))), [
        live('ha', 1),
        {...live('hb', 2), 'updatedAt': iso(at(6))},
      ]);
      expect(
        () => withHighlightNote(value, 'ha', 'n' * 4001, at: at(5)),
        throwsA(isA<NoteTooLong>()),
      );
    });

    test('withoutHighlight leaves a tombstone with the id and deletedAt', () {
      final value = {
        'highlights': [live('ha', 1), live('hb', 2)],
      };
      expect(highlightsOf(withoutHighlight(value, 'ha', at: at(7))), [
        live('hb', 2),
        tomb('ha', 7),
      ]);
    });

    test('a new id is h and 16 hexadecimal digits', () {
      final ids = {for (var i = 0; i < 50; i++) newHighlightId(Random(i))};
      expect(ids, hasLength(50));
      for (final id in ids) {
        expect(id, matches(RegExp(r'^h[0-9a-f]{16}$')));
      }
    });

    test('atodeValueOf leaves out the keys of the server', () {
      final link = Link(
        url: 'https://example.com/a',
        normalizedUrl: 'https://example.com/a',
        title: 'Synthetic',
        savedAt: t0,
        source: LinkSource.manual,
        customAttributes: {
          'atode': {'note': 'A', 'source': 'atode', 'importedAt': iso(t0)},
          'goodlinks': {'source': 'goodlinks'},
        },
      );
      expect(atodeValueOf(link), {'note': 'A'});
      expect(atodeValueOf(link.copyWith(customAttributes: const {})), isEmpty);
    });
  });

  group('GH82-AC2: the note', () {
    void both(
      Map<String, Object?> a,
      Map<String, Object?> b,
      Map<String, Object?> expected,
    ) {
      expect(mergeAtodeAttributes(a, b), expected);
      expect(mergeAtodeAttributes(b, a), expected);
    }

    test('the later noteChangedAt wins', () {
      both(
        {'note': 'Old', 'noteChangedAt': iso(at(1))},
        {'note': 'New', 'noteChangedAt': iso(at(2))},
        {'note': 'New', 'noteChangedAt': iso(at(2))},
      );
    });

    test('a later removal wins over an earlier note', () {
      both(
        {'note': 'Old', 'noteChangedAt': iso(at(1))},
        {'noteChangedAt': iso(at(2))},
        {'noteChangedAt': iso(at(2))},
      );
    });

    test('a note with no time loses to a note with a time', () {
      both(
        {'note': 'From an old client'},
        {'note': 'New', 'noteChangedAt': iso(at(1))},
        {'note': 'New', 'noteChangedAt': iso(at(1))},
      );
    });

    test('on equal times the longer note wins, then the larger', () {
      both(
        {'note': 'Short', 'noteChangedAt': iso(at(1))},
        {'note': 'Longer', 'noteChangedAt': iso(at(1))},
        {'note': 'Longer', 'noteChangedAt': iso(at(1))},
      );
      both(
        {'note': 'Abc', 'noteChangedAt': iso(at(1))},
        {'note': 'Abd', 'noteChangedAt': iso(at(1))},
        {'note': 'Abd', 'noteChangedAt': iso(at(1))},
      );
    });
  });

  group('GH82-AC3: highlights merge by id', () {
    test('the union of both devices, live by createdAt then tombstones', () {
      final a = {
        'highlights': [live('hc', 3), tomb('hz', 4), live('ha', 1)],
      };
      final b = {
        'highlights': [live('hb', 2), live('hd', 3)],
      };
      final merged = mergeAtodeAttributes(a, b);
      expect(merged, mergeAtodeAttributes(b, a));
      expect(highlightsOf(merged), [
        live('ha', 1),
        live('hb', 2),
        live('hc', 3),
        live('hd', 3),
        tomb('hz', 4),
      ]);
    });

    test('for one id the later version wins', () {
      final edited = {...live('ha', 1), 'note': 'B', 'updatedAt': iso(at(5))};
      expect(
        highlightsOf(
          mergeAtodeAttributes(
            {
              'highlights': [live('ha', 1)],
            },
            {
              'highlights': [edited],
            },
          ),
        ),
        [edited],
      );
      // A delete after the edit wins.
      expect(
        highlightsOf(
          mergeAtodeAttributes(
            {
              'highlights': [edited],
            },
            {
              'highlights': [tomb('ha', 6)],
            },
          ),
        ),
        [tomb('ha', 6)],
      );
      // An edit after the delete wins.
      expect(
        highlightsOf(
          mergeAtodeAttributes(
            {
              'highlights': [tomb('ha', 4)],
            },
            {
              'highlights': [edited],
            },
          ),
        ),
        [edited],
      );
    });

    test('on equal times the tombstone wins, then the larger JSON', () {
      final a = {
        'highlights': [live('ha', 1, updated: 5)],
      };
      final b = {
        'highlights': [tomb('ha', 5)],
      };
      expect(highlightsOf(mergeAtodeAttributes(a, b)), [tomb('ha', 5)]);
      expect(highlightsOf(mergeAtodeAttributes(b, a)), [tomb('ha', 5)]);
      final x = {
        'highlights': [live('ha', 1, content: 'X')],
      };
      final y = {
        'highlights': [live('ha', 1, content: 'Y')],
      };
      expect(mergeAtodeAttributes(x, y), mergeAtodeAttributes(y, x));
      expect(highlightsOf(mergeAtodeAttributes(x, y)), [
        live('ha', 1, content: 'Y'),
      ]);
    });

    test('an item with no id or not a map is dropped', () {
      expect(
        highlightsOf(
          mergeAtodeAttributes({
            'highlights': [
              {'content': 'No id'},
              'text',
              live('ha', 1),
            ],
          }, const {}),
        ),
        [live('ha', 1)],
      );
    });

    test('an item of an old client with no time loses to a timed one', () {
      final old = {'id': 'ha', 'content': 'Old client'};
      final timed = live('ha', 1, content: 'New client');
      expect(
        highlightsOf(
          mergeAtodeAttributes(
            {
              'highlights': [old],
            },
            {
              'highlights': [timed],
            },
          ),
        ),
        [timed],
      );
    });
  });

  group('GH82-AC4: the merge is stable', () {
    final values = <Map<String, Object?>>[
      const {},
      {'note': 'A', 'noteChangedAt': iso(at(1)), 'source': 'atode'},
      {
        'noteChangedAt': iso(at(2)),
        'highlights': [live('ha', 1), tomb('hb', 3)],
        'importedAt': iso(at(9)),
      },
      {
        'note': 'B',
        'highlights': [live('hb', 2, note: 'x', updated: 4), live('hc', 2)],
        'future': {'kept': true},
      },
      {
        'highlights': [tomb('ha', 1), live('hd', 0)],
        'future': {'kept': false},
      },
    ];

    Map<String, Object?> plain(Map<String, Object?> value) => {
      for (final e in value.entries)
        if (e.key != 'source' && e.key != 'importedAt') e.key: e.value,
    };

    test('both orders, itself, and a second merge', () {
      for (final a in values) {
        expect(
          mergeAtodeAttributes(a, a),
          mergeAtodeAttributes(plain(a), const {}),
        );
        for (final b in values) {
          final ab = mergeAtodeAttributes(a, b);
          expect(ab, mergeAtodeAttributes(b, a));
          expect(mergeAtodeAttributes(ab, a), ab);
          expect(mergeAtodeAttributes(ab, b), ab);
          expect(ab.containsKey('source'), isFalse);
          expect(ab.containsKey('importedAt'), isFalse);
        }
      }
    });

    test('a key that the app does not know keeps the larger JSON', () {
      expect(mergeAtodeAttributes(values[3], values[4])['future'], {
        'kept': true,
      });
    });
  });

  group('GH82-AC5: old tombstones end', () {
    test('a write drops tombstones over 90 days and keeps 200', () {
      final now = DateTime.utc(2027, 3, 1);
      String daysAgo(int days) => iso(now.subtract(Duration(days: days)));
      final value = {
        'highlights': [
          {'id': 'hold', 'deletedAt': daysAgo(100)},
          {'id': 'hten', 'deletedAt': daysAgo(10)},
          for (var i = 0; i < 250; i++)
            {
              'id': 'h${i.toString().padLeft(3, '0')}',
              'deletedAt': iso(now.subtract(Duration(minutes: i))),
            },
          live('hlive', 0),
        ],
      };
      final written = withNote(value, 'A note', at: now);
      final items = highlightsOf(written).cast<Map<Object?, Object?>>();
      final tombs = items.where((h) => h.containsKey('deletedAt')).toList();
      expect(tombs, hasLength(200));
      final ids = {for (final h in tombs) h['id']};
      expect(ids, isNot(contains('hold')));
      expect(ids, isNot(contains('hten')));
      expect(ids, contains('h000'));
      expect(ids, contains('h199'));
      expect(ids, isNot(contains('h200')));
      expect(items.where((h) => h['id'] == 'hlive'), hasLength(1));
    });
  });
}
