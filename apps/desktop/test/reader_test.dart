import 'dart:math';

import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Link link({Map<String, Object?> attributes = const {}}) => Link(
  url: 'https://example.com/reader',
  normalizedUrl: 'https://example.com/reader',
  title: 'Synthetic reader link',
  savedAt: DateTime.utc(2026, 12, 1, 8),
  source: LinkSource.manual,
  customAttributes: attributes,
);

Map<String, Object?> goodLinks({
  Map<String, Object?> fields = const {},
  List<Object?> highlights = const [],
}) => {
  'goodlinks': {
    'source': 'goodlinks',
    'importedAt': '2026-12-14T00:00:00.000Z',
    'fields': fields,
    'highlights': highlights,
  },
};

void main() {
  group('GH73-AC1: the GoodLinks facts', () {
    test('summary, author, word count, and reading time', () {
      final content = ReaderContent.fromLink(
        link(
          attributes: goodLinks(
            fields: {
              'summary': 'A synthetic summary.',
              'author': 'Synthetic Author',
              'wordCount': 1150,
            },
          ),
        ),
      );
      expect(content.summary, 'A synthetic summary.');
      expect(content.author, 'Synthetic Author');
      expect(content.wordCount, 1150);
      expect(content.readingMinutes, 5);
    });

    test('the reading time is at least 1 minute, rounded up', () {
      expect(readingMinutes(1), 1);
      expect(readingMinutes(230), 1);
      expect(readingMinutes(231), 2);
    });
  });

  group('GH73-AC2: a value of the wrong type is not shown', () {
    test('a number summary and a string word count', () {
      final content = ReaderContent.fromLink(
        link(
          attributes: goodLinks(
            fields: {'summary': 7, 'author': '  ', 'wordCount': '1150'},
          ),
        ),
      );
      expect(content.summary, isNull);
      expect(content.author, isNull);
      expect(content.wordCount, isNull);
      expect(content.readingMinutes, isNull);
    });

    test('a link with no GoodLinks data, or a damaged namespace', () {
      for (final attributes in <Map<String, Object?>>[
        // A Link refuses a namespace that is not an object, so that case
        // cannot reach the reader.
        const {},
        {
          'goodlinks': {'fields': 3, 'highlights': 'x'},
        },
        goodLinks(fields: {'wordCount': -4}),
      ]) {
        final content = ReaderContent.fromLink(link(attributes: attributes));
        expect(content.summary, isNull);
        expect(content.wordCount, isNull);
        expect(content.highlights, isEmpty);
        expect(content.title, 'Synthetic reader link');
      }
    });
  });

  test('GH73-AC3: the highlights come oldest first with their notes', () {
    final content = ReaderContent.fromLink(
      link(
        attributes: goodLinks(
          highlights: [
            {
              'id': 'h2',
              'content': 'Second synthetic highlight',
              'createdAt': 1765000200,
            },
            {'id': 'h0', 'note': 'A note with no content', 'createdAt': 1},
            {
              'id': 'h1',
              'content': 'First synthetic highlight',
              'note': 'A synthetic note',
              'createdAt': 1765000100,
            },
            'not a map',
          ],
        ),
      ),
    );
    expect(
      [for (final h in content.highlights) h.content],
      ['First synthetic highlight', 'Second synthetic highlight'],
    );
    expect(content.highlights.first.note, 'A synthetic note');
    expect(content.highlights.last.note, isNull);
  });

  group('GH73-AC4: the article text as plain blocks', () {
    test('headings, paragraphs, quotes, and list items', () {
      final blocks = articleBlocks('''
# Synthetic title

A first paragraph
on two lines.

## A part

> A synthetic quote.

- one item
* two item
3. three item

### Small
Text right after.
''');
      expect(
        [for (final b in blocks) (b.kind, b.text)],
        [
          (BlockKind.heading1, 'Synthetic title'),
          (BlockKind.paragraph, 'A first paragraph on two lines.'),
          (BlockKind.heading2, 'A part'),
          (BlockKind.quote, 'A synthetic quote.'),
          (BlockKind.listItem, 'one item'),
          (BlockKind.listItem, 'two item'),
          (BlockKind.listItem, 'three item'),
          (BlockKind.heading3, 'Small'),
          (BlockKind.paragraph, 'Text right after.'),
        ],
      );
    });

    test('with no word count field, the words of the article count', () {
      final content = ReaderContent.fromLink(
        link(),
        article: List.filled(460, 'word').join(' '),
      );
      expect(content.wordCount, 460);
      expect(content.readingMinutes, 2);
      expect(content.blocks, hasLength(1));
    });

    test('the word count field wins over the article', () {
      final content = ReaderContent.fromLink(
        link(attributes: goodLinks(fields: {'wordCount': 1000})),
        article: 'three short words',
      );
      expect(content.wordCount, 1000);
    });
  });

  group('GH73-AC7 GH73-AC8: the reading settings', () {
    test('the defaults', () {
      final settings = ReaderSettings.fromJson(null);
      expect(settings.font, ReaderFont.serif);
      expect(settings.size, 18);
      expect(settings.width, ReaderWidth.medium);
      expect(settings.theme, ReaderTheme.app);
    });

    test('a value that is not valid gives its default', () {
      final settings = ReaderSettings.fromJson({
        'font': 'comic',
        'size': 99,
        'width': 'wide',
        'theme': 7,
      });
      expect(settings.font, ReaderFont.serif);
      expect(settings.size, 18);
      expect(settings.width, ReaderWidth.wide);
      expect(settings.theme, ReaderTheme.app);
      expect(ReaderSettings.fromJson({'size': 15}).size, 18);
      expect(ReaderSettings.fromJson('x').size, 18);
    });

    test('the store keeps the settings in the profile', () async {
      final area = MemoryArea();
      final store = ReaderSettingsStore(area);
      await store.write(
        const ReaderSettings(
          font: ReaderFont.sans,
          size: 22,
          width: ReaderWidth.wide,
          theme: ReaderTheme.dark,
        ),
      );
      final read = await ReaderSettingsStore(area).read();
      expect(read.font, ReaderFont.sans);
      expect(read.size, 22);
      expect(read.width, ReaderWidth.wide);
      expect(read.theme, ReaderTheme.dark);
      expect(area.values.keys, contains(ReaderSettingsStore.storageKey));
    });

    test('the size steps stay from 14 to 26', () {
      const settings = ReaderSettings();
      expect(settings.larger().size, 20);
      expect(settings.smaller().size, 16);
      expect(settings.copyWith(size: 26).larger().size, 26);
      expect(settings.copyWith(size: 14).smaller().size, 14);
    });
  });

  group('GH73-AC13 GH73-AC14: matches in the text', () {
    test('each match, with any case, in the order of the text', () {
      final matches = findMatches([
        'A long read',
        'Synthetic summary, synthetic again',
        'no hit',
        'SYNTHETIC',
      ], 'synthetic');
      expect(
        [for (final m in matches) (m.segment, m.start, m.end)],
        [(1, 0, 9), (1, 19, 28), (3, 0, 9)],
      );
    });

    test('an empty query, or a query with no hit, finds nothing', () {
      expect(findMatches(['text'], ''), isEmpty);
      expect(findMatches(['text'], '   '), isEmpty);
      expect(findMatches(['text'], 'none'), isEmpty);
      expect(findMatches(['a.b'], '.'), hasLength(1));
    });

    test('the segments come in the order of the reader', () {
      final content = ReaderContent.fromLink(
        link(
          attributes: goodLinks(
            fields: {'summary': 'S'},
            highlights: [
              {'content': 'H', 'note': 'N', 'createdAt': 1},
            ],
          ),
        ),
        article: '# T\n\nP',
      );
      expect(content.segments, [
        'Synthetic reader link',
        'S',
        'H',
        'N',
        'T',
        'P',
      ]);
    });
  });

  group('GH-73 step 4a: the note', () {
    test('GH73-AC15 withNote trims, and an empty note removes the key', () {
      const value = {
        'highlights': ['kept'],
      };
      expect(withNote(value, '  A note.  '), {
        'highlights': ['kept'],
        'note': 'A note.',
      });
      expect(withNote({'note': 'Old', 'x': 1}, '   '), {'x': 1});
      expect(withNote(const {}, 'n' * maxNoteLength), {
        'note': 'n' * maxNoteLength,
      });
    });

    test('GH73-AC16 withNote refuses more than 4,000 characters', () {
      expect(
        () => withNote(const {}, 'n' * (maxNoteLength + 1)),
        throwsA(isA<NoteTooLong>()),
      );
    });

    test('GH73-AC15 the atode value leaves out the keys of the server, and '
        'the note is searched after the summary', () {
      final noted = link(
        attributes: {
          'goodlinks': {
            'fields': {'summary': 'A summary.'},
          },
          'atode': {
            'note': ' A note. ',
            'source': 'atode',
            'importedAt': '2026-12-15T00:00:00.000Z',
          },
        },
      );
      expect(atodeValueOf(noted), {'note': ' A note. '});
      final content = ReaderContent.fromLink(noted);
      expect(content.note, 'A note.');
      expect(content.segments.take(3), [
        content.title,
        'A summary.',
        'A note.',
      ]);
      expect(atodeValueOf(link()), isEmpty);
      expect(
        atodeValueOf(link(attributes: {'atode': <String, Object?>{}})),
        isEmpty,
      );
    });
  });

  group('GH-73 step 4b: highlights', () {
    final at = DateTime.utc(2026, 12, 15, 9, 30);

    test('GH73-AC22 withHighlight adds a trimmed highlight at the end', () {
      final value = withHighlight(
        {
          'note': 'Kept',
          'highlights': [
            {'id': 'h0000000000000001', 'content': 'First'},
          ],
        },
        '  A selected line.  ',
        id: 'h00000000000000ff',
        at: at,
      );
      expect(value['note'], 'Kept');
      expect(value['highlights'], [
        {'id': 'h0000000000000001', 'content': 'First'},
        {
          'id': 'h00000000000000ff',
          'content': 'A selected line.',
          'createdAt': '2026-12-15T09:30:00.000Z',
        },
      ]);
    });

    test('GH73-AC22 withHighlight refuses an empty or a long text', () {
      expect(
        () => withHighlight(const {}, '   ', id: 'h1', at: at),
        throwsA(isA<HighlightNotValid>()),
      );
      expect(
        () => withHighlight(
          const {},
          'x' * (maxHighlightLength + 1),
          id: 'h1',
          at: at,
        ),
        throwsA(isA<HighlightNotValid>()),
      );
      expect(
        withHighlight(const {}, 'x' * maxHighlightLength, id: 'h1', at: at),
        contains('highlights'),
      );
    });

    test('GH73-AC22 a new id is h and 16 hexadecimal digits', () {
      final ids = {for (var i = 0; i < 50; i++) newHighlightId(Random(i))};
      expect(ids, hasLength(50));
      for (final id in ids) {
        expect(id, matches(RegExp(r'^h[0-9a-f]{16}$')));
      }
    });

    test('GH73-AC23 a note on a highlight, and a delete', () {
      const value = {
        'highlights': [
          {'id': 'ha', 'content': 'A'},
          {'id': 'hb', 'content': 'B', 'note': 'Old'},
        ],
      };
      expect(withHighlightNote(value, 'ha', ' New ')['highlights'], [
        {'id': 'ha', 'content': 'A', 'note': 'New'},
        {'id': 'hb', 'content': 'B', 'note': 'Old'},
      ]);
      expect(withHighlightNote(value, 'hb', '  ')['highlights'], [
        {'id': 'ha', 'content': 'A'},
        {'id': 'hb', 'content': 'B'},
      ]);
      expect(withoutHighlight(value, 'ha')['highlights'], [
        {'id': 'hb', 'content': 'B', 'note': 'Old'},
      ]);
      expect(
        () => withHighlightNote(value, 'ha', 'n' * (maxNoteLength + 1)),
        throwsA(isA<NoteTooLong>()),
      );
    });

    test('GH73-AC22 the reader merges both kinds of highlights by time, and '
        'marks the GoodLinks ones', () {
      final both = link(
        attributes: {
          'goodlinks': {
            'highlights': [
              // 2025-12-06T05:48:20Z in seconds.
              {'id': 'g1', 'content': 'GoodLinks', 'createdAt': 1765000100},
            ],
          },
          'atode': {
            'highlights': [
              {
                'id': 'h0000000000000002',
                'content': 'Later',
                'createdAt': '2026-12-15T09:30:00.000Z',
              },
              {
                'id': 'h0000000000000001',
                'content': 'Earlier',
                'note': 'Mine',
                'createdAt': '2025-01-01T00:00:00.000Z',
              },
              {'id': 'bad', 'content': ''},
              {'content': 'No id'},
            ],
          },
        },
      );
      final highlights = ReaderContent.fromLink(both).highlights;
      expect(
        [for (final h in highlights) h.content],
        ['Earlier', 'GoodLinks', 'Later'],
      );
      expect(
        [for (final h in highlights) h.fromGoodLinks],
        [false, true, false],
      );
      expect(highlights.first.id, 'h0000000000000001');
      expect(highlights.first.note, 'Mine');
      expect(highlights[1].id, isNull);
    });
  });
}
