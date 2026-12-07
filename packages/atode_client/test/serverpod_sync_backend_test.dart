import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

/// Records the calls instead of sending them; no network.
class _FakeLink extends EndpointLink {
  _FakeLink(super.caller);

  final saves = <List<LinkData>>[];
  final lists = <(String?, int)>[];
  final pages = <LinkPage>[];

  @override
  Future<List<SaveOutcome>> save(List<LinkData> links) async {
    saves.add(links);
    return [for (final l in links) SaveOutcome(link: l, created: true)];
  }

  @override
  Future<LinkPage> list(String? cursor, int limit) async {
    lists.add((cursor, limit));
    return pages.removeAt(0);
  }
}

Link link(int i) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Link $i',
  savedAt: DateTime.utc(2026, 12, 7, 0, 0, i),
  source: LinkSource.chromeExtension,
).copyWith(tags: ['t$i']);

void main() {
  late Client client;
  late _FakeLink fake;

  setUp(() {
    client = Client('http://localhost:8190/');
    fake = _FakeLink(client);
  });

  tearDown(() => client.close());

  test('M4-AC15: push sends at most 100 links in each save call', () async {
    final links = [for (var i = 0; i < 250; i++) link(i)];
    await ServerpodSyncBackend(fake).push(links);
    expect([for (final s in fake.saves) s.length], [100, 100, 50]);
    final sent = [for (final s in fake.saves) ...s];
    expect([for (final d in sent) d.url], [for (final l in links) l.url]);
    expect(sent.first.tags, ['t0']);
    expect(sent.first.source, 'chromeExtension');

    fake.saves.clear();
    await ServerpodSyncBackend(fake).push(const []);
    expect(fake.saves, isEmpty);
  });

  test('M4-AC15: push also keeps each save call under 256 KiB', () async {
    final long = 'x' * 3000;
    final links = [
      for (var i = 0; i < 100; i++)
        Link.capture(
          url: 'https://example.com/$i?q=$long',
          title: long,
          savedAt: DateTime.utc(2026, 12, 7),
          source: LinkSource.chromeExtension,
        ),
    ];
    await ServerpodSyncBackend(fake).push(links);
    expect(fake.saves.length, greaterThan(1));
    for (final batch in fake.saves) {
      final bytes = utf8.encode(jsonEncode(batch)).length;
      expect(bytes, lessThanOrEqualTo(ServerpodSyncBackend.maxSaveBytes));
    }
    expect([for (final s in fake.saves) ...s].length, 100);
  });

  test(
    'M4-AC15: pull maps a page and passes the cursor and page size',
    () async {
      final a = link(1).markRead(DateTime.utc(2026, 12, 8));
      fake.pages.add(
        LinkPage(
          links: [
            LinkData(
              url: a.url,
              normalizedUrl: a.normalizedUrl,
              title: a.title,
              savedAt: a.savedAt,
              tags: a.tags.toList(),
              favorite: a.favorite,
              readAt: a.readAt,
              source: a.source.name,
            ),
          ],
          cursor: 'next',
          hasMore: true,
        ),
      );
      final page = await ServerpodSyncBackend(fake, pageSize: 7).pull('start');
      expect(fake.lists, [('start', 7)]);
      expect(page.links, [a]);
      expect(page.cursor, 'next');
      expect(page.hasMore, isTrue);
    },
  );

  test(
    'M4-AC15: pull refuses a link the server sent that core rejects',
    () async {
      fake.pages.add(
        LinkPage(
          links: [
            LinkData(
              url: 'https://example.com/a',
              normalizedUrl: 'https://example.com/a',
              title: '',
              savedAt: DateTime.utc(2026, 12, 7),
              tags: [],
              favorite: false,
              source: 'carrierPigeon',
            ),
          ],
          cursor: 'c',
          hasMore: false,
        ),
      );
      await expectLater(
        ServerpodSyncBackend(fake).pull(null),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('M4-AC15: a page size outside 1 to 500 is refused', () {
    expect(() => ServerpodSyncBackend(fake, pageSize: 0), throwsArgumentError);
    expect(
      () => ServerpodSyncBackend(fake, pageSize: 501),
      throwsArgumentError,
    );
  });

  test('M4-AC15: it is a SyncBackend that pullAll can drive', () async {
    fake.pages
      ..add(LinkPage(links: [], cursor: 'a', hasMore: true))
      ..add(LinkPage(links: [], cursor: 'b', hasMore: false));
    final result = await pullAll(ServerpodSyncBackend(fake));
    expect(result.cursor, 'b');
    expect(fake.lists.map((l) => l.$1), [null, 'a']);
  });
}
