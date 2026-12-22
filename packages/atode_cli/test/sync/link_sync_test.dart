import 'dart:math';

import 'package:atode_cli/src/sync/link_sync.dart';
import 'package:atode_cli/src/sync/storage_area.dart';
import 'package:atode_cli/src/sync/sync_state.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'fake_server.dart';
import 'fake_storage_area.dart';

const serverUrl = 'https://atode.example/';

Link link(int i, {String title = ''}) => Link.capture(
  url: 'https://example.com/$i',
  title: title.isEmpty ? 'Link $i' : title,
  savedAt: DateTime.utc(2026, 12, 9, 0, 0, 0).add(Duration(seconds: i)),
  source: LinkSource.manual,
);

/// Counts the calls of `update` and `changes`; no network.
class CountingLink extends EndpointLink {
  CountingLink(super.caller);

  final updates = <List<LinkStateData>>[];
  var changeCalls = 0;

  @override
  Future<List<LinkStateData>> update(List<LinkStateData> states) async {
    updates.add(states);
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
    return ChangePage(states: [], cursor: 'c1', hasMore: false);
  }
}

void main() {
  late FakeStorageArea area;
  late KeyedLinkStore store;
  late SyncStateStore state;
  late FakeServer server;
  late DateTime now;
  late List<Duration> waits;
  late LinkSync sync;

  setUp(() {
    area = FakeStorageArea();
    store = KeyedLinkStore(area);
    state = SyncStateStore(area);
    server = FakeServer();
    now = DateTime.utc(2026, 12, 9, 12);
    waits = [];
    sync = LinkSync(
      store: store,
      state: state,
      clock: () => now,
      random: Random(34),
      delay: (wait) async {
        waits.add(wait);
        now = now.add(wait);
      },
    );
  });

  Future<SyncOutcome> run({int tries = 3}) =>
      sync.run(serverUrl: serverUrl, backend: server, tries: tries);

  ServerpodClientException tooMany() =>
      ServerpodClientUnknownHttpException('Unknown error, data: Too Many', 429);

  test('GH34-AC10: a local save stores the link and queues it, with no '
      'call to a server', () async {
    final result = await sync.saveLocal(link(1));
    expect(result.created, isTrue);
    expect(await store.find(link(1).normalizedUrl), link(1));
    expect((await state.read()).pending, [link(1).normalizedUrl]);
    expect(server.calls, 0);
  });

  test(
    'GH34-AC10: a second save of the same link is not queued twice',
    () async {
      await sync.saveLocal(link(1));
      final again = await sync.saveLocal(link(1, title: 'Other'));
      expect(again.created, isFalse);
      expect((await state.read()).pending, hasLength(1));
    },
  );

  test('GH34-AC11: 120 queued saves make 2 update calls of at most 100 '
      'states, and then one changes call', () async {
    for (var i = 0; i < 120; i++) {
      await sync.saveLocal(link(i));
    }
    final client = Client('http://localhost:1/');
    final endpoint = CountingLink(client);
    final outcome = await sync.run(
      serverUrl: serverUrl,
      backend: ServerpodSyncBackend(endpoint),
    );
    client.close();

    expect(outcome.status, SyncStatus.synced);
    expect(outcome.sent, 120);
    expect(endpoint.updates.map((batch) => batch.length), [100, 20]);
    expect(endpoint.changeCalls, 1);
    final after = await state.read();
    expect(after.pending, isEmpty);
    expect(after.cursor, 'c1');
    expect(after.syncedAt, now);
  });

  test('GH34-AC11: a sync with nothing queued makes no update call', () async {
    await sync.saveLocal(link(1));
    await run();
    final outcome = await run();
    expect(outcome.sent, 0);
    expect(server.pushes, hasLength(1));
    expect(server.pulls, [null, '1']);
  });

  test('GH111-AC6: a save with no server changes no field of a link that '
      'the server has', () async {
    final changed = DateTime.utc(2026, 12, 9, 1);
    final full = LinkState(
      link: link(1)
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
    final again = Link.capture(
      url: full.link.url,
      title: 'Again',
      savedAt: now,
      source: LinkSource.manual,
    );
    await sync.saveLocal(again);
    await run();
    expect((await state.read()).pending, isEmpty);
    expect(server.states[full.key], full);
    expect(await store.find(full.key), full.link);
  });

  test('GH34-AC11: deletes go before live states', () async {
    await sync.saveLocal(link(1));
    await sync.saveLocal(link(2));
    await run();
    await sync.saveLocal(link(3));
    await sync.deleteLocal(link(2).normalizedUrl, now);
    await run();
    expect(server.pushes.last, [link(2).normalizedUrl, link(3).normalizedUrl]);
    expect(server.states[link(2).normalizedUrl]!.isDeleted, isTrue);
    expect(await store.find(link(2).normalizedUrl), isNull);
  });

  test('GH34-AC11: a sync brings down links, changes, and deletes of other '
      'clients', () async {
    await sync.saveLocal(link(1));
    await sync.saveLocal(link(2));
    await run();
    final readAt = DateTime.utc(2026, 12, 9, 13);
    server
      ..put(LinkState.created(link(3)))
      ..put(
        LinkState.created(link(1))
            .copyWith(link: link(1).markRead(readAt), readChangedAt: readAt),
      )
      ..put(LinkState.created(link(2)).copyWith(deletedAt: readAt));

    final outcome = await run();

    expect(outcome.received, 3);
    final all = {
      for (final link in await store.list(includeArchived: true))
        link.normalizedUrl: link,
    };
    expect(all.keys, {link(1).normalizedUrl, link(3).normalizedUrl});
    expect(all[link(1).normalizedUrl]!.readAt, readAt);
    expect((await state.read()).pending, isEmpty);
  });

  test('GH34-AC11: a local change that is not sent yet survives the answer '
      'of the server', () async {
    await sync.saveLocal(link(1));
    await run();
    // Another client archives the link; this one marks it read later.
    final archivedAt = DateTime.utc(2026, 12, 9, 12, 30);
    server.put(
      LinkState.created(link(1)).copyWith(
        link: link(1).archive(archivedAt),
        archivedChangedAt: archivedAt,
      ),
    );
    now = DateTime.utc(2026, 12, 9, 13);
    final changed = await sync.changeLocal(
      link(1).normalizedUrl,
      (current) => current.markRead(now),
      now,
    );
    expect(changed!.isRead, isTrue);
    expect((await state.read()).changes, hasLength(1));

    await run();

    final local = await store.find(link(1).normalizedUrl);
    expect(local!.readAt, now);
    expect(local.archivedAt, archivedAt);
    expect(server.states[link(1).normalizedUrl]!.link.readAt, now);
    expect((await state.read()).changes, isEmpty);
  });

  test('GH34-AC15: a change that changes nothing queues nothing', () async {
    await sync.saveLocal(link(1));
    await run();
    await sync.changeLocal(link(1).normalizedUrl, (current) => current, now);
    expect((await state.read()).changes, isEmpty);
    expect(await sync.changeLocal('https://no/', (c) => c, now), isNull);
  });

  test('GH34-AC12: after one 429 the sync waits and tries again in the '
      'same run', () async {
    await sync.saveLocal(link(1));
    server.failures.add(tooMany());

    final outcome = await run();

    expect(outcome.status, SyncStatus.synced);
    expect(waits, hasLength(1));
    expect(waits.single, lessThanOrEqualTo(const Duration(seconds: 2)));
    final after = await state.read();
    expect(after.retries, 0);
    expect(after.retryAt, isNull);
    expect(after.pending, isEmpty);
  });

  test('GH34-AC12: after three 429 answers the sync keeps the queue and '
      'stores the time of the next try', () async {
    await sync.saveLocal(link(1));
    server.failures.addAll([tooMany(), tooMany(), tooMany()]);

    final outcome = await run();

    expect(outcome.status, SyncStatus.waits);
    expect(server.pushes, hasLength(3));
    expect(waits, hasLength(2));
    expect(waits[0], lessThanOrEqualTo(const Duration(seconds: 2)));
    expect(waits[1], lessThanOrEqualTo(const Duration(seconds: 4)));
    final after = await state.read();
    expect(after.pending, [link(1).normalizedUrl]);
    expect(after.retries, 3);
    expect(after.error, isNull);
    expect(outcome.retryAt, after.retryAt);
    expect(
      after.retryAt!.difference(now),
      lessThanOrEqualTo(const Duration(seconds: 8)),
    );
    expect(after.retryAt!.isBefore(now), isFalse);
  });

  test(
    'GH34-AC12: a run before the time of the next try makes no call',
    () async {
      await sync.saveLocal(link(1));
      await state.write(
        (await state.read()).copyWith(
          serverUrl: serverUrl,
          retryAt: now.add(const Duration(seconds: 90)),
          retries: 6,
        ),
      );

      final outcome = await run();

      expect(outcome.status, SyncStatus.waits);
      expect(outcome.retryAt, now.add(const Duration(seconds: 90)));
      expect(server.calls, 0);

      now = now.add(const Duration(seconds: 91));
      final later = await run();
      expect(later.status, SyncStatus.synced);
      final after = await state.read();
      expect(after.retries, 0);
      expect(after.retryAt, isNull);
    },
  );

  test('GH34-AC12: a time of the next try more than 5 minutes ahead does '
      'not block the sync', () async {
    await state.write(
      SyncState(
        serverUrl: serverUrl,
        retryAt: now.add(const Duration(hours: 2)),
        retries: 3,
      ),
    );
    expect((await run()).status, SyncStatus.synced);
  });

  test(
    'GH34-AC12: with one try, a 429 stores the next try with no wait',
    () async {
      await sync.saveLocal(link(1));
      server.failures.add(tooMany());
      final outcome = await run(tries: 1);
      expect(outcome.status, SyncStatus.waits);
      expect(waits, isEmpty);
      expect(server.pushes, hasLength(1));
    },
  );

  test('GH34-AC12: the wait after n 429 answers is from 0 to 2 s times 2^n, '
      'at most 5 minutes', () {
    final random = Random(1);
    for (var n = 0; n < 12; n++) {
      final limit = n >= 8
          ? const Duration(minutes: 5)
          : Duration(seconds: 2 * (1 << n));
      for (var i = 0; i < 50; i++) {
        final wait = LinkSync.retryWait(n, random);
        expect(wait.isNegative, isFalse);
        expect(
          wait,
          lessThanOrEqualTo(
            limit > const Duration(minutes: 5)
                ? const Duration(minutes: 5)
                : limit,
          ),
        );
      }
    }
  });

  test('GH34-AC17: a refused token keeps the queue and says so', () async {
    await sync.saveLocal(link(1));
    server.failures.add(
      ServerpodClientUnknownHttpException('Unauthorized, secret-token', 401),
    );
    final outcome = await run();
    expect(outcome.status, SyncStatus.refused);
    expect(outcome.error, 'the server refused the token');
    expect(waits, isEmpty);
    final after = await state.read();
    expect(after.pending, hasLength(1));
    expect(after.error, 'the server refused the token');
  });

  test('GH34-AC17: an error that is not from the server reads "could not '
      'reach the server" and never repeats the error text', () async {
    await sync.saveLocal(link(1));
    server.failures.add(StateError('socket secret-token'));
    final outcome = await run();
    expect(outcome.status, SyncStatus.failed);
    expect(outcome.error, 'could not reach the server');
    expect((await state.read()).pending, hasLength(1));
  });

  test('GH34-AC11: a new server URL sends every local link again and pulls '
      'from the start', () async {
    await sync.saveLocal(link(1));
    await sync.saveLocal(link(2));
    await run();
    final other = FakeServer();
    final outcome = await sync.run(
      serverUrl: 'https://other.example/',
      backend: other,
    );
    expect(outcome.sent, 2);
    expect(other.pulls, [null]);
    expect(other.states, hasLength(2));
    expect((await state.read()).serverUrl, 'https://other.example/');
  });

  test('GH34-AC11: when the server refuses the cursor, the sync pulls from '
      'the start', () async {
    await sync.saveLocal(link(1));
    await run();
    server
      ..refusedCursor = '1'
      ..refusal = InvalidListRequest(message: 'unknown cursor');
    final outcome = await run();
    expect(outcome.status, SyncStatus.synced);
    expect(server.pulls, [null, '1', null]);
  });

  test('GH77-AC51: a sync reads only the links that it changes', () async {
    await store.writeAll(put: [for (var i = 100; i < 2100; i++) link(i)]);
    await state.write(SyncState(serverUrl: serverUrl, cursor: '0'));
    await sync.changeLocal(
      link(100).normalizedUrl,
      (current) => current.markRead(now),
      now,
    );
    server.put(LinkState.created(link(3)));
    area
      ..prefixReads = 0
      ..manyReads.clear();

    final outcome = await run();

    expect(outcome.status, SyncStatus.synced);
    expect(outcome.sent, 1);
    expect(area.prefixReads, 0, reason: 'The run read every link.');
    final read = {for (final keys in area.manyReads) ...keys};
    expect(read, {
      '${KeyedLinkStore.keyPrefix}${link(100).normalizedUrl}',
      '${KeyedLinkStore.keyPrefix}${link(3).normalizedUrl}',
    });
    expect(await store.find(link(3).normalizedUrl), link(3));
  });

  test('GH77-AC52: a sync applies each page and saves its place', () async {
    for (var i = 1; i <= 7; i++) {
      server.put(LinkState.created(link(i)));
    }
    server.pageSize = 2;
    await state.write(SyncState(serverUrl: serverUrl));
    // The calls: pages 1 to 3 answer, and the fourth call fails.
    var calls = 0;
    final failing = _FailingAfter(server, () => ++calls > 3);

    final outcome = await sync.run(serverUrl: serverUrl, backend: failing);

    expect(outcome.status, SyncStatus.failed);
    expect(await store.list(includeArchived: true), hasLength(6));
    expect((await state.read()).cursor, '6');

    final next = await run();

    expect(next.status, SyncStatus.synced);
    expect(server.pulls.last, '6');
    expect(await store.list(includeArchived: true), hasLength(7));
  });

  test('an answer that is older than a change of another process is not '
      'applied', () async {
    await sync.saveLocal(link(1));
    final other = LinkSync(
      store: KeyedLinkStore(area),
      state: SyncStateStore(area),
      clock: () => now,
      random: Random(35),
      delay: (_) async {},
    );
    final key = link(1).normalizedUrl;
    final readAt = now.add(const Duration(seconds: 1));
    server.afterPush = () async {
      // The other process marks the link as read and syncs all of it.
      await other.changeLocal(key, (l) => l.markRead(readAt), readAt);
      final outcome = await other.run(serverUrl: serverUrl, backend: server);
      expect(outcome.status, SyncStatus.synced);
      // Then the pull of the first process fails.
      server.failures.add(StateError('no network'));
    };
    expect((await run()).status, SyncStatus.failed);
    expect((await store.find(key))!.readAt, readAt);
    expect(server.states[key]!.link.readAt, readAt);
  });

  test('a local step writes the queue before the store', () async {
    // A process that stops between the two writes leaves a queue entry
    // with no link. The next run drops it and sends nothing.
    await state.write(
      SyncState(serverUrl: serverUrl, pending: [link(1).normalizedUrl]),
    );
    expect((await run()).status, SyncStatus.synced);
    expect(server.pushes, isEmpty);
    expect((await state.read()).pending, isEmpty);
  });

  test('GH34-AC9: the sync state keeps the JSON of the extension', () async {
    await sync.saveLocal(link(1));
    await run();
    await sync.changeLocal(
      link(1).normalizedUrl,
      (current) => current.markRead(now),
      now,
    );
    expect(SyncStateStore.key, 'atode.sync.v1');
    final raw = await area.get(SyncStateStore.key) as Map;
    expect(raw.keys, {
      'serverUrl',
      'cursor',
      'pending',
      'changes',
      'syncedAt',
      'error',
      'retryAt',
      'retries',
    });
    final change = (raw['changes'] as Map)[link(1).normalizedUrl] as Map;
    expect(change['readChangedAt'], now.toIso8601String());
    expect(change.keys, {
      'readChangedAt',
      'archivedChangedAt',
      'tagsChangedAt',
      'favoriteChangedAt',
      'deletedAt',
      'link',
    });
  });

  test('GH41-AC16: a pulled link keeps its customAttributes, and a local '
      'change does not remove them on the server', () async {
    await sync.saveLocal(link(1));
    await run();
    const attributes = {
      'goodlinks': {
        'fields': {'id': 'g1', 'wordCount': 1200},
        'source': 'goodlinks',
      },
    };
    final importedAt = DateTime.utc(2026, 12, 9, 12, 30);
    server.put(
      LinkState.created(link(1)).copyWith(
        link: link(1).copyWith(customAttributes: attributes),
        attributesChangedAt: importedAt,
      ),
    );

    await run();
    expect(
      (await store.find(link(1).normalizedUrl))!.customAttributes,
      attributes,
    );

    now = DateTime.utc(2026, 12, 9, 13);
    await sync.changeLocal(
      link(1).normalizedUrl,
      (current) => current.markRead(now),
      now,
    );
    await run();

    final stored = server.states[link(1).normalizedUrl]!;
    expect(stored.link.readAt, now);
    expect(stored.link.customAttributes, attributes);
    expect(stored.attributesChangedAt, importedAt);
    final local = await store.find(link(1).normalizedUrl);
    expect(local!.customAttributes, attributes);
    expect(local.readAt, now);
  });
}

/// A backend whose `pullChanges` throws when [fails] says so.
final class _FailingAfter implements SyncBackend {
  _FailingAfter(this.inner, this.fails);

  final SyncBackend inner;
  final bool Function() fails;

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> states) =>
      inner.pushStates(states);

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    if (fails()) throw const FormatException('The connection ended.');
    return inner.pullChanges(cursor);
  }

  @override
  Future<void> push(Iterable<Link> links) => inner.push(links);

  @override
  Future<SyncPage> pull(String? cursor) => inner.pull(cursor);
}
