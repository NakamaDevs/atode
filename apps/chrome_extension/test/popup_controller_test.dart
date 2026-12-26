import 'dart:async';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

/// A [PopupBackend] over a worker in memory, with recorded messages.
base class FakeBackend implements PopupBackend {
  FakeBackend({this.tab, this.saveOutcome = 'created'});

  ToolbarTab? tab;
  String saveOutcome;
  String? saveError;

  /// The links of the server, newest first.
  List<LinkState> states = [];
  List<LinkState> waiting = [];
  var on = true;
  var fromCache = false;
  String? listError;

  final sent = <Map<String, Object?>>[];
  final opened = <String>[];
  Object? sendError;

  PopupAccount who = (signedIn: true, name: 'Ada');
  var optionsOpened = 0;

  @override
  Future<PopupAccount> account() async => who;

  @override
  Future<void> openOptions() async => optionsOpened++;
  String? changeError;

  @override
  Future<ToolbarTab?> toolbarTab() async => tab;

  @override
  Future<int> windowId() async => 1;

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (sendError != null) throw sendError!;
    switch (message['type']) {
      case 'clearSettings' when changeError == null:
        who = (signedIn: false, name: null);
        states = [];
        on = false;
        return {'ok': true};
      case 'save':
        return {'outcome': saveOutcome, 'error': ?saveError};
      case 'list' || 'search':
        final query = message['query'] as String?;
        final all = [
          for (final state in states)
            if (query == null || state.link.title.contains(query)) state,
        ];
        final from = int.parse((message['cursor'] as String?) ?? '0');
        return {
          'states': [
            for (final state in all.skip(from).take(50)) stateToJson(state),
          ],
          'cursor': from + 50 < all.length ? '${from + 50}' : null,
          'waiting': [for (final state in waiting) stateToJson(state)],
          'on': on,
          'fromCache': fromCache,
          'error': listError,
        };
      default:
        return changeError == null ? {'ok': true} : {'error': changeError};
    }
  }

  @override
  Future<void> openTab(String url) async => opened.add(url);
}

/// A backend whose server does not answer the list until [gate].
final class _SlowList extends FakeBackend {
  final gate = Completer<void>();

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    if (message['type'] == 'list') await gate.future;
    return super.send(message);
  }
}

/// A backend whose worker does not answer a save until [gate].
final class _SlowSave extends FakeBackend {
  _SlowSave({super.tab});

  final gate = Completer<void>();

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    final reply = super.send(message);
    if (message['type'] == 'save') await gate.future;
    return reply;
  }
}

List<LinkState> many(int count) => [
  for (var i = count - 1; i >= 0; i--)
    state('p${i.toString().padLeft(2, '0')}'),
];

