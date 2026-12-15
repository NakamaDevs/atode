import 'package:atode_chrome_extension/atode_chrome_extension.dart';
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

void main() {
  late RecordingBadge badge;
  late List<(String?, String?)> saves;
  late SaveStatus next;

  Future<({SaveStatus outcome, String? error})> save({
    required String? url,
    required String? title,
  }) async {
    saves.add((url, title));
    return (outcome: next, error: null);
  }

  setUp(() {
    badge = RecordingBadge();
    saves = [];
    next = SaveStatus.created;
  });

  group('TabSaver', () {
    test('M3-AC4: each outcome of a save has its badge', () async {
      final saver = TabSaver(save, badge);
      for (final (status, text) in [
        (SaveStatus.created, '✓'),
        (SaveStatus.duplicate, '='),
        (SaveStatus.queued, '…'),
        (SaveStatus.refused, '!'),
        (SaveStatus.failed, '!'),
      ]) {
        next = status;
        final result = await saver.saveTab(
          tabId: 7,
          url: 'https://example.com/a',
          title: 'A',
        );
        expect(result.outcome, status);
        expect(badge.shown.last, (7, text));
      }
      expect(saves, hasLength(5));
      expect(saves.first, ('https://example.com/a', 'A'));
    });

    test(
      'M3-AC5: a menu click on a link saves the link with no title',
      () async {
        await TabSaver(save, badge).saveFromMenu(
          tabId: 7,
          pageUrl: 'https://example.com/page',
          pageTitle: 'Page',
          linkUrl: 'https://example.com/target',
        );
        expect(saves.single, ('https://example.com/target', ''));
      },
    );

    test('M3-AC5: a menu click on a page saves the page', () async {
      await TabSaver(save, badge).saveFromMenu(
        tabId: 7,
        pageUrl: 'https://example.com/page',
        pageTitle: 'Page',
        linkUrl: null,
      );
      expect(saves.single, ('https://example.com/page', 'Page'));
    });

    test('M3-AC5: a save with no tab shows no badge', () async {
      final result = await TabSaver(
        save,
        badge,
      ).saveTab(tabId: null, url: 'https://example.com/a', title: 'A');
      expect(result.outcome, SaveStatus.created);
      expect(badge.shown, isEmpty);
    });

    test('M3-AC4: a badge error does not change the outcome', () async {
      final result = await TabSaver(
        save,
        ThrowingBadge(),
      ).saveTab(tabId: 7, url: 'https://example.com/a', title: 'A');
      expect(result.outcome, SaveStatus.created);
    });
  });
}
