@TestOn('vm')
library;

import 'package:atode_web/src/search.dart';
import 'package:test/test.dart';

void main() {
  group('GH99-AC6: each filter goes into the query', () {
    test('the tags, flags, source, days, and attribute', () {
      final query = WebSearch(
        tags: const ['travel', 'food'],
        hasHighlights: true,
        hasArticle: false,
        source: 'goodLinks',
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 3),
        attributePath: 'goodlinks.fields.wordCount',
        attributeValue: '1200',
      ).toLinkQuery();
      expect(query.tags, ['travel', 'food']);
      expect(query.hasHighlights, isTrue);
      expect(query.hasArticle, isFalse);
      expect(query.source, 'goodLinks');
      expect(query.savedFrom, DateTime.utc(2026, 12, 1));
      expect(query.savedBefore, DateTime.utc(2026, 12, 4));
      expect(query.attributes, '{"goodlinks":{"fields":{"wordCount":1200}}}');
      expect(query.text, isNull);
    });

    test('the state choice maps to archived and read', () {
      (bool?, bool?) of(SearchState state) {
        final q = WebSearch(state: state).toLinkQuery();
        return (q.archived, q.read);
      }

      expect(of(SearchState.all), (null, null));
      expect(of(SearchState.unread), (false, false));
      expect(of(SearchState.read), (false, true));
      expect(of(SearchState.archived), (true, null));
    });

    test('the text is trimmed, and an empty text is no text', () {
      expect(const WebSearch(text: '  zephyr ').toLinkQuery().text, 'zephyr');
      expect(const WebSearch(text: '   ').toLinkQuery().text, isNull);
    });

    test('an empty search has no search and no filter', () {
      expect(const WebSearch().isEmpty, isTrue);
      expect(const WebSearch(text: ' ').isEmpty, isTrue);
      expect(const WebSearch(text: 'a').isEmpty, isFalse);
      expect(const WebSearch(state: SearchState.read).isEmpty, isFalse);
      expect(const WebSearch(tags: ['a']).isEmpty, isFalse);
      expect(const WebSearch(attributePath: 'a.b').isEmpty, isFalse);
    });

    test('an attribute path with an empty key is refused', () {
      expect(
        () => const WebSearch(attributePath: 'goodlinks..author').toLinkQuery(),
        throwsFormatException,
      );
    });
  });

  group('GH99-AC9: the address holds the search', () {
    test('the parameters in the order of the spec', () {
      final search = WebSearch(
        text: 'night trains',
        state: SearchState.read,
        tags: const ['travel', 'rail'],
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 3),
      );
      expect(
        search.address('/'),
        '/?q=night+trains&state=read&tag=travel&tag=rail'
        '&from=2026-12-01&to=2026-12-03',
      );
    });

    test('each other parameter, encoded', () {
      const search = WebSearch(
        text: 'a&b=c',
        state: SearchState.archived,
        hasHighlights: true,
        hasArticle: false,
        source: 'goodLinks',
        attributePath: 'goodlinks.fields.author',
        attributeValue: 'Ada Lovelace',
      );
      expect(
        search.address('/'),
        '/?q=a%26b%3Dc&state=archived&highlights=yes&article=no'
        '&source=goodLinks&attr=goodlinks.fields.author&value=Ada+Lovelace',
      );
    });

    test('an empty search is the bare path', () {
      expect(const WebSearch().address('/'), '/');
    });

    test('an address gives back its search', () {
      final search = WebSearch(
        text: 'a&b=c night',
        state: SearchState.unread,
        tags: const ['travel', 'rail'],
        hasHighlights: false,
        hasArticle: true,
        source: 'goodLinks',
        from: DateTime.utc(2026, 1, 9),
        to: DateTime.utc(2026, 12, 31),
        attributePath: 'goodlinks.fields.wordCount',
        attributeValue: '1200',
      );
      final address = search.address('/');
      final parsed = WebSearch.parse(address.substring(1));
      expect(parsed.ignored, isEmpty);
      expect(parsed.search.address('/'), address);
    });
  });

  group('GH99-AC10: a shared address runs its search', () {
    test('the parameters of the issue example', () {
      final parsed = WebSearch.parse(
        '?q=zephyr&state=archived&attr=goodlinks.fields.author&value=Ada',
      );
      expect(parsed.ignored, isEmpty);
      final search = parsed.search;
      expect(search.text, 'zephyr');
      expect(search.state, SearchState.archived);
      expect(search.attributePath, 'goodlinks.fields.author');
      expect(search.attributeValue, 'Ada');
    });

    test('the sign-in parameters are not part of the search', () {
      final parsed = WebSearch.parse('signin=failed&github=added');
      expect(parsed.search.isEmpty, isTrue);
      expect(parsed.ignored, isEmpty);
    });
  });

  group('GH99-AC11: a parameter that is not valid is ignored', () {
    test('a bad state, flag, day, or source', () {
      final parsed = WebSearch.parse(
        'q=x&state=old&highlights=maybe&from=2026-13-40&to=2026-2-1'
        '&article=yes&source=fax',
      );
      expect(parsed.ignored, ['state', 'highlights', 'source', 'from', 'to']);
      expect(parsed.search.text, 'x');
      expect(parsed.search.state, SearchState.all);
      expect(parsed.search.hasHighlights, isNull);
      expect(parsed.search.hasArticle, isTrue);
      expect(parsed.search.from, isNull);
      expect(parsed.search.to, isNull);
      expect(parsed.search.source, isNull);
    });

    test('a range whose last day is before its first day', () {
      final parsed = WebSearch.parse('from=2026-12-03&to=2026-12-01');
      expect(parsed.ignored, ['to']);
      expect(parsed.search.from, DateTime.utc(2026, 12, 3));
      expect(parsed.search.to, isNull);
    });
  });
}