void main() {
  Iterable<String?> types(FakeBackend backend) =>
      backend.sent.map((message) => message['type'] as String?);

  group('GH110-AC11 the header', () {
    test('has the name of the account', () async {
      final controller = PopupController(FakeBackend());
      expect(controller.accountText, isNull);
      await controller.start();
      expect(controller.accountText, 'Ada');
      expect(controller.account?.signedIn, isTrue);
    });

    test('shows the account before the server answers the list', () async {
      final backend = _SlowList();
      final controller = PopupController(backend);
      final started = controller.start();
      await pumpEventQueue();
      expect(controller.accountText, 'Ada');
      expect(controller.state.loading, isTrue);
      backend.gate.complete();
      await started;
    });

    test('says that a pasted token is in use', () async {
      final backend = FakeBackend()..who = (signedIn: true, name: null);
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.accountText, 'Signed in with an API token');
    });

    test('sign out clears the account and the list', () async {
      final backend = FakeBackend()..states = [state('a')];
      final controller = PopupController(backend);
      var cleared = 0;
      controller.onSignedOut = () => cleared++;
      await controller.start();
      expect(controller.state.rows, hasLength(1));
      await controller.signOut();
      expect(cleared, 1);
      expect(types(backend), contains('clearSettings'));
      expect(controller.accountText, 'Not signed in');
      expect(controller.account?.signedIn, isFalse);
      expect(controller.signingOut, isFalse);
      expect(controller.state.rows, isEmpty);
      expect(controller.state.syncOff, isTrue);
    });

    test('a sign-out that fails keeps the account and says why', () async {
      final backend = FakeBackend()..changeError = 'No storage.';
      final controller = PopupController(backend)
        ..onSignedOut = () => fail('The browser is still signed in.');
      await controller.start();
      await controller.signOut();
      expect(controller.accountText, 'Ada');
      expect(controller.state.notice, 'No storage.');
    });

    test('"Options" opens the options page', () async {
      final backend = FakeBackend();
      await PopupController(backend).options();
      expect(backend.optionsOpened, 1);
    });
  });

  group('PopupController', () {
    test(
      'GH101-AC1: the popup opens with the list and saves nothing',
      () async {
        final backend = FakeBackend(
          tab: (id: 7, url: 'https://example.com/a', title: 'A'),
        )..states = [state('b')];
        final controller = PopupController(backend);
        expect(controller.state.loading, isTrue);

        await controller.start();

        expect(types(backend), ['list']);
        expect(controller.canSave, isTrue);
        expect(controller.state.loading, isFalse);
        expect(controller.state.notice, isNull);
        expect(controller.state.rows.single.url, 'https://example.com/b');
      },
    );

    test('GH101-AC2: "Save this page" saves the tab and says so', () async {
      final backend = FakeBackend(
        tab: (id: 7, url: 'https://example.com/a', title: 'A'),
      )..states = many(12);
      final controller = PopupController(backend);
      await controller.start();
      await controller.search('p1');
      backend.sent.clear();

      await controller.savePage();

      expect(backend.sent, [
        {
          'type': 'save',
          'tab': {'id': 7, 'url': 'https://example.com/a', 'title': 'A'},
        },
        {'type': 'search', 'query': 'p1'},
      ]);
      expect(controller.state.notice, 'Saved.');
      expect(controller.state.query, 'p1');
      expect(controller.saving, isFalse);
    });

    test('GH101-AC3: a second click during a save sends nothing', () async {
      final backend = _SlowSave(tab: (id: 1, url: 'u', title: 't'));
      final controller = PopupController(backend);
      await controller.start();
      final first = controller.savePage();
      await pumpEventQueue();
      expect(controller.saving, isTrue);
      await controller.savePage();
      backend.gate.complete();
      await first;
      expect(types(backend).where((type) => type == 'save'), hasLength(1));
      expect(controller.saving, isFalse);
    });

    test('GH101-AC5: an old answer does not replace a newer list', () async {
      final backend = _SlowList()..states = many(12);
      final controller = PopupController(backend);
      final started = controller.start();
      await pumpEventQueue();
      await controller.search('p11');
      expect(controller.state.rows, hasLength(1));
      backend.gate.complete();
      await started;
      expect(controller.state.query, 'p11');
      expect(controller.state.rows, hasLength(1));
    });

    test('M3-AC4, GH77-AC38: each save outcome has its notice', () async {
      const notices = {
        'created': 'Saved.',
        'duplicate': 'Already saved.',
        'queued': 'Saved. It waits for the server.',
        'refused': "This page can't be saved.",
        'failed': 'Could not save this page.',
      };
      for (final entry in notices.entries) {
        final controller = PopupController(
          FakeBackend(
            tab: (id: 1, url: 'u', title: 't'),
            saveOutcome: entry.key,
          ),
        );
        await controller.start();
        await controller.savePage();
        expect(controller.state.notice, entry.value, reason: entry.key);
      }
      final full = PopupController(
        FakeBackend(tab: (id: 1, url: 'u', title: 't'), saveOutcome: 'failed')
          ..saveError = 'The account is full.',
      );
      await full.start();
      await full.savePage();
      expect(full.state.notice, 'The account is full.');
    });

    test('GH101-AC4: a popup opened as a page has no page to save', () async {
      final backend = FakeBackend()..states = [state('a')];
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.canSave, isFalse);
      await controller.savePage();
      expect(types(backend), ['list']);
      expect(controller.state.notice, isNull);
      expect(controller.state.rows, hasLength(1));
    });

    test(
      'M3-AC9: rows show the title, or the url when it is empty, and the host',
      () async {
        final backend = FakeBackend()
          ..states = [
            state('a'),
            LinkState.created(link('b').copyWith(title: '').markRead(later))
                .copyWith(readChangedAt: later),
          ];
        final controller = PopupController(backend);
        await controller.start();
        final rows = controller.state.rows;
        expect(rows[0].label, 'Page a');
        expect(rows[0].host, 'example.com');
        expect(rows[0].isRead, isFalse);
        expect(rows[1].label, 'https://example.com/b');
        expect(rows[1].isRead, isTrue);
      },
    );

    test('GH77-AC35: "More" adds the next page', () async {
      final backend = FakeBackend()..states = many(60);
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.state.rows, hasLength(50));
      expect(controller.state.hasMore, isTrue);

      await controller.more();
      expect(controller.state.rows, hasLength(60));
      expect(controller.state.hasMore, isFalse);
      expect(backend.sent.last, {'type': 'list', 'cursor': '50'});
      expect({for (final row in controller.state.rows) row.url}, hasLength(60));
    });

    test('GH77-AC36: a search shows the answer of the server', () async {
      final backend = FakeBackend()..states = many(12);
      final controller = PopupController(backend);
      await controller.start();

      await controller.search(' p1 ');
      expect(backend.sent.last, {'type': 'search', 'query': 'p1'});
      expect(controller.state.query, 'p1');
      expect(
        [for (final row in controller.state.rows) row.label],
        ['Page p11', 'Page p10'],
      );

      // An empty query shows the newest links again.
      await controller.search('');
      expect(backend.sent.last, {'type': 'list'});
      expect(controller.state.query, '');
      expect(controller.state.rows, hasLength(12));
    });

    test('GH103-AC2: an empty field shows the newest links again', () async {
      final backend = FakeBackend()..states = many(12);
      final controller = PopupController(backend);
      await controller.start();
      await controller.search('p1');
      await controller.typed('');
      expect(backend.sent.last, {'type': 'list'});
      expect(controller.state.query, '');
      expect(controller.state.rows, hasLength(12));

      // Also when the answer of the search did not come yet.
      final search = controller.search('p1');
      await controller.typed(' ');
      await search;
      expect(controller.state.query, '');
      expect(controller.state.rows, hasLength(12));
    });

    test('GH103-AC3: typing sends nothing', () async {
      final backend = FakeBackend()..states = many(12);
      final controller = PopupController(backend);
      await controller.start();
      backend.sent.clear();
      for (final text in ['p', 'p1', 'p', '']) {
        await controller.typed(text);
      }
      expect(backend.sent, isEmpty);
    });

    test(
      'M3-AC10, GH77-AC41: an action sends the state and loads the list',
      () async {
        final backend = FakeBackend()
          ..states = [state('a'), LinkState.created(link('b').markRead(later))];
        final controller = PopupController(backend);
        await controller.start();
        final a = controller.state.rows[0];
        final b = controller.state.rows[1];
        backend.sent.clear();

        await controller.open(a);
        expect(backend.opened, ['https://example.com/a']);

        await controller.toggleRead(a);
        await controller.toggleRead(b);
        await controller.archive(a);
        expect(types(backend), [
          'markRead',
          'list',
          'markUnread',
          'list',
          'archive',
          'list',
        ]);
        expect(stateFromJson(backend.sent[0]['state']), state('a'));
      },
    );

    test('GH77-AC41: the list after an action keeps the query', () async {
      final backend = FakeBackend()..states = many(12);
      final controller = PopupController(backend);
      await controller.start();
      await controller.search('p1');
      await controller.archive(controller.state.rows.first);
      expect(backend.sent.last, {'type': 'search', 'query': 'p1'});
    });

    test('M3-AC10: a worker error shows as the notice', () async {
      final backend = FakeBackend()
        ..states = [state('a')]
        ..changeError = 'The server did not answer. Try again later.';
      final controller = PopupController(backend);
      await controller.start();
      await controller.archive(controller.state.rows.single);
      expect(
        controller.state.notice,
        'The server did not answer. Try again later.',
      );
      expect(controller.state.rows, hasLength(1));
    });

    test(
      'M3-AC4: a worker that does not answer ends loading with a notice',
      () async {
        final backend = FakeBackend(tab: (id: 1, url: 'u', title: 't'))
          ..sendError = StateError('no worker');
        final controller = PopupController(backend);
        await controller.start();
        expect(controller.state.loading, isFalse);
        expect(controller.state.notice, 'The extension did not answer.');
        expect(controller.state.rows, isEmpty);

        // GH101-AC3: the button works again after a failure.
        await controller.savePage();
        expect(controller.state.notice, 'The extension did not answer.');
        expect(controller.saving, isFalse);
      },
    );

    test('an error of the list shows as the notice', () async {
      final backend = FakeBackend()..listError = 'Update Atode.';
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.state.notice, 'Update Atode.');
    });
  });

  group('GH-77 decision 34: the status line', () {
    Future<PopupState> stateOf(FakeBackend backend) async {
      final controller = PopupController(backend);
      await controller.start();
      return controller.state;
    }

    test('says nothing when the list came from the server', () async {
      final shown = await stateOf(FakeBackend()..states = [state('a')]);
      expect(shown.status, isNull);
      expect(shown.syncOff, isFalse);
    });

    test('says "Sync is off." with no server', () async {
      final shown = await stateOf(FakeBackend()..on = false);
      expect(shown.status, 'Sync is off.');
      expect(shown.syncOff, isTrue);
    });

    test('GH77-AC38: counts the saves that wait and shows them', () async {
      final one = await stateOf(FakeBackend()..waiting = [state('w')]);
      expect(one.status, '1 save waits for the server.');
      expect(one.rows.single.waiting, isTrue);
      expect(one.rows.single.url, 'https://example.com/w');

      final two = await stateOf(
        FakeBackend()
          ..on = false
          ..waiting = [state('w'), state('x')]
          ..states = [],
      );
      expect(two.status, 'Sync is off. 2 saves wait for the server.');
    });

    test('GH77-AC40: says that the links are the last ones shown', () async {
      final shown = await stateOf(
        FakeBackend()
          ..states = [state('a')]
          ..fromCache = true,
      );
      expect(
        shown.status,
        'The server did not answer. These are the last links shown.',
      );
      expect(shown.rows.single.waiting, isFalse);
      expect(shown.hasMore, isFalse);
    });
  });

  group('GH134 destinations', () {
    test('GH134-AC1: the popup starts in Saved links, and a change of the '
        'view asks the worker nothing', () async {
      final backend = FakeBackend();
      final controller = PopupController(backend);
      await controller.start();
      expect(controller.page, PopupPage.links);
      final sent = backend.sent.length;
      var changes = 0;
      controller
        ..onChange = (() => changes++)
        ..show(PopupPage.sessions);
      expect(controller.page, PopupPage.sessions);
      expect(changes, 1);
      expect(backend.sent, hasLength(sent));
    });

    test('GH134-AC1: Settings opens Options and keeps the view', () async {
      final backend = FakeBackend();
      final controller = PopupController(backend)..show(PopupPage.sessions);
      await controller.options();
      expect(backend.optionsOpened, 1);
      expect(controller.page, PopupPage.sessions);
    });

    test('GH134-AC2: a search shows Saved links, and an empty field does '
        'not', () async {
      final backend = FakeBackend()..states = [state('a'), state('b')];
      final controller = PopupController(backend);
      await controller.start();
      controller.show(PopupPage.sessions);
      await controller.search('Page a');
      expect(controller.page, PopupPage.links);
      expect(controller.state.rows, hasLength(1));

      controller.show(PopupPage.sessions);
      await controller.typed('');
      expect(controller.page, PopupPage.sessions);
      expect(controller.state.rows, hasLength(2));
    });

    test('a sign-out shows Saved links', () async {
      final controller = PopupController(FakeBackend());
      await controller.start();
      controller.show(PopupPage.sessions);
      await controller.signOut();
      expect(controller.page, PopupPage.links);
    });

    test('the count shows only for a complete list', () async {
      final backend = FakeBackend()..states = many(3);
      final controller = PopupController(backend);
      expect(controller.state.count, isNull);
      await controller.start();
      expect(controller.state.count, 3);
      backend.fromCache = true;
      await controller.refresh();
      expect(controller.state.count, isNull);
      backend
        ..fromCache = false
        ..states = many(51);
      await controller.refresh();
      expect(controller.state.count, isNull);
      backend.sendError = StateError('gone');
      await controller.refresh();
      expect(controller.state.count, isNull);
    });
  });
}
