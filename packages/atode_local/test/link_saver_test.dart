import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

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
  final now = DateTime.utc(2026, 12, 7, 10);
  late InMemoryLinkStore store;
  late LinkSaver saver;

  setUp(() {
    store = InMemoryLinkStore();
    saver = LinkSaver(store, source: LinkSource.manual, clock: () => now);
  });

  group('GH17-AC4: LinkSaver.save takes a URL and a title', () {
    test('stores a new link with the given source', () async {
      final outcome = await saver.save(
        url: ' https://example.com/a?utm_source=x ',
        title: 'A',
      );
      expect(outcome, SaveOutcome.created);
      final saved = (await store.list()).single;
      expect(saved.url, 'https://example.com/a?utm_source=x');
      expect(saved.normalizedUrl, 'https://example.com/a');
      expect(saved.title, 'A');
      expect(saved.source, LinkSource.manual);
      expect(saved.savedAt, now);
    });

    test('a link already saved is a duplicate and stays unchanged', () async {
      await saver.save(url: 'https://example.com/a', title: 'A');
      final outcome = await saver.save(
        url: 'https://EXAMPLE.com/a#top',
        title: 'Other',
      );
      expect(outcome, SaveOutcome.duplicate);
      expect((await store.list()).single.title, 'A');
    });

    test('a null title saves an empty one', () async {
      await saver.save(url: 'https://example.com/a', title: null);
      expect((await store.list()).single.title, '');
    });

    test('refuses a url that is not http or https', () async {
      for (final url in [
        'chrome://extensions',
        'file:///etc/hosts',
        'javascript:alert(1)',
        '',
        null,
      ]) {
        expect(
          await saver.save(url: url, title: 'x'),
          SaveOutcome.refused,
          reason: '$url',
        );
      }
      expect(await store.list(includeArchived: true), isEmpty);
    });

    test('a store failure reports failed', () async {
      final failing = LinkSaver(FailingStore(), source: LinkSource.manual);
      expect(
        await failing.save(url: 'https://example.com/a', title: 'A'),
        SaveOutcome.failed,
      );
    });

    test('tells the syncer about a created link only', () async {
      final created = <String>[];
      final saver = LinkSaver(
        store,
        source: LinkSource.manual,
        onCreated: (link) => created.add(link.normalizedUrl),
      );
      await saver.save(url: 'https://example.com/a', title: 'A');
      await saver.save(url: 'https://example.com/a', title: 'A');
      await saver.save(url: 'chrome://extensions', title: '');
      expect(created, ['https://example.com/a']);
    });

    test('an error in onCreated does not change the outcome', () async {
      final saver = LinkSaver(
        store,
        source: LinkSource.manual,
        onCreated: (_) => throw StateError('sync is broken'),
      );
      expect(
        await saver.save(url: 'https://example.com/a', title: ''),
        SaveOutcome.created,
      );
    });
  });
}
