import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

const token = 'a-token-that-has-thirty-two-char';
final noon = DateTime.utc(2026, 12, 7, 12);

Link link_(int i) => link('batch/$i');

Link link(String path, {DateTime? savedAt}) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: savedAt ?? noon,
  source: LinkSource.chromeExtension,
);

/// A server in memory with a change feed, like the M11 server. Its cursor
/// is the count of changes it has recorded.
final class FakeServer implements SyncBackend {
  /// One state for each key, in change order, with its feed position.
  final _feed = <String, (int, LinkState)>{};
  var _seq = 0;
  final pushes = <List<String>>[];
  var pulls = 0;
  Object? error;
  Completer<void>? gate;

  /// The most live links the server keeps, like the GH-40 server. A push
  /// that adds links past it throws and stores nothing.
  int? maxLinks;

  /// Refuses any cursor, like a server whose database was reset (M4-AC11).
  var refuseCursors = false;

  /// The most states of one change page, or null for one page (GH76-AC9).
  int? pageSize;

  /// The pull call, counted from 0, that throws (GH76-AC9).
  int? failPullAt;

  /// The cursor of each pull call, in order (GH76-AC9).
  final pulledFrom = <String?>[];

  /// The live links, in change order.
  List<Link> get links => [
    for (final (_, state) in _ordered())
      if (!state.isDeleted) state.link,
  ];

  /// The state the server holds for [key], or null.
  LinkState? stateOf(String key) => _feed[key]?.$2;

  /// Another client saves [link].
  void add(Link link) => _put(LinkState.created(link));

  /// Another client sends [state] with update.
  void put(LinkState state) => _merge(state);

  /// The database is reset: every link and position is gone.
  void clear() {
    _feed.clear();
    _seq = 0;
  }

  List<(int, LinkState)> _ordered() =>
      _feed.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));

  void _put(LinkState state) => _feed[state.key] = (++_seq, state);

  LinkState _merge(LinkState incoming) {
    final stored = _feed[incoming.key]?.$2;
    final merged = stored == null
        ? incoming
        : mergeLinkStates(stored, incoming);
    if (merged != stored) _put(merged);
    return merged;
  }

  @override
  Future<void> push(Iterable<Link> batch) =>
      throw StateError('The M11 extension pushes states.');

  @override
  Future<SyncPage> pull(String? cursor) =>
      throw StateError('The M11 extension pulls changes.');

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) async {
    await gate?.future;
    if (error != null) throw error!;
    pushes.add([for (final s in states) s.key]);
    final limit = maxLinks;
    if (limit != null) {
      final before = links.length;
      final saved = Map.of(_feed);
      final savedSeq = _seq;
      for (final s in states) {
        _merge(s);
      }
      final after = links.length;
      _feed
        ..clear()
        ..addAll(saved);
      _seq = savedSeq;
      if (after > before && after > limit) {
        throw LinkQuotaExceeded(
          message: 'A server message that the extension must not show.',
          limit: limit,
          liveLinks: before,
        );
      }
    }
    return [for (final s in states) _merge(s)];
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    if (error != null) throw error!;
    if (refuseCursors && cursor != null) {
      throw InvalidListRequest(message: 'Unknown cursor.');
    }
    final call = pulledFrom.length;
    pulledFrom.add(cursor);
    if (call == failPullAt) throw StateError('The page failed.');
    pulls++;
    final from = cursor == null ? 0 : int.parse(cursor);
    final after = [
      for (final entry in _ordered())
        if (entry.$1 > from) entry,
    ];
    final size = pageSize;
    if (size == null || after.length <= size) {
      return StatePage(
        states: [for (final (_, state) in after) state],
        cursor: '$_seq',
        hasMore: false,
      );
    }
    final page = after.take(size).toList();
    return StatePage(
      states: [for (final (_, state) in page) state],
      cursor: '${page.last.$1}',
      hasMore: true,
    );
  }
}

/// Timers that fire only when a test says so (GH38-AC10).
final class FakeTimers {
  final all = <FakeTimer>[];

  Timer call(Duration duration, void Function() callback) {
    final timer = FakeTimer(duration, callback);
    all.add(timer);
    return timer;
  }

  List<FakeTimer> get active => [
    for (final t in all)
      if (t.isActive) t,
  ];
}

final class FakeTimer implements Timer {
  FakeTimer(this.duration, this._callback);

  final Duration duration;
  final void Function() _callback;
  var _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;
}

/// The server's `link` endpoint, with no network: it counts the calls and
/// the size of each, merges updates like the server, and has no changes to
/// pull (GH38-AC3, GH38-AC4).
final class CountingLink extends EndpointLink {
  CountingLink(super.caller);

  final updates = <List<LinkStateData>>[];
  var changeCalls = 0;

  /// URLs that the server refuses, as a newer atode_core could: a call that
  /// holds one throws [InvalidUpdateRequest] and stores nothing (GH38-AC12).
  final refuse = <String>{};

  /// The states of the calls that the server stored.
  final stored = <LinkStateData>[];

  /// Thrown by call number [failAt], counted from 0 (GH38-AC14).
  int? failAt;
  Object? failure;

  /// Runs at the start of each `update` call, as a user change could.
  Future<void> Function()? during;

  /// The states that `changes` sends, once.
  final feed = <LinkStateData>[];

  @override
  Future<List<LinkStateData>> update(List<LinkStateData> states) async {
    final call = updates.length;
    updates.add(states);
    await during?.call();
    if (call == failAt) throw failure!;
    if (states.any((s) => refuse.contains(s.link.url))) {
      throw InvalidUpdateRequest(message: 'A state is not valid.');
    }
    stored.addAll(states);
    return states;
  }

  @override
  Future<ChangePage> changes(
    String? cursor,
    int limit, {
    String? build,
    List<String>? omit,
  }) async {
    changeCalls++;
    final states = [...feed];
    feed.clear();
    return ChangePage(states: states, cursor: cursor ?? '0', hasMore: false);
  }
}

/// A random source that always gives [value] (GH38-AC8).
final class FixedRandom implements Random {
  FixedRandom(this.value);

  double value;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => (value * max).floor();

  @override
  bool nextBool() => value >= 0.5;
}

