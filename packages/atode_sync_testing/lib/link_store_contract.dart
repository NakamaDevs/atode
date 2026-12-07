/// The behavior every `LinkStore` implementation must have.
///
/// Run [linkStoreContract] inside a `group` with a factory for your store.
library;

import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

/// The behavior every [LinkStore] must have (M2-AC1 to M2-AC10, M2-AC13).
///
/// [create] returns a new, empty store for each test.
void linkStoreContract(Future<LinkStore> Function() create) {
  late LinkStore store;

  setUp(() async {
    store = await create();
  });

  Link link(String path, {DateTime? savedAt, String title = ''}) =>
      Link.capture(
        url: 'https://example.com/$path',
        title: title,
        savedAt: savedAt ?? DateTime.utc(2026, 12, 7),
        source: LinkSource.chromeExtension,
      );

  test('M2-AC1: saving a new link creates it and lists it', () async {
    final a = link('a', title: 'A');
    final result = await store.save(a);
    expect(result.created, isTrue);
    expect(result.link, a);
    expect(await store.list(), [a]);
  });

  test('M2-AC2: saving a duplicate keeps one unchanged entry', () async {
    final first = link(
      'a',
      title: 'First',
      savedAt: DateTime.utc(2026, 12, 1),
    ).copyWith(tags: ['dart']).markRead(DateTime.utc(2026, 12, 2));
    await store.save(first);

    final again = Link.capture(
      url: 'https://EXAMPLE.com/a?utm_source=newsletter#top',
      title: 'Second',
      savedAt: DateTime.utc(2026, 12, 7),
      source: LinkSource.manual,
    );
    expect(again.normalizedUrl, first.normalizedUrl);

    final result = await store.save(again);
    expect(result.created, isFalse);
    expect(result.link, first);
    expect(await store.list(), [first]);
    final stored = await store.find(first.normalizedUrl);
    expect(stored!.savedAt, DateTime.utc(2026, 12, 1));
    expect(stored.readAt, DateTime.utc(2026, 12, 2));
    expect(stored.tags, ['dart']);
    expect(stored.title, 'First');
  });

  test('M2-AC3: lists newest first, then by normalized url', () async {
    final old = link('old', savedAt: DateTime.utc(2026, 1, 1));
    final b = link('b', savedAt: DateTime.utc(2026, 6, 1));
    final a = link('a', savedAt: DateTime.utc(2026, 6, 1));
    final newest = link('new', savedAt: DateTime.utc(2026, 12, 1));
    for (final l in [old, b, newest, a]) {
      await store.save(l);
    }
    expect(await store.list(), [newest, a, b, old]);
  });

  test('M2-AC4: hides archived links unless asked', () async {
    final kept = link('kept', savedAt: DateTime.utc(2026, 2, 1));
    final archived = link(
      'archived',
      savedAt: DateTime.utc(2026, 3, 1),
    ).archive(DateTime.utc(2026, 3, 2));
    await store.save(kept);
    await store.save(archived);
    expect(await store.list(), [kept]);
    expect(await store.list(includeArchived: true), [archived, kept]);
  });

  test('M2-AC5: limit returns the first n and rejects a negative', () async {
    for (var day = 1; day <= 5; day++) {
      await store.save(link('d$day', savedAt: DateTime.utc(2026, 12, day)));
    }
    final two = await store.list(limit: 2);
    expect(two.map((l) => l.url), [
      'https://example.com/d5',
      'https://example.com/d4',
    ]);
    expect(await store.list(limit: 0), isEmpty);
    expect(await store.list(limit: 50), hasLength(5));
    expect(() => store.list(limit: -1), throwsArgumentError);
  });

  test('M2-AC6: update replaces the stored link', () async {
    final a = link('a');
    await store.save(a);
    final read = a.markRead(DateTime.utc(2026, 12, 8));
    await store.update(read);
    expect(await store.find(a.normalizedUrl), read);
    expect(await store.list(), [read]);
  });

  test('M2-AC7: update of a missing link throws and changes nothing', () async {
    final a = link('a');
    await store.save(a);
    final missing = link('missing');
    await expectLater(
      store.update(missing),
      throwsA(
        isA<LinkNotFoundException>().having(
          (e) => e.normalizedUrl,
          'normalizedUrl',
          missing.normalizedUrl,
        ),
      ),
    );
    expect(await store.list(), [a]);
  });

  test('M2-AC8: delete removes a link once', () async {
    final a = link('a');
    final b = link('b');
    await store.save(a);
    await store.save(b);
    expect(await store.delete(a.normalizedUrl), isTrue);
    expect(await store.find(a.normalizedUrl), isNull);
    expect(await store.list(), [b]);
    expect(await store.delete(a.normalizedUrl), isFalse);
  });

  test('M2-AC9: find returns the stored link or null', () async {
    final a = link('a');
    await store.save(a);
    expect(await store.find(a.normalizedUrl), a);
    expect(await store.find('https://example.com/none'), isNull);
  });

  test('M2-AC10: a returned list cannot be changed', () async {
    final a = link('a');
    await store.save(a);
    final listed = await store.list();
    expect(() => listed.add(link('b')), throwsUnsupportedError);
    expect(() => listed.clear(), throwsUnsupportedError);
    expect(await store.list(), [a]);
  });

  test('M2-AC13: overlapping saves of one key create it once', () async {
    final first = link('a', title: 'First');
    final again = Link.capture(
      url: 'https://example.com/a?utm_source=x',
      title: 'Second',
      savedAt: DateTime.utc(2026, 12, 8),
      source: LinkSource.manual,
    );
    final results = await Future.wait([store.save(first), store.save(again)]);
    expect(results.where((r) => r.created), hasLength(1));
    final stored = (await store.list()).single;
    expect(results.map((r) => r.link), everyElement(stored));
  });

  test('M2-AC13: overlapping saves of different links keep all', () async {
    final links = [
      for (var day = 1; day <= 5; day++)
        link('d$day', savedAt: DateTime.utc(2026, 12, day)),
    ];
    final results = await Future.wait(links.map(store.save));
    expect(results.every((r) => r.created), isTrue);
    expect(await store.list(), links.reversed.toList());
  });
}
