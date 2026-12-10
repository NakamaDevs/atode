import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

final class RecordingBadge implements Badge {
  final shown = <(int, String)>[];

  @override
  Future<void> show(int tabId, String text) async => shown.add((tabId, text));
}

/// A badge that fails, as `setBadgeText` does for a closed tab.
final class ThrowingBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async =>
      throw StateError('No tab with id: $tabId.');
}

/// A store whose every call fails, as a broken storage area would.
final class FailingStore implements LinkStore {
  @override
  Future<SaveResult> save(Link link) async =>
      throw const FormatException('broken storage');
  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) async =>
      throw UnimplementedError();
  @override
  Future<Link?> find(String normalizedUrl) async => throw UnimplementedError();
  @override
  Future<void> update(Link link) async => throw UnimplementedError();
  @override
  Future<bool> delete(String normalizedUrl) async => throw UnimplementedError();
}

void main() {
  late InMemoryLinkStore store;
  late RecordingBadge badge;
  late TabSaver saver;
  final now = DateTime.utc(2026, 12, 7, 10);

  setUp(() {
    store = InMemoryLinkStore();
    badge = RecordingBadge();
    saver = TabSaver(store, badge, clock: () => now);
  });

  group('TabSaver', () {
    test('M3-AC4: saves a new page and shows ✓', () async {
      final outcome = await saver.saveTab(
        tabId: 7,
        url: ' https://example.com/a?utm_source=x ',
        title: 'A',
      );
      expect(outcome, SaveOutcome.created);
      expect(badge.shown, [(7, '✓')]);
      final saved = (await store.list()).single;
      expect(saved.url, 'https://example.com/a?utm_source=x');
      expect(saved.normalizedUrl, 'https://example.com/a');
      expect(saved.title, 'A');
      expect(saved.source, LinkSource.chromeExtension);
      expect(saved.savedAt, now);
    });

    test('M3-AC4: a page already saved shows = and stays unchanged', () async {
      await saver.saveTab(tabId: 7, url: 'https://example.com/a', title: 'A');
      final outcome = await saver.saveTab(
        tabId: 8,
        url: 'https://EXAMPLE.com/a#top',
        title: 'Other',
      );
      expect(outcome, SaveOutcome.duplicate);
      expect(badge.shown.last, (8, '='));
      expect((await store.list()).single.title, 'A');
    });

    test(
      'M3-AC5: a menu click on a link saves the link with no title',
      () async {
        final outcome = await saver.saveFromMenu(
          tabId: 3,
          pageUrl: 'https://example.com/page',
          pageTitle: 'Page',
          linkUrl: 'https://example.com/linked',
        );
        expect(outcome, SaveOutcome.created);
        final saved = (await store.list()).single;
        expect(saved.url, 'https://example.com/linked');
        expect(saved.title, '');
        expect(badge.shown, [(3, '✓')]);
      },
    );

    test('M3-AC5: a menu click on a page saves the page', () async {
      await saver.saveFromMenu(
        tabId: 3,
        pageUrl: 'https://example.com/page',
        pageTitle: 'Page',
        linkUrl: null,
      );
      final saved = (await store.list()).single;
      expect(saved.url, 'https://example.com/page');
      expect(saved.title, 'Page');
    });

    test(
      'M3-AC6: refuses a url that is not http or https and shows !',
      () async {
        for (final url in [
          'chrome://extensions',
          'file:///etc/hosts',
          'javascript:alert(1)',
          '',
          null,
        ]) {
          final outcome = await saver.saveTab(tabId: 5, url: url, title: 'x');
          expect(outcome, SaveOutcome.refused, reason: '$url');
        }
        expect(await store.list(includeArchived: true), isEmpty);
        expect(badge.shown.map((s) => s.$2).toSet(), {'!'});
      },
    );

    test('M3-AC6: a store failure shows ! and reports failed', () async {
      final failing = TabSaver(FailingStore(), badge, clock: () => now);
      final outcome = await failing.saveTab(
        tabId: 5,
        url: 'https://example.com/a',
        title: 'A',
      );
      expect(outcome, SaveOutcome.failed);
      expect(badge.shown, [(5, '!')]);
    });

    test('M3-AC5: a save with no tab shows no badge', () async {
      final outcome = await saver.saveFromMenu(
        tabId: null,
        pageUrl: null,
        pageTitle: null,
        linkUrl: 'https://example.com/linked',
      );
      expect(outcome, SaveOutcome.created);
      expect(badge.shown, isEmpty);
    });

    test('M3-AC4: a badge error does not change the outcome', () async {
      final store = InMemoryLinkStore();
      final saver = TabSaver(store, ThrowingBadge());
      expect(
        await saver.saveTab(tabId: 3, url: 'https://example.com/b', title: 'B'),
        SaveOutcome.created,
      );
      expect(await store.find('https://example.com/b'), isNotNull);
    });
  });

  group('M5-AC6: TabSaver onCreated', () {
    test('runs for a created link only', () async {
      final store = InMemoryLinkStore();
      final created = <String>[];
      final saver = TabSaver(
        store,
        RecordingBadge(),
        onCreated: (link) => created.add(link.normalizedUrl),
      );
      await saver.saveTab(tabId: 1, url: 'https://example.com/a', title: 'A');
      await saver.saveTab(tabId: 1, url: 'https://example.com/a', title: 'A');
      await saver.saveTab(tabId: 1, url: 'chrome://extensions', title: '');
      expect(created, ['https://example.com/a']);
    });

    test('an error in onCreated does not change the outcome', () async {
      final saver = TabSaver(
        InMemoryLinkStore(),
        RecordingBadge(),
        onCreated: (_) => throw StateError('sync is broken'),
      );
      expect(
        await saver.saveTab(tabId: 1, url: 'https://example.com/a', title: ''),
        SaveOutcome.created,
      );
    });
  });
}