void main() {
  late FakeStorageArea area;
  late InMemoryLinkStore store;
  late FakeServer server;
  late LinkSyncer syncer;
  late int opened;
  late int closed;

  Future<SyncState> state() => SyncStateStore(area).read();

  Future<void> configure([String url = 'http://localhost:8190']) =>
      StorageAreaSyncSettings(area)
          .write(SyncSettings.parse(serverUrl: url, token: token));

  setUp(() {
    area = FakeStorageArea();
    store = InMemoryLinkStore();
    server = FakeServer();
    opened = 0;
    closed = 0;
    syncer = LinkSyncer(
      store: store,
      settings: StorageAreaSyncSettings(area),
      state: SyncStateStore(area),
      open: (settings) {
        opened++;
        return (backend: server, close: () => closed++);
      },
      clock: () => noon,
      syncDelay: Duration.zero,
    );
  });

  group('M5-AC3: a sync run', () {
    test('pushes, pulls into the store, and keeps the cursor', () async {
      await configure();
      await store.save(link('local'));
      final remote = link('remote');
      server.add(remote);

      await syncer.requestSync();

      expect(server.links.map((l) => l.url), [remote.url, link('local').url]);
      expect(await store.find(remote.normalizedUrl), isNotNull);
      final s = await state();
      expect(s.cursor, '2');
      expect(s.pending, isEmpty);
      expect(s.syncedAt, noon);
      expect(s.error, isNull);
      expect(opened, closed);
    });
  });

  group('M5-AC4: links to push', () {
    test('a created link joins them and a push removes it', () async {
      await configure();
      await syncer.requestSync();
      server.pushes.clear();
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      expect(server.pushes, [
        [a.normalizedUrl],
      ]);
      expect((await state()).pending, isEmpty);
    });

    test('GH111-AC6: a save with no server changes no field of a link that '
        'the server has', () async {
      await configure();
      final first = link('a');
      final changed = first.savedAt.add(const Duration(minutes: 1));
      final full = LinkState(
        link: first
            .copyWith(
              tags: ['dart', 'session:work'],
              favorite: true,
              customAttributes: const {
                'atode': {'note': 'n'},
              },
            )
            .markRead(changed)
            .archive(changed),
        readChangedAt: changed,
        archivedChangedAt: changed,
        tagsChangedAt: changed,
        favoriteChangedAt: changed,
        attributesChangedAt: changed,
      );
      server.put(full);
      // This client never saw the link of the server.
      server.error = StateError('offline');
      await store.save(
        first.copyWith(savedAt: changed.add(const Duration(hours: 1))),
      );
      await syncer.linkCreated(first.normalizedUrl);
      expect((await state()).pending, [first.normalizedUrl]);

      server.error = null;
      await syncer.requestSync();
      expect((await state()).pending, isEmpty);
      expect(server.stateOf(full.key), full);
      expect(await store.find(full.key), full.link);
    });

    test('a key whose link was deleted is dropped, not sent', () async {
      await configure();
      await syncer.requestSync();
      server.pushes.clear();
      server.error = StateError('offline');
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      expect((await state()).pending, [a.normalizedUrl]);
      await store.delete(a.normalizedUrl);
      server.error = null;
      await syncer.requestSync();
      expect(server.pushes.expand((p) => p), isEmpty);
      expect((await state()).pending, isEmpty);
    });

    test('a new server URL resets the cursor and marks every link', () async {
      await configure();
      await store.save(link('a'));
      await store.update(link('a').archive(noon));
      await store.save(link('b'));
      await syncer.requestSync();
      expect((await state()).cursor, isNotNull);

      server = FakeServer();
      await configure('http://other.example');
      await syncer.settingsChanged(await StorageAreaSyncSettings(area).read());
      expect(server.links.map((l) => l.url).toSet(), {
        link('a').url,
        link('b').url,
      });
      final s = await state();
      expect(s.serverUrl, 'http://other.example/');
      expect(s.cursor, '2');
    });
  });

  group('M5-AC5: no server, failures, and the token', () {
    test('with no settings nothing is opened', () async {
      await store.save(link('a'));
      await syncer.linkCreated(link('a').normalizedUrl);
      expect(opened, 0);
      expect((await syncer.view()).on, isFalse);
    });

    test('a failure keeps the links to push and the cursor', () async {
      await configure();
      await syncer.requestSync();
      final cursor = (await state()).cursor;
      server.error = StateError('offline');
      await store.save(link('a'));
      await syncer.linkCreated(link('a').normalizedUrl);
      var s = await state();
      expect(s.pending, [link('a').normalizedUrl]);
      expect(s.cursor, cursor);
      expect(s.error, 'could not reach the server');
      expect(opened, closed);

      server.error = ServerpodClientUnknownHttpException('Unauthorized', 401);
      await syncer.requestSync();
      expect((await state()).error, 'the server refused the token');

      server.error = null;
      await syncer.requestSync();
      s = await state();
      expect(s.pending, isEmpty);
      expect(s.error, isNull);
      expect(server.links.map((l) => l.url), contains(link('a').url));
    });

    test('the sync state never holds the token', () async {
      await configure();
      server.error = ServerpodClientUnknownHttpException('bad $token', 500);
      await syncer.requestSync();
      expect(
        jsonEncode(await area.get(SyncStateStore.key)),
        isNot(contains(token)),
      );
    });
  });

  group('M5-AC6: one run at a time', () {
    test('requests during a run start exactly one more run', () async {
      await configure();
      server.gate = Completer<void>();
      await store.save(link('a'));
      final first = syncer.requestSync();
      await Future<void>.delayed(Duration.zero);
      final second = syncer.requestSync();
      final third = syncer.requestSync();
      await store.save(link('b'));
      final created = syncer.linkCreated(link('b').normalizedUrl);
      server.gate!.complete();
      await Future.wait([first, second, third, created]);
      expect(server.pulls, 2);
      expect(server.links.map((l) => l.url).toSet(), {
        link('a').url,
        link('b').url,
      });
      expect((await state()).pending, isEmpty);
    });
  });

  group('M5-AC7: the view for the popup', () {
    test('says off, synced, or failed', () async {
      expect((await syncer.view()).on, isFalse);
      await configure();
      await syncer.requestSync();
      var view = await syncer.view();
      expect(view.on, isTrue);
      expect(view.syncedAt, noon);
      expect(view.error, isNull);
      server.error = StateError('offline');
      await syncer.requestSync();
      view = await syncer.view();
      expect(view.error, 'could not reach the server');
    });
  });

  group('M5-AC4: a server change during a run', () {
    test('keeps every link for the new server', () async {
      final servers = {
        'http://a.example/': FakeServer(),
        'http://b.example/': FakeServer(),
      };
      final switching = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) =>
            (backend: servers[settings.serverUrl]!, close: () {}),
        clock: () => noon,
      );
      await configure('http://a.example');
      await store.save(link('a'));
      await store.save(link('b'));
      servers['http://a.example/']!.gate = Completer<void>();
      final run = switching.requestSync();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      await configure('http://b.example');
      final changed = switching.settingsChanged(
        await StorageAreaSyncSettings(area).read(),
      );
      servers['http://a.example/']!
        ..add(link('only-on-a'))
        ..gate!.complete();
      await Future.wait([run, changed]);

      expect(servers['http://b.example/']!.links.map((l) => l.url).toSet(), {
        link('a').url,
        link('b').url,
      });
      final s = await state();
      expect(s.serverUrl, 'http://b.example/');
      expect(s.error, isNull);
      expect(s.pending, isEmpty);
    });
  });

  group('M5-AC5: recovery', () {
    test('a cursor the server refuses starts the pull over', () async {
      await configure();
      server.add(link('remote'));
      await syncer.requestSync();
      expect((await state()).cursor, '1');

      server
        ..clear()
        ..add(link('after-reset'))
        ..refuseCursors = true;
      await syncer.requestSync();
      final s = await state();
      expect(s.error, isNull);
      expect(s.cursor, '1', reason: 'the pull started over from no cursor');
      expect(await store.find(link('after-reset').normalizedUrl), isNotNull);
    });

    test('turning sync off clears the sync state', () async {
      await configure();
      await store.save(link('a'));
      await syncer.requestSync();
      server.clear();

      await StorageAreaSyncSettings(area).clear();
      await syncer.settingsChanged(null);
      expect(await area.get(SyncStateStore.key), isNull);

      await configure();
      await syncer.settingsChanged(await StorageAreaSyncSettings(area).read());
      expect(server.links.map((l) => l.url), [link('a').url]);
    });
  });

  DateTime at(int hours) => noon.add(Duration(hours: hours));

  group('M11-AC15: local changes', () {
    test('join the changes with their time, and a sync sends them', () async {
      await configure();
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      final read = a.markRead(at(1));
      await store.update(read);
      await syncer.linkChanged(a, read, at(1));
      final stored = server.stateOf(a.normalizedUrl)!;
      expect(stored.link.readAt, at(1));
      expect(stored.readChangedAt, at(1));
      expect(stored.archivedChangedAt, noon);
      expect((await state()).changes, isEmpty);
    });

    test(
      'keep the later change of a field, and a delete replaces them',
      () async {
        await configure();
        final a = link('a');
        await store.save(a);
        await syncer.requestSync();
        server.error = StateError('offline');
        await syncer.linkChanged(a, a.markRead(at(1)), at(1));
        await syncer.linkChanged(a.markRead(at(1)), a, at(2));
        await syncer.linkChanged(a, a.archive(at(3)), at(3));
        var change = (await state()).changes[a.normalizedUrl]!;
        expect(change.readChangedAt, at(2));
        expect(change.archivedChangedAt, at(3));
        expect(change.deletedAt, isNull);

        await store.delete(a.normalizedUrl);
        await syncer.linkDeleted(a, at(4));
        change = (await state()).changes[a.normalizedUrl]!;
        expect(change.deletedAt, at(4));
        expect(change.readChangedAt, isNull);
        expect(change.link, a);
        expect((await state()).pending, isNot(contains(a.normalizedUrl)));

        server.error = null;
        await syncer.requestSync();
        expect(server.stateOf(a.normalizedUrl)!.deletedAt, at(4));
        expect((await state()).changes, isEmpty);
      },
    );
  });

  group('M11-AC16: a sync run with changes', () {
    test('sends one state for each key and applies the merged state', () async {
      await configure();
      final a = link('a');
      final b = link('b');
      await store.save(a);
      await store.save(b);
      await syncer.requestSync();
      server.pushes.clear();
      // Another client made a a favorite after our read.
      server.put(
        LinkState.created(
          a,
        ).copyWith(link: a.copyWith(favorite: true), favoriteChangedAt: at(2)),
      );
      server.error = StateError('offline');
      await store.update(a.markRead(at(1)));
      await syncer.linkChanged(a, a.markRead(at(1)), at(1));
      await store.delete(b.normalizedUrl);
      await syncer.linkDeleted(b, at(1));
      server.error = null;

      await syncer.requestSync();
      // The delete goes first (GH40-AC17).
      expect(server.pushes, [
        [b.normalizedUrl, a.normalizedUrl],
      ]);
      final local = (await store.find(a.normalizedUrl))!;
      expect(local.readAt, at(1));
      expect(local.favorite, isTrue);
      expect(server.stateOf(b.normalizedUrl)!.isDeleted, isTrue);
      final s = await state();
      expect(s.changes, isEmpty);
      expect(s.pending, isEmpty);
    });
  });

  group('M11-AC17: a pulled state', () {
    setUp(() async {
      await configure();
      await syncer.requestSync();
    });

    test('a tombstone deletes the local link', () async {
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      server.put(LinkState.created(a).copyWith(deletedAt: at(1)));
      await syncer.requestSync();
      expect(await store.find(a.normalizedUrl), isNull);
    });

    test('a tombstone keeps a link saved again after the delete', () async {
      final old = link('a');
      server
        ..add(old)
        ..put(LinkState.created(old).copyWith(deletedAt: at(1)));
      final again = link('a', savedAt: at(2));
      await store.save(again);
      await syncer.linkCreated(again.normalizedUrl);
      expect(await store.find(again.normalizedUrl), again);
      expect(server.stateOf(again.normalizedUrl)!.isDeleted, isFalse);
    });

    test(
      'a live state updates the fields, and creates a missing link',
      () async {
        final a = link('a');
        server.put(
          LinkState.created(a).copyWith(
            link: a.markRead(at(1)).copyWith(tags: ['x'], favorite: true),
            readChangedAt: at(1),
            tagsChangedAt: at(1),
            favoriteChangedAt: at(1),
          ),
        );
        await syncer.requestSync();
        final local = (await store.find(a.normalizedUrl))!;
        expect(local.readAt, at(1));
        expect(local.tags, ['x']);
        expect(local.favorite, isTrue);
      },
    );

    test(
      'a field with a later unsent local change keeps the local value',
      () async {
        final a = link('a');
        await store.save(a);
        await syncer.linkCreated(a.normalizedUrl);
        server.error = StateError('offline');
        await store.update(a.archive(at(3)));
        await syncer.linkChanged(a, a.archive(at(3)), at(3));
        server
          ..error = null
          ..put(
            LinkState.created(a).copyWith(
              link: a.markRead(at(2)),
              readChangedAt: at(2),
              archivedChangedAt: at(2),
            ),
          );
        await syncer.requestSync();
        final local = (await store.find(a.normalizedUrl))!;
        expect(local.readAt, at(2));
        expect(local.archivedAt, at(3));
        expect(server.stateOf(a.normalizedUrl)!.link.archivedAt, at(3));
      },
    );

    test('replaces a local link with no unsent change (replaces M5-AC3 '
        '"unchanged")', () async {
      final local = link('a');
      await store.save(local);
      await syncer.linkCreated(local.normalizedUrl);
      final first = link('a', savedAt: DateTime.utc(2020));
      server
        ..clear()
        ..add(first);
      await SyncStateStore(area)
          .write((await state()).copyWith(clearCursor: true));
      await syncer.requestSync();
      expect(await store.find(local.normalizedUrl), first);
    });
  });

  group('M11-AC17: unsent local work', () {
    setUp(() async {
      await configure();
      await syncer.requestSync();
    });

    test('a link saved again after an unsent delete stays', () async {
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      server.error = StateError('offline');
      await store.delete(a.normalizedUrl);
      await syncer.linkDeleted(a, at(1));
      final again = link('a', savedAt: at(2));
      await store.save(again);
      await syncer.linkCreated(again.normalizedUrl);
      expect((await state()).changes, isEmpty);
      server.error = null;
      await syncer.requestSync();
      expect(await store.find(a.normalizedUrl), isNotNull);
      expect(server.stateOf(a.normalizedUrl)!.isDeleted, isFalse);
    });

    test('applying a state waits for the shared store lock', () async {
      final lock = SerialLock();
      final locked = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => noon,
        storeLock: lock,
      );
      final release = Completer<void>();
      unawaited(lock.run(() => release.future));
      final b = link('b');
      server.add(b);
      final run = locked.requestSync();
      await pumpEventQueue();
      expect(await store.find(b.normalizedUrl), isNull);
      release.complete();
      await run;
      expect(await store.find(b.normalizedUrl), b);
    });
  });

  group('M11-AC18: an upgrade from a sync state before M11', () {
    test('pushes every local link once, so local fields are kept', () async {
      await configure();
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      // The state as 0.3.0 left it: no changes, and a local read that
      // 0.3.0 did not send.
      final old = Map<String, Object?>.from(
        (await area.get(SyncStateStore.key))! as Map,
      )..remove('changes');
      await area.set(SyncStateStore.key, old);
      await store.update(a.markRead(at(1)));
      server.put(
        LinkState.created(
          a,
        ).copyWith(link: a.copyWith(favorite: true), favoriteChangedAt: at(2)),
      );
      await syncer.requestSync();
      final local = (await store.find(a.normalizedUrl))!;
      expect(local.readAt, at(1));
      expect(local.favorite, isTrue);
      expect(server.stateOf(a.normalizedUrl)!.link.readAt, at(1));
      expect(server.pushes.last, [a.normalizedUrl]);
    });
  });

  group('M11-AC18: a reset', () {
    test('pushes every local link as a state, so a delete stays', () async {
      final a = link('a');
      await store.save(a);
      await store.save(link('b'));
      server
        ..add(a)
        ..put(LinkState.created(a).copyWith(deletedAt: at(1)));
      await configure();
      await syncer.settingsChanged(await StorageAreaSyncSettings(area).read());
      expect(server.stateOf(a.normalizedUrl)!.isDeleted, isTrue);
      expect(await store.find(a.normalizedUrl), isNull);
      expect(await store.find(link('b').normalizedUrl), isNotNull);
      expect(server.links, [link('b')]);
    });
  });

  group('GH40-AC16: a full account', () {
    test('GH40-AC16: describeSyncError names the limit, not the server '
        'message', () {
      expect(
        describeSyncError(
          LinkQuotaExceeded(message: 'secret', limit: 250000, liveLinks: 9),
        ),
        'the account is full. The server keeps at most 250,000 links. '
        'Delete links to make room',
      );
      expect(
        describeSyncError(
          LinkQuotaExceeded(message: 'secret', limit: 3, liveLinks: 3),
        ),
        'the account is full. The server keeps at most 3 links. '
        'Delete links to make room',
      );
      expect(
        describeSyncError(
          LinkQuotaExceeded(message: 'secret', limit: 1234567, liveLinks: 3),
        ),
        contains('1,234,567 links'),
      );
    });

    test('GH40-AC16: the sync keeps the queue and the local links, and the '
        'status says the account is full', () async {
      await configure();
      server.maxLinks = 2;
      for (final path in ['a', 'b']) {
        await store.save(link(path));
        await syncer.linkCreated(link(path).normalizedUrl);
      }
      expect((await state()).error, isNull);
      final cursor = (await state()).cursor;

      await store.save(link('c'));
      await syncer.linkCreated(link('c').normalizedUrl);
      // A change of a stored link waits in the same queue.
      await store.update(link('a').markRead(at(1)));
      await syncer.linkChanged(link('a'), link('a').markRead(at(1)), at(1));

      final s = await state();
      expect(s.pending, [link('c').normalizedUrl]);
      expect(s.changes.keys, [link('a').normalizedUrl]);
      expect(s.cursor, cursor);
      expect(
        s.error,
        'the account is full. The server keeps at most 2 links. '
        'Delete links to make room',
      );
      expect(area.values.values.join(), isNot(contains('must not show')));
      expect(await store.list(includeArchived: true), hasLength(3));
      expect(server.links, hasLength(2));
      expect(opened, closed);
    });
  });

  group('GH40-AC17: the order of a push', () {
    test('GH40-AC17: every tombstone comes before every live state', () async {
      await configure();
      final old = [
        for (final path in ['a', 'b', 'c']) link(path),
      ];
      for (final l in old) {
        await store.save(l);
        await syncer.linkCreated(l.normalizedUrl);
      }
      server.pushes.clear();
      server.error = StateError('offline');
      // Saves, a change, and deletes, mixed.
      await store.save(link('n1'));
      await syncer.linkCreated(link('n1').normalizedUrl);
      await store.delete(old[0].normalizedUrl);
      await syncer.linkDeleted(old[0], at(1));
      await store.update(old[1].markRead(at(1)));
      await syncer.linkChanged(old[1], old[1].markRead(at(1)), at(1));
      await store.save(link('n2'));
      await syncer.linkCreated(link('n2').normalizedUrl);
      await store.delete(old[2].normalizedUrl);
      await syncer.linkDeleted(old[2], at(1));
      server.pushes.clear();
      server.error = null;

      await syncer.requestSync();
      final sent = server.pushes.single;
      expect(sent, hasLength(5));
      expect(
        sent.take(2),
        unorderedEquals([old[0].normalizedUrl, old[2].normalizedUrl]),
      );
      // The live states keep their queue order.
      expect(sent.skip(2), [
        link('n1').normalizedUrl,
        link('n2').normalizedUrl,
        old[1].normalizedUrl,
      ]);
    });
  });

  group('GH40-AC18: room after a delete', () {
    test('GH40-AC18: the deletes and the queued links reach the server, '
        'and the error goes', () async {
      await configure();
      server.maxLinks = 2;
      for (final path in ['a', 'b', 'c']) {
        await store.save(link(path));
        await syncer.linkCreated(link(path).normalizedUrl);
      }
      expect((await state()).error, startsWith('the account is full'));
      expect(server.links.map((l) => l.url), [link('a').url, link('b').url]);

      await store.delete(link('a').normalizedUrl);
      await syncer.linkDeleted(link('a'), at(1));

      final s = await state();
      expect(s.error, isNull);
      expect(s.pending, isEmpty);
      expect(s.changes, isEmpty);
      expect(
        server.links.map((l) => l.url),
        unorderedEquals([link('b').url, link('c').url]),
      );
      expect(server.stateOf(link('a').normalizedUrl)!.isDeleted, isTrue);
    });
  });

  group('GH38-AC10: a debounce before a sync', () {
    late FakeTimers timers;
    late DateTime now;
    late LinkSyncer debounced;

    setUp(() async {
      timers = FakeTimers();
      now = noon;
      debounced = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => now,
        timer: timers.call,
      );
      await configure();
    });

    Future<void> created(String path) async {
      await store.save(link(path));
      unawaited(debounced.linkCreated(link(path).normalizedUrl));
      await pumpEventQueue();
    }

    test('three saves within 2 seconds make one sync', () async {
      final done = <String>[];
      for (final (path, seconds) in [('a', 0), ('b', 1), ('c', 1500)]) {
        now = noon.add(
          seconds < 100
              ? Duration(seconds: seconds)
              : Duration(milliseconds: seconds),
        );
        await store.save(link(path));
        unawaited(
          debounced
              .linkCreated(link(path).normalizedUrl)
              .then((_) => done.add(path)),
        );
        await pumpEventQueue();
      }
      expect(timers.active, hasLength(1));
      expect(timers.active.single.duration, const Duration(seconds: 2));
      expect(server.pulls, 0);

      timers.active.single.fire();
      await pumpEventQueue();
      expect(server.pulls, 1);
      expect(server.pushes, hasLength(1));
      expect(server.pushes.single.toSet(), {
        for (final p in ['a', 'b', 'c']) link(p).normalizedUrl,
      });
      expect(done.toSet(), {'a', 'b', 'c'});
    });

    test('a sync starts at most 10 seconds after the first save', () async {
      for (var i = 0; i < 6; i++) {
        now = noon.add(Duration(milliseconds: 1900 * i));
        await created('p$i');
      }
      // 6 saves 1.9 s apart: the last one is at 9.5 s.
      expect(timers.active.single.duration, const Duration(milliseconds: 500));
      timers.active.single.fire();
      await pumpEventQueue();
      expect(server.pulls, 1);
    });

    test('a popup change waits like a save', () async {
      final a = link('a');
      await store.save(a);
      final read = a.markRead(noon);
      await store.update(read);
      await debounced.recordChange(a, read, noon);
      await pumpEventQueue();
      expect(server.pulls, 0);
      expect(timers.active, hasLength(1));
      timers.active.single.fire();
      await pumpEventQueue();
      expect(server.stateOf(a.normalizedUrl)!.link.readAt, noon);
    });

    test('a direct request syncs at once and covers waiting saves', () async {
      var done = false;
      await store.save(link('a'));
      unawaited(
        debounced.linkCreated(link('a').normalizedUrl).then((_) => done = true),
      );
      await pumpEventQueue();
      expect(server.pulls, 0);

      await debounced.requestSync();
      await pumpEventQueue();
      expect(server.pulls, 1);
      expect(server.links, [link('a')]);
      expect(done, isTrue);
      expect(timers.active, isEmpty);
    });
  });

  group('GH38-AC7 and AC8: a 429 backs off', () {
    late FakeTimers timers;
    late DateTime now;
    late FixedRandom random;
    late List<Duration> alarms;
    late LinkSyncer backoff;

    setUp(() async {
      timers = FakeTimers();
      now = noon;
      random = FixedRandom(0.5);
      alarms = [];
      backoff = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => now,
        timer: timers.call,
        random: random,
        retryAlarm: alarms.add,
      );
      await configure();
    });

    final tooMany = ServerpodClientUnknownHttpException(
      'Too Many Requests',
      429,
    );

    test('GH38-AC7: a 429 stops the sync, keeps the queue, and says when it '
        'tries again', () async {
      await store.save(link('a'));
      server.error = tooMany;
      await backoff.requestSync();

      final s = await state();
      expect(s.pending, [link('a').normalizedUrl]);
      expect(s.error, isNull);
      expect(s.retryAt, noon.add(const Duration(seconds: 1)));
      expect((await backoff.view()).retryAt, s.retryAt);
      expect(timers.active.single.duration, const Duration(seconds: 1));

      server.error = null;
      now = s.retryAt!;
      timers.active.single.fire();
      await pumpEventQueue();
      final after = await state();
      expect(after.pending, isEmpty);
      expect(after.retryAt, isNull);
      expect(server.links, [link('a')]);
    });

    test('GH38-AC8: attempt n waits up to min(300 s, 2 s x 2^n), and a wait '
        'over 25 s uses an alarm', () async {
      random.value = 1;
      server.error = tooMany;
      final waits = <int>[];
      for (var n = 0; n < 9; n++) {
        await backoff.requestSync();
        final retryAt = (await state()).retryAt!;
        waits.add(retryAt.difference(now).inSeconds);
        now = retryAt;
      }
      expect(waits, [2, 4, 8, 16, 32, 64, 128, 256, 300]);
      expect([for (final t in timers.all) t.duration.inSeconds], [2, 4, 8, 16]);
      expect([for (final a in alarms) a.inSeconds], [32, 64, 128, 256, 300]);
    });

    test('GH38-AC8: the wait is random from 0 to the limit', () async {
      random.value = 0.25;
      server.error = tooMany;
      await backoff.requestSync();
      expect(
        (await state()).retryAt,
        noon.add(const Duration(milliseconds: 500)),
      );
    });

    test('GH38-AC8: a good sync resets the attempts', () async {
      random.value = 1;
      server.error = tooMany;
      for (var n = 0; n < 3; n++) {
        await backoff.requestSync();
        now = (await state()).retryAt!;
      }
      server.error = null;
      await backoff.requestSync();
      expect((await state()).retryAt, isNull);
      server.error = tooMany;
      await backoff.requestSync();
      expect((await state()).retryAt, now.add(const Duration(seconds: 2)));
    });

    test('GH38-AC8: a request before the next try does not call the server, '
        'and keeps the retry', () async {
      server.error = tooMany;
      await backoff.requestSync();
      final pulls = server.pulls;
      final pushes = server.pushes.length;
      server.error = null;
      await store.save(link('b'));
      await backoff.requestSync();
      expect(server.pulls, pulls);
      expect(server.pushes, hasLength(pushes));
      expect(timers.active, hasLength(1));
      expect(timers.active.single.duration, const Duration(seconds: 1));
    });

    test('GH38-AC7: another failure after a 429 shows that failure, not a '
        'wait', () async {
      random.value = 1;
      server.error = tooMany;
      await backoff.requestSync();
      now = (await state()).retryAt!;
      server.error = const ServerpodClientNetworkException('down');
      await backoff.requestSync();
      final s = await state();
      expect(s.retryAt, isNull);
      expect(s.retries, 0);
      expect(s.error, 'could not reach the server');
      // The extension's popup shows this view as "Sync failed: could not
      // reach the server." (popup_controller_test.dart).
      final view = await backoff.view();
      expect(view.on, isTrue);
      expect(view.error, 'could not reach the server');
      expect(view.retryAt, isNull);
    });

    test('GH38-AC8: a stored retry time more than 5 minutes ahead does not '
        'block the sync', () async {
      await backoff.requestSync();
      final synced = await state();
      expect(synced.serverUrl, isNotNull);
      await store.save(link('a'));
      await SyncStateStore(area).write(
        synced.copyWith(
          pending: [link('a').normalizedUrl],
          retryAt: noon.add(const Duration(days: 1)),
          retries: 3,
        ),
      );
      await backoff.requestSync();
      expect(server.links, [link('a')]);
      expect((await state()).retryAt, isNull);
    });

    test('GH38-AC7: a restarted worker plans the retry again', () async {
      server.error = tooMany;
      await backoff.requestSync();
      final retryAt = (await state()).retryAt!;
      final pulls = server.pulls;

      // A new worker: its timers and syncer are new, the storage stays.
      final newTimers = FakeTimers();
      final newAlarms = <Duration>[];
      final restarted = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => now,
        timer: newTimers.call,
        random: random,
        retryAlarm: newAlarms.add,
      );
      now = noon.add(const Duration(milliseconds: 400));
      await restarted.requestSync();
      expect(server.pulls, pulls);
      expect(newTimers.active.single.duration, retryAt.difference(now));
      expect(newAlarms, isEmpty);
    });

    test('GH38-AC7: the retry time survives a worker restart', () async {
      server.error = tooMany;
      await backoff.requestSync();
      final retryAt = (await state()).retryAt;
      final restarted = SyncState.fromJson(
        jsonDecode(jsonEncode((await state()).toJson())),
      );
      expect(restarted.retryAt, retryAt);
      expect(restarted.retries, 1);
    });
  });

  group('GH38-AC3 and AC4: batches through the real backend', () {
    late Client client;
    late CountingLink link;
    late LinkSyncer batched;

    setUp(() async {
      client = Client('http://localhost:8190/');
      addTearDown(client.close);
      link = CountingLink(client);
      batched = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: ServerpodSyncBackend(link), close: () {}),
        clock: () => noon,
        syncDelay: Duration.zero,
      );
      await configure();
    });

    void expectBatchLimits() {
      for (final call in link.updates) {
        expect(call.length, lessThanOrEqualTo(100));
        final bytes = utf8.encode(jsonEncode(call)).length;
        expect(bytes, lessThanOrEqualTo(ServerpodSyncBackend.maxSaveBytes));
      }
    }

    test('GH38-AC3: 500 links to push make at most 5 calls', () async {
      for (var i = 0; i < 500; i++) {
        await store.save(link_(i));
      }
      await batched.requestSync();
      expect(link.updates, hasLength(lessThanOrEqualTo(5)));
      expect([for (final c in link.updates) ...c], hasLength(500));
      expectBatchLimits();
      expect((await state()).pending, isEmpty);
    });

    test(
      'GH38-AC4: 250 changes, deletes too, make at most 3 update calls',
      () async {
        await batched.requestSync();
        link.updates.clear();
        for (var i = 0; i < 250; i++) {
          final l = link_(i);
          await store.save(l);
          if (i.isEven) {
            final read = l.markRead(noon);
            await store.update(read);
            await batched.recordChange(l, read, noon, sync: false);
          } else {
            await store.delete(l.normalizedUrl);
            await batched.recordDelete(l, noon, sync: false);
          }
        }
        await batched.requestSync();
        expect(link.updates, hasLength(lessThanOrEqualTo(3)));
        final sent = [for (final c in link.updates) ...c];
        expect(sent, hasLength(250));
        expect(sent.where((s) => s.deletedAt != null), hasLength(125));
        expectBatchLimits();
      },
    );
  });

  group('GH38-AC12 to AC14: a refused state', () {
    late Client client;
    late CountingLink link;
    late LinkSyncer splitting;

    setUp(() async {
      client = Client('http://localhost:8190/');
      addTearDown(client.close);
      link = CountingLink(client);
      splitting = LinkSyncer(
        store: store,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: ServerpodSyncBackend(link), close: () {}),
        clock: () => noon,
        syncDelay: Duration.zero,
      );
      await configure();
    });

    Future<void> saveLinks(int count) async {
      for (var i = 0; i < count; i++) {
        await store.save(link_(i));
      }
    }

    test('GH38-AC12: the other 99 states sync, and the refused change '
        'leaves the queue', () async {
      await saveLinks(100);
      link.refuse.add(link_(37).url);
      await splitting.requestSync();

      expect(link.updates, hasLength(lessThanOrEqualTo(15)));
      final stored = {for (final s in link.stored) s.link.url};
      expect(stored, hasLength(99));
      expect(stored, isNot(contains(link_(37).url)));
      final s = await state();
      expect(s.pending, isEmpty);
      expect(s.changes, isEmpty);
      expect(s.error, isNull);
      expect(s.syncedAt, noon);
      expect(s.unsynced, [link_(37).normalizedUrl]);
      expect(await store.find(link_(37).normalizedUrl), isNotNull);
    });

    test('GH38-AC12: a refusal splits only its own chunk of 100', () async {
      await saveLinks(250);
      link.refuse.add(link_(37).url);
      await splitting.requestSync();

      expect(link.updates, hasLength(lessThanOrEqualTo(3 + 14)));
      expect({for (final s in link.stored) s.link.url}, hasLength(249));
      for (final call in link.updates) {
        expect(call.length, lessThanOrEqualTo(100));
      }
    });

    test('GH38-AC12: the next sync does not send the dropped change', () async {
      await saveLinks(3);
      link.refuse.add(link_(1).url);
      await splitting.requestSync();
      link.updates.clear();

      await splitting.requestSync();

      expect(link.updates, isEmpty);
    });

    test('GH38-AC13: the view counts the links that could not sync, until '
        'the user changes one', () async {
      await saveLinks(3);
      link.refuse.addAll([link_(0).url, link_(2).url]);
      await splitting.requestSync();
      expect((await splitting.view()).unsynced, 2);

      final before = link_(2);
      final after = before.markRead(noon);
      await store.update(after);
      await splitting.recordChange(before, after, noon, sync: false);

      expect((await splitting.view()).unsynced, 1);
      expect((await state()).changes.keys, contains(before.normalizedUrl));
    });

    test('GH38-AC13: the list survives a worker restart', () async {
      await saveLinks(2);
      link.refuse.add(link_(1).url);
      await splitting.requestSync();
      final restarted = SyncState.fromJson(
        jsonDecode(jsonEncode((await state()).toJson())),
      );
      expect(restarted.unsynced, [link_(1).normalizedUrl]);
    });

    test('GH38-AC13: a refused delete is counted, and the link stays '
        'deleted here', () async {
      await saveLinks(2);
      await splitting.requestSync();
      final gone = link_(1);
      await store.delete(gone.normalizedUrl);
      await splitting.recordDelete(gone, noon, sync: false);
      link.refuse.add(gone.url);

      await splitting.requestSync();

      final s = await state();
      expect(s.unsynced, [gone.normalizedUrl]);
      expect(s.changes, isEmpty);
      expect(await store.find(gone.normalizedUrl), isNull);
    });

    test(
      'GH38-AC13: a state from the server takes the link off the count',
      () async {
        await saveLinks(2);
        link.refuse.add(link_(1).url);
        await splitting.requestSync();
        expect((await state()).unsynced, hasLength(1));

        final elsewhere = link_(1).markRead(noon);
        link.feed.add(
          LinkState.created(link_(1))
              .copyWith(link: elsewhere, readChangedAt: noon)
              .toData(),
        );
        await splitting.requestSync();

        expect((await state()).unsynced, isEmpty);
        expect((await store.find(link_(1).normalizedUrl))?.readAt, noon);
      },
    );

    test('GH38-AC13: a change made during the push stays queued and is not '
        'counted', () async {
      await saveLinks(2);
      final before = link_(1);
      final after = before.markRead(noon);
      link.refuse.add(before.url);
      var changed = false;
      link.during = () async {
        if (changed) return;
        changed = true;
        await store.update(after);
        await splitting.recordChange(before, after, noon, sync: false);
      };

      await splitting.requestSync();

      final s = await state();
      expect(s.unsynced, isEmpty);
      expect(s.changes.keys, contains(before.normalizedUrl));
    });

    test('GH38-AC13: a new server address clears the count', () async {
      await saveLinks(2);
      link.refuse.add(link_(0).url);
      await splitting.requestSync();
      expect((await state()).unsynced, hasLength(1));

      link.refuse.clear();
      await configure('http://localhost:8191');
      await splitting.settingsChanged(
        await StorageAreaSyncSettings(area).read(),
      );
      await splitting.requestSync();

      expect((await state()).unsynced, isEmpty);
    });

    test('GH38-AC14: a 429 during the split drops no change', () async {
      await saveLinks(100);
      link.refuse.add(link_(37).url);
      link
        ..failAt = 1
        ..failure = ServerpodClientUnknownHttpException(
          'Too Many Requests',
          429,
        );
      await splitting.requestSync();

      final s = await state();
      expect(s.pending, hasLength(100));
      expect(s.unsynced, isEmpty);
      expect(s.retryAt, isNotNull);
    });

    test('GH38-AC14: another error during the split drops no change', () async {
      await saveLinks(100);
      link.refuse.add(link_(37).url);
      link
        ..failAt = 2
        ..failure = ServerpodClientUnknownHttpException('Bad Gateway', 502);
      await splitting.requestSync();

      final s = await state();
      expect(s.pending, hasLength(100));
      expect(s.unsynced, isEmpty);
      expect(s.error, 'the server answered with error 502');
    });
  });

  group('GH17-AC5: the settings come only through SyncSettingsStore', () {
    test(
      'a settings store that is not a StorageArea drives the sync',
      () async {
        final settings = MemorySyncSettings();
        final seen = <SyncSettings>[];
        final memory = LinkSyncer(
          store: store,
          settings: settings,
          state: SyncStateStore(area),
          open: (given) {
            seen.add(given);
            return (backend: server, close: () {});
          },
          clock: () => noon,
          syncDelay: Duration.zero,
        );

        await memory.requestSync();
        expect(seen, isEmpty, reason: 'no settings, no sync');

        settings.value = SyncSettings.parse(
          serverUrl: 'http://localhost:8190',
          token: token,
        );
        await store.save(link('a'));
        await memory.requestSync();
        expect(seen.single.serverUrl, 'http://localhost:8190/');
        expect(seen.single.token, token);
        expect(server.links, [link('a')]);
        expect(settings.reads, greaterThan(0));
        expect(area.values.keys, isNot(contains(StorageAreaSyncSettings.key)));
      },
    );
  });

  group('GH41-AC16: customAttributes', () {
    test('a pulled link keeps them, and a local change does not remove them '
        'on the server', () async {
      await configure();
      final a = link('a');
      await store.save(a);
      await syncer.linkCreated(a.normalizedUrl);
      await syncer.requestSync();

      const attributes = {
        'goodlinks': {
          'fields': {'id': 'g1'},
          'source': 'goodlinks',
        },
      };
      final importedAt = noon.add(const Duration(minutes: 30));
      server.put(
        LinkState.created(a).copyWith(
          link: a.copyWith(customAttributes: attributes),
          attributesChangedAt: importedAt,
        ),
      );
      await syncer.requestSync();
      final pulled = (await store.find(a.normalizedUrl))!;
      expect(pulled.customAttributes, attributes);

      final read = pulled.markRead(noon.add(const Duration(hours: 1)));
      await store.update(read);
      await syncer.linkChanged(
        pulled,
        read,
        noon.add(const Duration(hours: 1)),
      );
      final stored = server.stateOf(a.normalizedUrl)!;
      expect(stored.link.readAt, read.readAt);
      expect(stored.link.customAttributes, attributes);
      expect(stored.attributesChangedAt, importedAt);
    });
  });

  group('GH76-AC5 and AC6: batches with a keyed store', () {
    late FakeStorageArea linksArea;
    late KeyedLinkStore keyed;
    late LinkSyncer batching;

    setUp(() async {
      linksArea = FakeStorageArea();
      keyed = KeyedLinkStore(linksArea);
      batching = LinkSyncer(
        store: keyed,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => noon,
        syncDelay: Duration.zero,
      );
      await configure();
      await batching.requestSync();
    });

    test('GH76-AC5 a pull of 1,200 links writes the store 3 times', () async {
      for (var i = 0; i < 1200; i++) {
        server.add(link_(i));
      }
      linksArea.writes = 0;
      area.writes = 0;

      await batching.requestSync();

      expect(await keyed.list(includeArchived: true), hasLength(1200));
      expect(linksArea.writes, 3);
      expect(area.writes, lessThanOrEqualTo(4));
      expect((await state()).cursor, '1200');
    });

    test(
      'GH76-AC9 a stopped pull continues after the last saved page',
      () async {
        for (var i = 0; i < 1200; i++) {
          server.add(link_(i));
        }
        server
          ..pageSize = 500
          ..failPullAt = server.pulledFrom.length + 2;

        await batching.requestSync();

        expect(await keyed.list(includeArchived: true), hasLength(1000));
        expect((await state()).cursor, '1000');
        server
          ..failPullAt = null
          ..pulledFrom.clear();

        await batching.requestSync();

        expect(server.pulledFrom, ['1000']);
        expect(await keyed.list(includeArchived: true), hasLength(1200));
        expect((await state()).cursor, '1200');
      },
    );

    test('GH76-AC6 a batch keeps unsent local work', () async {
      final a = link('a');
      final b = link('b');
      final c = link('c');
      for (final l in [a, b, c]) {
        await keyed.save(l);
        await batching.linkCreated(l.normalizedUrl);
      }
      server.error = StateError('offline');
      await keyed.update(a.markRead(at(3)));
      await batching.linkChanged(a, a.markRead(at(3)), at(3));
      await keyed.delete(b.normalizedUrl);
      await batching.linkDeleted(b, at(3));
      server.error = null;
      for (final l in [a, b, c]) {
        server.put(
          LinkState.created(l).copyWith(
            link: l.copyWith(tags: ['server']),
            tagsChangedAt: at(2),
          ),
        );
      }

      await batching.requestSync();

      final localA = (await keyed.find(a.normalizedUrl))!;
      expect(localA.readAt, at(3));
      expect(localA.tags, ['server']);
      expect(await keyed.find(b.normalizedUrl), isNull);
      expect(server.stateOf(b.normalizedUrl)!.isDeleted, isTrue);
      expect((await keyed.find(c.normalizedUrl))!.tags, ['server']);
      expect(server.stateOf(a.normalizedUrl)!.link.readAt, at(3));
    });
  });

  group('GH126-AC2: change many links', () {
    late FakeStorageArea linksArea;
    late StorageAreaLinkStore local;
    late LinkSyncer changing;

    setUp(() async {
      linksArea = FakeStorageArea();
      local = StorageAreaLinkStore(linksArea);
      changing = LinkSyncer(
        store: local,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => at(5),
        syncDelay: Duration.zero,
      );
      for (final path in ['a', 'b', 'c']) {
        await local.save(link(path).copyWith(tags: ['x', 'session:Old', 'y']));
      }
      linksArea.writes = 0;
      area.writes = 0;
    });

    test('one write of the queue and one of the store', () async {
      final count = await changing.changeAll([
        for (final path in ['a', 'b', 'gone']) link(path).normalizedUrl,
      ], (link, at) => replaceTag(link, 'session:Old', 'session:New'));

      expect(count, 2);
      expect(linksArea.writes, 1);
      expect(area.writes, 1);
      for (final path in ['a', 'b']) {
        final key = link(path).normalizedUrl;
        expect((await local.find(key))!.tags, ['x', 'session:New', 'y']);
        expect(
          (await state()).changes[key],
          PendingChange(tagsChangedAt: at(5)),
        );
      }
      expect((await local.find(link('c').normalizedUrl))!.tags, [
        'x',
        'session:Old',
        'y',
      ]);
    });

    test('a change that changes nothing writes nothing', () async {
      final count = await changing.changeAll([
        link('a').normalizedUrl,
      ], (link, at) => link);
      expect(count, 0);
      expect(linksArea.writes, 0);
      expect(area.writes, 0);
    });

    test('an earlier change of another field stays in the queue', () async {
      final key = link('a').normalizedUrl;
      final before = (await local.find(key))!;
      await changing.recordChange(
        before,
        before.copyWith(favorite: true),
        at(2),
        sync: false,
      );
      await changing.changeAll([key], (link, at) => link.archive(at));
      expect(
        (await state()).changes[key],
        PendingChange(favoriteChangedAt: at(2), archivedChangedAt: at(5)),
      );
    });
  });

  group('GH69-AC1 and AC2: delete archived links', () {
    test('deletes only archived links, with one store write', () async {
      final linksArea = FakeStorageArea();
      final local = StorageAreaLinkStore(linksArea);
      final deleting = LinkSyncer(
        store: local,
        settings: StorageAreaSyncSettings(area),
        state: SyncStateStore(area),
        open: (settings) => (backend: server, close: () {}),
        clock: () => at(5),
        syncDelay: Duration.zero,
      );
      final archived = [
        for (final path in ['a', 'b', 'c']) link(path).archive(at(1)),
      ];
      final live = link('live');
      for (final l in [...archived, live]) {
        await local.save(l);
      }
      linksArea.writes = 0;
      area.writes = 0;

      final count = await deleting.deleteArchived([
        for (final l in [...archived, live]) l.normalizedUrl,
      ]);

      expect(count, 3);
      expect(await local.list(includeArchived: true), [live]);
      expect(linksArea.writes, 1);
      expect(area.writes, 1);
      final changes = (await state()).changes;
      expect(changes.keys.toSet(), {for (final l in archived) l.normalizedUrl});
      for (final l in archived) {
        expect(changes[l.normalizedUrl]!.deletedAt, at(5));
        expect(changes[l.normalizedUrl]!.link, l);
      }
    });

    test('deletes nothing and writes nothing for live links', () async {
      await store.save(link('live'));
      area.writes = 0;
      expect(await syncer.deleteArchived([link('live').normalizedUrl]), 0);
      expect(await store.find(link('live').normalizedUrl), isNotNull);
      expect(area.writes, 0);
    });

    test('pushes the tombstones of 1,000 links in 10 calls', () async {
      await configure();
      final archived = [for (var i = 0; i < 1000; i++) link_(i).archive(noon)];
      for (final l in archived) {
        await store.save(l);
      }
      await syncer.requestSync();
      expect(server.links, hasLength(1000));
      server.pushes.clear();

      await syncer.deleteArchived([for (final l in archived) l.normalizedUrl]);
      await syncer.requestSync();

      expect(server.pushes, hasLength(10));
      expect(server.pushes.every((p) => p.length == 100), isTrue);
      expect(server.links, isEmpty);
      for (final l in archived) {
        expect(server.stateOf(l.normalizedUrl)!.isDeleted, isTrue);
      }
      expect(await store.list(includeArchived: true), isEmpty);
      expect((await state()).changes, isEmpty);
    });
  });
}

/// Settings in memory, as a client that keeps its token apart would give.
final class MemorySyncSettings implements SyncSettingsStore {
  SyncSettings? value;
  var reads = 0;

  @override
  Future<SyncSettings?> read() async {
    reads++;
    return value;
  }

  @override
  Future<void> write(SyncSettings settings) async => value = settings;

  @override
  Future<void> clear() async => value = null;
}
