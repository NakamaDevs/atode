import 'dart:async';
import 'dart:convert';

import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'fake_storage_area.dart';

const token = 'a-token-that-has-thirty-two-char';
final noon = DateTime.utc(2026, 12, 7, 12);

Link link(String path, {DateTime? savedAt}) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: savedAt ?? noon,
  source: LinkSource.chromeExtension,
);

/// A server in memory. Its cursor is the number of links it has sent.
final class FakeServer implements SyncBackend {
  final links = <Link>[];
  final pushes = <List<String>>[];
  var pulls = 0;
  Object? error;
  Completer<void>? gate;

  /// Refuses any cursor, like a server whose database was reset (M4-AC11).
  var refuseCursors = false;

  @override
  Future<void> push(Iterable<Link> batch) async {
    await gate?.future;
    if (error != null) throw error!;
    pushes.add([for (final l in batch) l.normalizedUrl]);
    for (final l in batch) {
      if (!links.any((s) => s.normalizedUrl == l.normalizedUrl)) links.add(l);
    }
  }

  @override
  Future<SyncPage> pull(String? cursor) async {
    if (error != null) throw error!;
    if (refuseCursors && cursor != null) {
      throw InvalidListRequest(message: 'Unknown cursor.');
    }
    pulls++;
    final from = cursor == null ? 0 : int.parse(cursor);
    return SyncPage(
      links: links.skip(from),
      cursor: '${links.length}',
      hasMore: false,
    );
  }

  // The M11 methods. The extension does not call them yet.
  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) =>
      throw UnimplementedError();

  @override
  Future<StatePage> pullChanges(String? cursor) => throw UnimplementedError();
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
      SyncSettingsStore(area)
          .write(SyncSettings.parse(serverUrl: url, token: token));

  setUp(() {
    area = FakeStorageArea();
    store = InMemoryLinkStore();
    server = FakeServer();
    opened = 0;
    closed = 0;
    syncer = LinkSyncer(
      store: store,
      settings: SyncSettingsStore(area),
      state: SyncStateStore(area),
      open: (settings) {
        opened++;
        return (backend: server, close: () => closed++);
      },
      clock: () => noon,
    );
  });

  group('M5-AC3: a sync run', () {
    test('pushes, pulls into the store, and keeps the cursor', () async {
      await configure();
      await store.save(link('local'));
      final remote = link('remote');
      server.links.add(remote);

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

    test('a pulled link with a stored key leaves the local link', () async {
      await configure();
      final local = link('a').markRead(noon);
      await store.save(local);
      await syncer.requestSync();
      server.links
        ..clear()
        ..add(link('a', savedAt: DateTime.utc(2020)));
      await SyncStateStore(area)
          .write((await state()).copyWith(cursor: null, clearCursor: true));
      await syncer.requestSync();
      final stored = await store.find(local.normalizedUrl);
      expect(stored!.isRead, isTrue);
      expect(stored.savedAt, noon);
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
      await syncer.settingsChanged(await SyncSettingsStore(area).read());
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

      server.error = ServerpodClientException('Unauthorized', 401);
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
      server.error = ServerpodClientException('bad $token', 500);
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
        settings: SyncSettingsStore(area),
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
        await SyncSettingsStore(area).read(),
      );
      servers['http://a.example/']!
        ..links.add(link('only-on-a'))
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
      server.links.add(link('remote'));
      await syncer.requestSync();
      expect((await state()).cursor, '1');

      server
        ..links.clear()
        ..links.add(link('after-reset'))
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
      server.links.clear();

      await SyncSettingsStore(area).clear();
      await syncer.settingsChanged(null);
      expect(await area.get(SyncStateStore.key), isNull);

      await configure();
      await syncer.settingsChanged(await SyncSettingsStore(area).read());
      expect(server.links.map((l) => l.url), [link('a').url]);
    });
  });
}
