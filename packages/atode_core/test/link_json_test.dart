import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

void main() {
  final minimal = Link(
    url: 'https://example.com/a',
    normalizedUrl: 'https://example.com/a',
    title: '',
    savedAt: DateTime.utc(2026, 12, 7, 9, 30, 15, 123),
    source: LinkSource.chromeExtension,
  );
  final full = Link(
    url: 'https://Example.com/b?utm_source=x#top',
    normalizedUrl: 'https://example.com/b',
    title: 'Ünïcode "quotes" & more',
    savedAt: DateTime.utc(2026, 12, 7, 9, 30),
    tags: const ['dart', 'read later'],
    favorite: true,
    readAt: DateTime.utc(2026, 12, 8, 10),
    archivedAt: DateTime.utc(2026, 12, 9, 11),
    source: LinkSource.goodLinks,
  );

  Map<String, Object?> validJson() => minimal.toJson();

  group('Link JSON', () {
    test('M1-AC20: round-trips through toJson and fromJson', () {
      for (final link in [minimal, full]) {
        expect(Link.fromJson(link.toJson()), link);
        final decoded = jsonDecode(jsonEncode(link.toJson()));
        expect(Link.fromJson(decoded as Map<String, Object?>), link);
      }
    });

    test('M1-AC20: round-trips every source', () {
      for (final source in LinkSource.values) {
        final link = minimal.copyWith(source: source);
        expect(Link.fromJson(link.toJson()), link);
      }
    });

    test('M1-AC20: round-trips years outside 0000 to 9999', () {
      for (final year in [10000, 275759, -1, -271820]) {
        final link = full.copyWith(savedAt: DateTime.utc(year, 6, 15, 12));
        final json = link.toJson();
        expect(
          Link.fromJson(json),
          link,
          reason: 'year $year as ${json['savedAt']}',
        );
      }
    });

    test('M1-AC21: encodes UTC ISO 8601 times, the source name, and nulls', () {
      final json = full.toJson();
      expect(json['url'], 'https://Example.com/b?utm_source=x#top');
      expect(json['normalizedUrl'], 'https://example.com/b');
      expect(json['title'], 'Ünïcode "quotes" & more');
      expect(json['savedAt'], '2026-12-07T09:30:00.000Z');
      expect(json['readAt'], '2026-12-08T10:00:00.000Z');
      expect(json['archivedAt'], '2026-12-09T11:00:00.000Z');
      expect(json['tags'], ['dart', 'read later']);
      expect(json['favorite'], true);
      expect(json['source'], 'goodLinks');

      final bare = minimal.toJson();
      expect(bare['source'], 'chromeExtension');
      expect(bare.containsKey('readAt'), isTrue);
      expect(bare['readAt'], isNull);
      expect(bare.containsKey('archivedAt'), isTrue);
      expect(bare['archivedAt'], isNull);
    });

    test('M1-AC22: rejects a missing required field', () {
      for (final key in [
        'url',
        'normalizedUrl',
        'title',
        'savedAt',
        'tags',
        'favorite',
        'readAt',
        'archivedAt',
        'source',
      ]) {
        final json = validJson()..remove(key);
        expect(
          () => Link.fromJson(json),
          throwsFormatException,
          reason: 'missing $key',
        );
      }
    });

    test('M1-AC22: rejects a field with the wrong type', () {
      final cases = <String, Object?>{
        'url': 42,
        'normalizedUrl': null,
        'title': false,
        'savedAt': 1765099815,
        'tags': 'dart',
        'favorite': 'yes',
        'readAt': 7,
        'archivedAt': true,
        'source': 1,
      };
      cases.forEach((key, value) {
        final json = validJson()..[key] = value;
        expect(
          () => Link.fromJson(json),
          throwsFormatException,
          reason: '$key = $value',
        );
      });
      final badTag = validJson()..['tags'] = ['ok', 3];
      expect(() => Link.fromJson(badTag), throwsFormatException);
    });

    test('M1-AC22: rejects an unknown source', () {
      final json = validJson()..['source'] = 'pocket';
      expect(() => Link.fromJson(json), throwsFormatException);
    });

    test('M1-AC22: rejects a bad time', () {
      for (final bad in ['yesterday', '', '2026-13-45T00:00:00Z']) {
        final json = validJson()..['savedAt'] = bad;
        expect(
          () => Link.fromJson(json),
          throwsFormatException,
          reason: 'savedAt = "$bad"',
        );
      }
      final badRead = validJson()..['readAt'] = 'soon';
      expect(() => Link.fromJson(badRead), throwsFormatException);
    });

    test('M1-AC24: rejects a url that is not http or https', () {
      final json = validJson()..['url'] = 'javascript:alert(1)';
      expect(() => Link.fromJson(json), throwsFormatException);
      final key = validJson()..['normalizedUrl'] = 'data:text/plain,x';
      expect(() => Link.fromJson(key), throwsFormatException);
    });

    test('M1-AC22: rejects an empty url', () {
      final json = validJson()..['url'] = '';
      expect(() => Link.fromJson(json), throwsFormatException);
    });
  });
}
