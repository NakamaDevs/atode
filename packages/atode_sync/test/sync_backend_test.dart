import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

/// A [SyncBackend] test double that serves fixed pages by cursor.
final class FakeSyncBackend implements SyncBackend {
  FakeSyncBackend(this.pages);

  /// The page for each request cursor. The null key is the first page.
  final Map<String?, SyncPage> pages;
  final pushed = <Link>[];
  final requested = <String?>[];

  @override
  Future<void> push(Iterable<Link> links) async => pushed.addAll(links);

  @override
  Future<SyncPage> pull(String? cursor) async {
    requested.add(cursor);
    return pages[cursor]!;
  }
}

Link link(String path, {int day = 7}) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: DateTime.utc(2026, 12, day),
  source: LinkSource.chromeExtension,
);

void main() {
  group('SyncBackend', () {
    test('M2-AC11: a test double can implement push and pull', () async {
      final backend = FakeSyncBackend({
        null: SyncPage(links: [link('a')], cursor: 'c1', hasMore: false),
      });
      await backend.push([link('a'), link('b')]);
      expect(backend.pushed, [link('a'), link('b')]);
      final page = await backend.pull(null);
      expect(page.links, [link('a')]);
      expect(page.cursor, 'c1');
      expect(page.hasMore, isFalse);
      expect(() => page.links.add(link('c')), throwsUnsupportedError);
    });

    test('M2-AC11: a pull loop collects every link once', () async {
      final changed = link('a').markRead(DateTime.utc(2026, 12, 8));
      final backend = FakeSyncBackend({
        'start': SyncPage(
          links: [link('a'), link('b')],
          cursor: 'c1',
          hasMore: true,
        ),
        'c1': SyncPage(
          links: [link('c'), changed],
          cursor: 'c2',
          hasMore: true,
        ),
        'c2': SyncPage(links: const [], cursor: 'c3', hasMore: false),
      });
      final result = await pullAll(backend, since: 'start');
      expect(backend.requested, ['start', 'c1', 'c2']);
      expect(result.links, unorderedEquals([changed, link('b'), link('c')]));
      expect(result.links, hasLength(3));
      expect(result.cursor, 'c3');
      expect(() => result.links.clear(), throwsUnsupportedError);
    });

    test('M2-AC11: a pull loop stops on a cursor that does not move', () async {
      final backend = FakeSyncBackend({
        null: SyncPage(links: [link('a')], cursor: 'c1', hasMore: true),
        'c1': SyncPage(links: [link('b')], cursor: 'c1', hasMore: true),
      });
      await expectLater(pullAll(backend), throwsStateError);
      expect(backend.requested, [null, 'c1']);
    });
  });
}
