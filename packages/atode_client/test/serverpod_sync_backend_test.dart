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
  final builds = <String?>[];
  final omits = <List<String>?>[];
  final pages = <LinkPage>[];
  final updates = <List<LinkStateData>>[];
  final changePages = <ChangePage>[];

  @override
  Future<List<LinkStateData>> update(List<LinkStateData> states) async {
    updates.add(states);
    return [
      for (final s in states)
        s.copyWith(link: s.link.copyWith(title: 'merged ${s.link.title}')),
    ];
  }

  @override
  Future<ChangePage> changes(
    String? cursor,
    int limit, {
    String? build,
    List<String>? omit,
  }) async {
    lists.add((cursor, limit));
    builds.add(build);
    omits.add(omit);
    return changePages.removeAt(0);
  }

  @override
  Future<List<SaveOutcome>> save(List<LinkData> links) async {
    saves.add(links);
    return [for (final l in links) SaveOutcome(link: l, created: true)];
  }

  @override
  Future<LinkPage> list(String? cursor, int limit, {String? build}) async {
    lists.add((cursor, limit));
    builds.add(build);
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

  test('M11-AC14: pushStates sends at most 100 states and 256 KiB a call, '
      'and returns the merged states', () async {
    final states = [for (var i = 0; i < 250; i++) LinkState.created(link(i))];
    final merged = await ServerpodSyncBackend(fake).pushStates(states);
    expect([for (final u in fake.updates) u.length], [100, 100, 50]);
    expect(merged, hasLength(250));
    expect(merged.first.link.title, 'merged Link 0');
    expect(merged.last.key, states.last.key);

    fake.updates.clear();
    final big = [
      for (var i = 0; i < 6; i++)
        LinkState.created(link(i).copyWith(title: 'x' * 60000)),
    ];
    await ServerpodSyncBackend(fake).pushStates(big);
    expect(fake.updates.length, greaterThan(1));
    for (final call in fake.updates) {
      final bytes = utf8.encode(jsonEncode(call)).length;
      expect(bytes, lessThanOrEqualTo(ServerpodSyncBackend.maxSaveBytes));
    }

    fake.updates.clear();
    expect(await ServerpodSyncBackend(fake).pushStates(const []), isEmpty);
    expect(fake.updates, isEmpty);
  });

  test('M11-AC14: pullChanges maps a change page, tombstones too', () async {
    final live = LinkState.created(link(1));
    final gone = LinkState.created(link(2))
        .copyWith(deletedAt: DateTime.utc(2026, 12, 9));
    fake.changePages.add(
      ChangePage(
        states: [live.toData(), gone.toData()],
        cursor: 'c1',
        hasMore: false,
      ),
    );
    final page = await ServerpodSyncBackend(
      fake,
      pageSize: 50,
    ).pullChanges('c0');
    expect(page.states, [live, gone]);
    expect(page.cursor, 'c1');
    expect(page.hasMore, isFalse);
    expect(fake.lists, [('c0', 50)]);
  });

  group('GH38-AC9: pacing', () {
    test('after the tenth call, each call waits 1 s first', () async {
      final events = <String>[];
      final pacer = CallPacer(
        delay: (wait) async => events.add('wait ${wait.inMilliseconds}'),
      );
      final backend = ServerpodSyncBackend(fake, pacer: pacer);
      final states = [
        for (var i = 0; i < 1200; i++) LinkState.created(link(i)),
      ];
      final before = fake.updates.length;
      await backend.pushStates(states);
      fake.changePages.add(ChangePage(states: [], cursor: 'c', hasMore: false));
      await backend.pullChanges(null);

      // 12 update calls and 1 changes call: 13 calls, 3 of them paced.
      expect(fake.updates.length - before, 12);
      expect(events, ['wait 1000', 'wait 1000', 'wait 1000']);
      expect(pacer.calls, 13);
    });

    test('ten calls or fewer never wait', () async {
      final waits = <Duration>[];
      final pacer = CallPacer(delay: (wait) async => waits.add(wait));
      final backend = ServerpodSyncBackend(fake, pacer: pacer);
      await backend.push([for (var i = 0; i < 1000; i++) link(i)]);
      expect(fake.saves, hasLength(10));
      expect(waits, isEmpty);
    });

    test('a backend with no pacer never waits', () async {
      await ServerpodSyncBackend(fake)
          .push([for (var i = 0; i < 1200; i++) link(i)]);
      expect(fake.saves, hasLength(12));
    });
  });

  test('GH77-AC14: the pulls send the build of the client', () async {
    final fake = _FakeLink(client)
      ..pages.add(LinkPage(links: [], cursor: 'a', hasMore: false))
      ..changePages.add(ChangePage(states: [], cursor: 'c', hasMore: false));
    final backend = ServerpodSyncBackend(fake, build: 'mobile/0.7.0');
    await backend.pull(null);
    await backend.pullChanges(null);
    expect(fake.builds, ['mobile/0.7.0', 'mobile/0.7.0']);
  });

  group('GH77-AC61: namespaces that the client leaves out', () {
    final both = link(1).copyWith(
      customAttributes: {
        'atode': {'note': 'n'},
        'goodlinks': {
          'fields': {'id': 'g1'},
        },
      },
    );
    const atodeOnly = {
      'atode': {'note': 'n'},
    };

    test('the backend sends the list and removes the namespaces', () async {
      final fake = _FakeLink(client)
        ..pages.add(
          LinkPage(links: [both.toData()], cursor: 'a', hasMore: false),
        )
        ..changePages.add(
          ChangePage(
            states: [LinkState.created(both).toData()],
            cursor: 'c',
            hasMore: false,
          ),
        );
      final backend = ServerpodSyncBackend(
        fake,
        omitNamespaces: const {'goodlinks'},
      );
      final changes = await backend.pullChanges(null);
      expect(fake.omits, [
        ['goodlinks'],
      ]);
      expect(changes.states.single.link.customAttributes, atodeOnly);
      expect(
        changes.states.single.attributesChangedAt,
        LinkState.created(both).attributesChangedAt,
      );
      final listed = await backend.pull(null);
      expect(listed.links.single.customAttributes, atodeOnly);
      // The fake server answers a push with the state that it got.
      final pushed = await backend.pushStates([LinkState.created(both)]);
      expect(pushed.single.link.customAttributes, atodeOnly);
    });

    test('with no list, the backend sends none and removes nothing', () async {
      final fake = _FakeLink(client)
        ..changePages.add(
          ChangePage(
            states: [LinkState.created(both).toData()],
            cursor: 'c',
            hasMore: false,
          ),
        );
      final changes = await ServerpodSyncBackend(fake).pullChanges(null);
      expect(fake.omits, [null]);
      expect(
        changes.states.single.link.customAttributes,
        both.customAttributes,
      );
    });
  });

  test('GH77-AC14: with no build, the pulls send none', () async {
    final fake = _FakeLink(client)
      ..changePages.add(ChangePage(states: [], cursor: 'c', hasMore: false));
    await ServerpodSyncBackend(fake).pullChanges(null);
    expect(fake.builds, [null]);
  });
}
