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
      expect(link.readAt, local.toUtc());
      expect(link.archivedAt!.isUtc, isTrue);
      expect(link.archivedAt, local.toUtc());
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

    Link full() => Link(
      url: 'https://example.com/full',
      normalizedUrl: 'https://example.com/full',
      title: 'Full',
      savedAt: savedAt,
      tags: const ['dart', 'web'],
      favorite: true,
      readAt: DateTime.utc(2026, 12, 8),
      archivedAt: DateTime.utc(2026, 12, 9),
      source: LinkSource.goodLinks,
    );

    test('M1-AC8: copyWith changes only the given fields', () {
      final original = full();
      final changed = original.copyWith(title: 'New');
      expect(changed.title, 'New');
      expect(changed.url, original.url);
      expect(changed.normalizedUrl, original.normalizedUrl);
      expect(changed.savedAt, original.savedAt);
      expect(changed.tags, original.tags);
      expect(changed.favorite, original.favorite);
      expect(changed.readAt, original.readAt);
      expect(changed.archivedAt, original.archivedAt);
      expect(changed.source, original.source);
      expect(original.copyWith(), original);
    });

    test('M1-AC9: links with the same fields are equal', () {
      expect(full(), full());
      expect(full().hashCode, full().hashCode);
    });

    test('M1-AC9: links that differ in one field are not equal', () {
      final base = full();
      final variants = <String, Link>{
        'url': base.copyWith(url: 'https://example.com/full?x=1'),
        'normalizedUrl': base.copyWith(
          normalizedUrl: 'https://example.com/other',
        ),
        'title': base.copyWith(title: 'Other'),
        'savedAt': base.copyWith(savedAt: DateTime.utc(2027)),
        'tags': base.copyWith(tags: ['dart']),
        'tag order': base.copyWith(tags: ['web', 'dart']),
        'favorite': base.copyWith(favorite: false),
        'readAt': base.markRead(DateTime.utc(2027)),
        'readAt null': base.markUnread(),
        'archivedAt': base.archive(DateTime.utc(2027)),
        'archivedAt null': base.unarchive(),
        'source': base.copyWith(source: LinkSource.manual),
      };
      variants.forEach((field, variant) {
        expect(variant, isNot(base), reason: 'differs in $field');
      });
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

    test(
      'M1-AC24: rejects a url or normalized url that is not http or https',
      () {
        Link build(String url, String normalizedUrl) => Link(
          url: url,
          normalizedUrl: normalizedUrl,
          title: '',
          savedAt: savedAt,
          source: LinkSource.manual,
        );
        for (final bad in [
          'javascript:alert(1)',
          'data:text/html,<script>alert(1)</script>',
          'file:///etc/passwd',
          'chrome://settings',
          'example.com/relative',
        ]) {
          expect(
            () => build(bad, 'https://example.com/'),
            throwsArgumentError,
            reason: 'url: $bad',
          );
          expect(
            () => build('https://example.com/', bad),
            throwsArgumentError,
            reason: 'normalizedUrl: $bad',
          );
          expect(
            () => sample().copyWith(url: bad),
            throwsArgumentError,
            reason: 'copyWith url: $bad',
          );
        }
      },
    );
  });
}
