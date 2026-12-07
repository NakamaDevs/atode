import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

/// A [PopupBackend] over a list of links, with recorded calls.
final class FakeBackend implements PopupBackend {
  FakeBackend({this.tab, this.saveOutcome = 'created'});

  ToolbarTab? tab;
  String saveOutcome;
  List<Link> links = [];
  final sent = <Map<String, Object?>>[];
  final opened = <String>[];
  Map<String, Object?> Function(Map<String, Object?>)? reply;

  @override
  Future<ToolbarTab?> toolbarTab() async => tab;

  @override
  Future<List<Link>> recentLinks() async => links;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (reply != null) return reply!(message);
    return message['type'] == 'save' ? {'outcome': saveOutcome} : {'ok': true};
  }

  @override
  Future<void> openTab(String url) async => opened.add(url);
}

Link link(String path, {String? title, bool read = false}) {
  final l = Link.capture(
    url: 'https://example.com/$path',
    title: title ?? path,
    savedAt: DateTime.utc(2026, 12, 7),
    source: LinkSource.chromeExtension,
  );
  return read ? l.markRead(DateTime.utc(2026, 12, 8)) : l;
}

void main() {
  group('PopupController', () {
    test('M3-AC4: the toolbar popup saves its tab and says so', () async {
      final backend = FakeBackend(
        tab: (id: 9, url: 'https://example.com/a', title: 'A'),
      );
      final controller = PopupController(backend);
      var changes = 0;
      controller.onChange = () => changes++;
      await controller.start();
      expect(backend.sent.first, {
        'type': 'save',
        'tab': {'id': 9, 'url': 'https://example.com/a', 'title': 'A'},
      });
      expect(controller.state.notice, 'Saved.');
      expect(controller.state.loading, isFalse);
      expect(changes, greaterThan(0));
    });

    test('M3-AC4: each save outcome has its own notice', () async {
      for (final (outcome, notice) in [
        ('duplicate', 'Already saved.'),
        ('refused', "This page can't be saved."),
        ('failed', 'Could not save this page.'),
      ]) {
        final backend = FakeBackend(
          tab: (id: 1, url: 'chrome://x', title: ''),
          saveOutcome: outcome,
        );
        final controller = PopupController(backend);
        await controller.start();
        expect(controller.state.notice, notice, reason: outcome);
      }
    });

    test('M3-AC9: a popup opened as a page saves nothing', () async {
      final backend = FakeBackend();
      final controller = PopupController(backend);
      await controller.start();
      expect(backend.sent, isEmpty);
      expect(controller.state.notice, isNull);
    });

    test(
      'M3-AC9: rows show the title, or the url when it is empty, and the host',
      () async {
        final backend = FakeBackend()
          ..links = [
            link('a', title: 'Alpha'),
            link('b', title: '', read: true),
          ];
        final controller = PopupController(backend);
        await controller.start();
        final rows = controller.state.rows;
        expect(rows.map((r) => r.label), ['Alpha', 'https://example.com/b']);
        expect(rows.map((r) => r.host), ['example.com', 'example.com']);
        expect(rows.map((r) => r.isRead), [false, true]);
      },
    );

    test('M3-AC10: actions send worker messages and reload the list', () async {
      final backend = FakeBackend()..links = [link('a'), link('b', read: true)];
      final controller = PopupController(backend);
      await controller.start();
      final [a, b] = controller.state.rows;

      await controller.toggleRead(a);
      await controller.toggleRead(b);
      backend.links = [link('b')];
      await controller.archive(a);
      expect(controller.state.rows.map((r) => r.normalizedUrl), [
        b.normalizedUrl,
      ]);
      await controller.delete(b);
      await controller.open(a);

      expect(backend.sent, [
        {'type': 'markRead', 'normalizedUrl': a.normalizedUrl},
        {'type': 'markUnread', 'normalizedUrl': b.normalizedUrl},
        {'type': 'archive', 'normalizedUrl': a.normalizedUrl},
        {'type': 'delete', 'normalizedUrl': b.normalizedUrl},
      ]);
      expect(backend.opened, [a.url]);
    });

    test('M3-AC10: a worker error shows as the notice', () async {
      final backend = FakeBackend()..links = [link('a')];
      final controller = PopupController(backend);
      await controller.start();
      backend.reply = (_) => {'error': 'No link for x.'};
      await controller.archive(controller.state.rows.single);
      expect(controller.state.notice, 'No link for x.');
    });
  });
}
