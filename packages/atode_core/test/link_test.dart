import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

void main() {
  final savedAt = DateTime.utc(2026, 12, 7, 9, 30);

  Link sample() => Link(
    url: 'https://Example.com/a?utm_source=x',
    normalizedUrl: 'https://example.com/a',
    title: 'An article',
    savedAt: savedAt,
    source: LinkSource.chromeExtension,
  );

  group('Link', () {
    test('M1-AC1: a new link is unread, not archived, and not a favorite', () {
      final link = sample();
      expect(link.isRead, isFalse);
      expect(link.isArchived, isFalse);
      expect(link.favorite, isFalse);
      expect(link.tags, isEmpty);
      expect(link.readAt, isNull);
      expect(link.archivedAt, isNull);
    });

    test('M1-AC2: keeps every field it was given', () {
      final readAt = DateTime.utc(2026, 12, 8);
      final archivedAt = DateTime.utc(2026, 12, 9);
      final link = Link(
        url: 'https://example.com/b',
        normalizedUrl: 'https://example.com/b',
        title: 'B',
        savedAt: savedAt,
        tags: const ['dart', 'web'],
        favorite: true,
        readAt: readAt,
        archivedAt: archivedAt,
        source: LinkSource.manual,
      );
      expect(link.url, 'https://example.com/b');
      expect(link.normalizedUrl, 'https://example.com/b');
      expect(link.title, 'B');
      expect(link.savedAt, savedAt);
      expect(link.tags, ['dart', 'web']);
      expect(link.favorite, isTrue);
      expect(link.readAt, readAt);
      expect(link.archivedAt, archivedAt);
      expect(link.source, LinkSource.manual);
    });

    test('M1-AC3: stores every time in UTC', () {
      final local = DateTime(2026, 12, 7, 9, 30);
      final link = sample().markRead(local).archive(local);
      final fresh = Link(
        url: 'https://example.com',
        normalizedUrl: 'https://example.com/',
        title: '',
        savedAt: local,
        source: LinkSource.manual,
      );
      expect(fresh.savedAt.isUtc, isTrue);
      expect(fresh.savedAt, local.toUtc());
      expect(link.readAt!.isUtc, isTrue);
      expect(link.archivedAt!.isUtc, isTrue);
    });

    test('M1-AC4: drops blank and repeated tags, and trims the rest', () {
      final link = sample().copyWith(tags: [' dart ', 'dart', '', 'web']);
      expect(link.tags, ['dart', 'web']);
    });

    test('M1-AC5: tags cannot be changed from outside', () {
      final tags = ['dart'];
      final link = sample().copyWith(tags: tags);
      tags.add('web');
      expect(link.tags, ['dart']);
      expect(() => link.tags.add('x'), throwsUnsupportedError);
    });

    test('M1-AC6: markRead and markUnread set and clear readAt', () {
      final at = DateTime.utc(2026, 12, 8);
      final read = sample().markRead(at);
      expect(read.isRead, isTrue);
      expect(read.readAt, at);
      expect(read.markUnread().readAt, isNull);
    });

    test('M1-AC7: archive and unarchive set and clear archivedAt', () {
      final at = DateTime.utc(2026, 12, 8);
      final archived = sample().archive(at);
      expect(archived.isArchived, isTrue);
      expect(archived.archivedAt, at);
      expect(archived.unarchive().archivedAt, isNull);
    });

    test('M1-AC8: copyWith changes only the given fields', () {
      final link = sample().copyWith(title: 'New', favorite: true);
      expect(link.title, 'New');
      expect(link.favorite, isTrue);
      expect(link.url, sample().url);
      expect(link.savedAt, savedAt);
    });

    test('M1-AC9: links with the same fields are equal', () {
      expect(sample(), sample());
      expect(sample().hashCode, sample().hashCode);
      expect(sample().copyWith(tags: ['a']), sample().copyWith(tags: ['a']));
      expect(sample(), isNot(sample().copyWith(title: 'Other')));
      expect(sample(), isNot(sample().copyWith(tags: ['a'])));
    });

    test('M1-AC10: rejects an empty url or normalized url', () {
      expect(
        () => Link(
          url: '',
          normalizedUrl: 'https://example.com/',
          title: '',
          savedAt: savedAt,
          source: LinkSource.manual,
        ),
        throwsArgumentError,
      );
      expect(
        () => Link(
          url: 'https://example.com',
          normalizedUrl: ' ',
          title: '',
          savedAt: savedAt,
          source: LinkSource.manual,
        ),
        throwsArgumentError,
      );
    });
  });
}
