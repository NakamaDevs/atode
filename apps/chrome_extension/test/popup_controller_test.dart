import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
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
  Object? sendError;
  Object? listError;

  @override
  Future<ToolbarTab?> toolbarTab() async => tab;

  @override
  Future<List<Link>> recentLinks() async {
    if (listError != null) throw listError!;
    return links;
  }

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (sendError != null) throw sendError!;
    if (reply != null) return reply!(message);
    return message['type'] == 'save' ? {'outcome': saveOutcome} : {'ok': true};
  }

  @override
  Future<void> openTab(String url) async => opened.add(url);

  SyncView view = (
    on: false,
    syncedAt: null,
    error: null,
    retryAt: null,
    unsynced: 0,
  );
  var syncs = 0;
  void Function()? onSync;
  Object? syncError;

  @override
  Future<void> sync() async {
    syncs++;
    if (syncError != null) throw syncError!;
    onSync?.call();
  }

  @override
  Future<SyncView> syncView() async => view;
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

    test('M3-AC4: a popup opened as a page saves nothing', () async {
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

    test('M3-AC9: unreadable storage ends loading with a notice', () async {
      final backend = FakeBackend()
        ..listError = const FormatException('atode.links.v1 is not an object');
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.state.loading, isFalse);
      expect(controller.state.notice, 'Could not read the saved links.');
      expect(controller.state.rows, isEmpty);
    });

    test(
      'M3-AC4: a worker that does not answer ends loading with a notice',
      () async {
        final backend = FakeBackend(
          tab: (id: 2, url: 'https://example.com/a', title: 'A'),
        )..sendError = StateError('Receiving end does not exist.');
        final controller = PopupController(backend);
        await controller.start();
        expect(controller.state.loading, isFalse);
        expect(controller.state.notice, 'The extension did not answer.');
      },
    );

    test(
      'M3-AC10: an action the worker does not answer shows a notice',
      () async {
        final backend = FakeBackend()..links = [link('a')];
        final controller = PopupController(backend);
        await controller.start();
        backend.sendError = StateError('Receiving end does not exist.');
        await controller.archive(controller.state.rows.single);
        expect(controller.state.notice, 'The extension did not answer.');
        expect(controller.state.rows, hasLength(1));
      },
    );
  });

  group('M5-AC7: the sync status line', () {
    for (final (name, view, text) in <(String, SyncView, String)>[
      (
        'off',
        (on: false, syncedAt: null, error: null, retryAt: null, unsynced: 0),
        'Sync is off.',
      ),
      (
        'never synced',
        (on: true, syncedAt: null, error: null, retryAt: null, unsynced: 0),
        'Not synced yet.',
      ),
      (
        'synced',
        (
          on: true,
          syncedAt: DateTime(2026, 12, 7, 9, 5),
          error: null,
          retryAt: null,
          unsynced: 0,
        ),
        'Synced at 09:05.',
      ),
      (
        'failed',
        (
          on: true,
          syncedAt: DateTime(2026, 12, 7, 9, 5),
          error: 'could not reach the server',
          retryAt: null,
          unsynced: 0,
        ),
        'Sync failed: could not reach the server.',
      ),
      (
        'waiting after a 429',
        (
          on: true,
          syncedAt: DateTime(2026, 12, 7, 9, 5),
          error: null,
          retryAt: DateTime(2026, 12, 7, 9, 7),
          unsynced: 0,
        ),
        'Sync waits: too many requests. Next try at 09:07.',
      ),
      (
        'one link could not sync',
        (
          on: true,
          syncedAt: DateTime(2026, 12, 7, 9, 5),
          error: null,
          retryAt: null,
          unsynced: 1,
        ),
        'Synced at 09:05. 1 link could not sync.',
      ),
      (
        'three links could not sync',
        (
          on: true,
          syncedAt: DateTime(2026, 12, 7, 9, 5),
          error: null,
          retryAt: null,
          unsynced: 3,
        ),
        'Synced at 09:05. 3 links could not sync.',
      ),
    ]) {
      test('shows "$text" when $name', () async {
        final backend = FakeBackend()..view = view;
        final controller = PopupController(backend);
        await controller.start();
        expect(controller.state.syncStatus, text);
        expect(controller.state.syncOff, name == 'off');
      });
    }

    test('start syncs after the save and shows the pulled links', () async {
      final backend =
          FakeBackend(tab: (id: 9, url: 'https://example.com/a', title: 'A'))
            ..view = (
              on: true,
              syncedAt: null,
              error: null,
              retryAt: null,
              unsynced: 0,
            );
      backend.onSync = () {
        expect(backend.sent, hasLength(1), reason: 'the save goes first');
        backend
          ..links = [link('remote'), link('a')]
          ..view = (
            on: true,
            syncedAt: DateTime(2026, 12, 7, 9, 5),
            error: null,
            retryAt: null,
            unsynced: 0,
          );
      };
      final controller = PopupController(backend);
      await controller.start();
      expect(backend.syncs, 1);
      expect(controller.state.rows.map((r) => r.label), ['remote', 'a']);
      expect(controller.state.notice, 'Saved.');
      expect(controller.state.syncStatus, 'Synced at 09:05.');
    });

    test('a sync that throws still shows the list and a status', () async {
      final backend = FakeBackend()
        ..links = [link('a')]
        ..view = (
          on: true,
          syncedAt: null,
          error: 'could not reach the server',
          retryAt: null,
          unsynced: 0,
        )
        ..syncError = StateError('no receiver');
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.state.rows, hasLength(1));
      expect(
        controller.state.syncStatus,
        'Sync failed: could not reach the server.',
      );
    });
  });
}
