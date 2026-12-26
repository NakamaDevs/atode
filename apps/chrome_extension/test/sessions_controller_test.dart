import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:test/test.dart';

final class FakeBackend implements PopupBackend {
  @override
  Future<PopupAccount> account() async => (signedIn: true, name: 'Ada');

  @override
  Future<void> openOptions() async {}

  final sent = <Map<String, Object?>>[];
  Map<String, Object?> reply = {};
  Object? error;

  @override
  Future<ToolbarTab?> toolbarTab() async => null;

  @override
  Future<int> windowId() async => 9;

  @override
  Future<void> openTab(String url) async {}

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    if (error != null) throw error!;
    return reply;
  }
}

void main() {
  late FakeBackend backend;
  late SessionsController controller;
  late int refreshed;

  setUp(() {
    backend = FakeBackend();
    refreshed = 0;
    controller = SessionsController(backend, onSaved: () => refreshed++);
  });

  Map<String, Object?> result({
    int saved = 0,
    int skipped = 0,
    int failed = 0,
    int closed = 0,
    String? error,
  }) => {
    'tag': 'session:A',
    'saved': saved,
    'skipped': skipped,
    'failed': failed,
    'closed': closed,
    'error': error,
  };

  test('GH109-AC1, AC2: sends the window and the name, and says what it '
      'saved', () async {
    backend.reply = result(saved: 3, skipped: 1);
    final done = controller.save(name: 'A');
    expect(controller.state.busy, isTrue);
    await done;
    expect(backend.sent.single, {
      'type': 'saveSession',
      'windowId': 9,
      'name': 'A',
    });
    expect(controller.state.busy, isFalse);
    expect(
      controller.state.notice,
      'Saved 3 tabs as "A". Skipped 1 tab that cannot be saved.',
    );
    expect(controller.state.name, '');
    expect(refreshed, 1);
  });

  test('GH109-AC13, AC14: "Open Atode" is always there, and "Open session" '
      'comes after a save', () async {
    await controller.openWeb();
    expect(backend.sent.single, {'type': 'openWeb'});
    expect(controller.state.savedTag, isNull);

    backend.reply = result(failed: 2, error: 'No.');
    await controller.save(name: '');
    expect(controller.state.savedTag, isNull);

    backend.reply = result(saved: 2);
    await controller.save(name: '');
    expect(controller.state.savedTag, 'session:A');
    await controller.openWeb(tag: controller.state.savedTag);
    expect(backend.sent.last, {'type': 'openWeb', 'tag': 'session:A'});
  });

  test('a second click does nothing while a save runs', () async {
    backend.reply = result(saved: 1);
    final first = controller.save(name: '');
    await controller.save(name: '');
    await first;
    expect(backend.sent, hasLength(1));
  });

  test('GH109-AC7: says what was not saved and why, and keeps the '
      'name', () async {
    backend.reply = result(
      saved: 1,
      failed: 2,
      closed: 1,
      error: 'The account is full.',
    );
    await controller.save(name: '');
    expect(
      controller.state.notice,
      'Saved 1 tab as "A". Closed 1 tab. 2 tabs are not saved and stay open. '
      'The account is full.',
    );
    expect(controller.state.name, 'A');
  });

  test('GH109-AC4: says when no tab can be saved', () async {
    backend.reply = result(skipped: 2);
    await controller.save(name: '');
    expect(
      controller.state.notice,
      'No tab was saved. Skipped 2 tabs that cannot be saved.',
    );
  });

  test('GH109-AC9: lists the sessions, and says when some can be '
      'missing', () async {
    expect(controller.state.sessions, isNull);
    backend.reply = {
      'sessions': [
        {'tag': 'session:A', 'count': 2},
      ],
      'complete': false,
      'error': null,
    };
    await controller.load();
    expect(controller.state.sessions!.single.name, 'A');
    expect(controller.state.sessions!.single.count, 2);
    expect(controller.state.notice, contains('Older sessions'));
  });

  test('GH110-AC11: a sign-out removes the sessions, also when their list '
      'arrives later', () async {
    backend.reply = {
      'sessions': [
        {'tag': 'session:A', 'count': 2},
      ],
      'complete': true,
      'error': null,
    };
    await controller.load();
    controller.clear();
    expect(controller.state.sessions, isNull);

    final late = controller.load();
    controller.clear();
    await late;
    expect(controller.state.sessions, isNull);
    expect(controller.state.busy, isFalse);
  });

  test('GH109-AC10: opens a session, and shows an error', () async {
    backend.reply = {'opened': 2, 'error': null};
    await controller.open((tag: 'session:A', name: 'A', count: 2));
    expect(backend.sent.single, {'type': 'openSession', 'tag': 'session:A'});
    expect(controller.state.notice, 'Opened 2 tabs.');

    backend.error = StateError('gone');
    await controller.open((tag: 'session:A', name: 'A', count: 2));
    expect(controller.state.notice, 'The extension did not answer.');
    expect(controller.state.busy, isFalse);
  });

  group('GH134-AC3: the view Sessions is open', () {
    const list = {
      'sessions': [
        {'tag': 'session:A', 'count': 2},
      ],
      'complete': true,
      'error': null,
    };
    late _TypeBackend worker;
    late bool shown;

    setUp(() {
      shown = true;
      worker = _TypeBackend({
        'saveSession': result(saved: 2, closed: 2),
        'sessions': list,
      });
      controller = SessionsController(worker, listShown: () => shown);
    });

    test('a save reads the list again and keeps its message', () async {
      await controller.save(name: 'A');
      expect(worker.types, ['saveSession', 'sessions']);
      expect(controller.state.sessions, hasLength(1));
      expect(controller.state.notice, 'Saved 2 tabs as "A". Closed 2 tabs.');
      expect(controller.state.savedTag, 'session:A');
      expect(controller.listComplete, isTrue);
    });

    test('a save in Saved links does not read the list', () async {
      shown = false;
      await controller.save(name: 'A');
      expect(worker.types, ['saveSession']);
    });

    test('Sessions selected during a save reads the list after it', () async {
      shown = false;
      final saved = controller.save(name: 'A');
      shown = true;
      await controller.load();
      await saved;
      expect(worker.types, ['saveSession', 'sessions']);
      expect(controller.state.sessions, hasLength(1));
    });

    test('a failed read does not repeat by itself', () async {
      worker.replies['sessions'] = {'error': 'The server did not answer.'};
      await controller.load();
      expect(worker.types, ['sessions']);
      expect(controller.state.sessions, isNull);
      expect(controller.state.notice, 'The server did not answer.');
      expect(controller.listComplete, isFalse);
    });

    test('a read of the list keeps the typed session name', () async {
      controller.typed('Taxes');
      await controller.load();
      expect(controller.state.name, 'Taxes');
    });
  });
}

/// Answers each message by its type.
final class _TypeBackend extends FakeBackend {
  _TypeBackend(this.replies);

  final Map<String, Map<String, Object?>> replies;

  List<Object?> get types => [for (final message in sent) message['type']];

  @override
  Future<Map<String, Object?>> send(Map<String, Object?> message) async {
    sent.add(message);
    return replies[message['type']]!;
  }
}
