import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_mapper.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

void main() {
  final added = DateTime.utc(2024, 3, 1, 10);

  test('GH39-AC13: maps each field by the table', () {
    final outcome = mapGoodLinksLink(
      GoodLinksLink(
        id: '0f1e',
        url: ' https://Example.com/Articles/One#part ',
        addedAt: added,
        title: 'Example article one',
        tags: const ['reading', 'dev/dart', 'reading'],
        starred: true,
        readAt: DateTime.utc(2024, 3, 2, 9),
      ),
    );
    final link = (outcome as Mapped).link;
    expect(link.url, 'https://Example.com/Articles/One#part');
    expect(
      link.normalizedUrl,
      normalizeUrl('https://Example.com/Articles/One#part'),
    );
    expect(link.title, 'Example article one');
    expect(link.savedAt, added);
    expect(link.readAt, DateTime.utc(2024, 3, 2, 9));
    expect(link.favorite, isTrue);
    // A path tag stays one tag.
    expect(link.tags, ['reading', 'dev/dart']);
    expect(link.archivedAt, isNull);
    expect(link.source, LinkSource.goodLinks);
    expect(outcome.suspectDate, isFalse);
  });

  test('GH39-AC13: absent fields give an empty title, no tags, not read, '
      'and no favorite', () {
    final link = (mapGoodLinksLink(
      GoodLinksLink(id: 'a1', url: 'https://example.org/two', addedAt: added),
    ) as Mapped).link;
    expect(link.title, '');
    expect(link.tags, isEmpty);
    expect(link.readAt, isNull);
    expect(link.favorite, isFalse);
  });

  test('GH39-AC14: a URL that is not http or https is "not-http"', () {
    for (final url in [
      'ftp://example.com/file',
      'file:///Users/x/page.html',
      'goodlinks://x-callback-url/open',
      'mailto:someone@example.com',
      'about:blank',
      'no scheme at all',
      '',
    ]) {
      final outcome = mapGoodLinksLink(
        GoodLinksLink(id: 'x', url: url, addedAt: added),
      );
      expect((outcome as Skipped).reason, SkipReason.notHttp, reason: url);
    }
  });

  test('GH39-AC14: a link that atode_core refuses is "invalid"', () {
    final outcome = mapGoodLinksLink(
      GoodLinksLink(id: 'x', url: 'https://', addedAt: added),
    );
    expect((outcome as Skipped).reason, SkipReason.invalid);
  });

  test('GH39-AC15: a saved time before 2000 is imported and counted', () {
    final outcome = mapGoodLinksLink(
      GoodLinksLink(
        id: 'x',
        url: 'https://example.com/old',
        addedAt: DateTime.utc(1970),
      ),
    ) as Mapped;
    expect(outcome.suspectDate, isTrue);
    expect(outcome.link.savedAt, DateTime.utc(1970));
  });
}
