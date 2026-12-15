import 'dart:math';

import 'package:atode_cli/src/sync/link_sync.dart';
import 'package:atode_cli/src/sync/storage_area_link_store.dart';
import 'package:atode_cli/src/sync/sync_state.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

import 'fake_server.dart';
import 'fake_storage_area.dart';

const serverUrl = 'https://atode.example/';

const goodlinks = {
  'source': 'goodlinks',
  'fields': {'summary': 'A synthetic summary.'},
};

Link link(int i) => Link.capture(
  url: 'https://example.com/$i',
  title: 'Link $i',
  savedAt: DateTime.utc(2026, 12, 9).add(Duration(seconds: i)),
  source: LinkSource.manual,
).copyWith(customAttributes: {'goodlinks': goodlinks});

String key(int i) => link(i).normalizedUrl;

/// What a server before 0.13.0 answers: HTTP 400 with a plain text body,
/// which the client throws as `ServerpodClientBadRequest`.
ServerpodClientException methodNotFound() =>
    ServerpodClientUnknownHttpException(
      'Bad request: Method not found in endpoint',
      400,
    );

void main() {
  late FakeStorageArea area;
  late StorageAreaLinkStore store;
  late SyncStateStore state;
  late FakeServer server;
  late DateTime now;
  late LinkSync sync;

  // The putAttributes calls: the keys of each call, and how many
  // pushStates calls came before it.
  late List<List<String>> puts;
  late List<int> pushesBefore;
  late List<Object> putFailures;
  late Future<void> Function()? duringPut;

  Future<List<AttributesResult>> put(
    String namespace,
    List<({String normalizedUrl, Map<String, Object?> value})> writes,
  ) async {
    puts.add([for (final write in writes) write.normalizedUrl]);
    pushesBefore.add(server.pushes.length);
    if (putFailures.isNotEmpty) throw putFailures.removeAt(0);
    final hook = duringPut;
    duringPut = null;
    if (hook != null) await hook();
    return [
      for (final write in writes)
        () {
          final stored = server.states[write.normalizedUrl];
          if (stored == null || stored.isDeleted) {
            return AttributesResult.notFound;
          }
          server.states[write.normalizedUrl] = stored.copyWith(
            link: stored.link.copyWith(
              customAttributes: {
                ...stored.link.customAttributes,
                namespace: {...write.value, 'source': namespace},
              },
            ),
            attributesChangedAt: now,
          );
          server.log.add(write.normalizedUrl);
          return AttributesResult.updated;
        }(),
    ];
  }

  setUp(() {
    area = FakeStorageArea();
    store = StorageAreaLinkStore(area);
    state = SyncStateStore(area);
    server = FakeServer();
    now = DateTime.utc(2026, 12, 15, 9);
    puts = [];
    pushesBefore = [];
    putFailures = [];
    duringPut = null;
    sync = LinkSync(
      store: store,
      state: state,
      clock: () => now,
      random: Random(73),
      delay: (wait) async => now = now.add(wait),
    );
  });

  Future<SyncOutcome> run() =>
      sync.run(serverUrl: serverUrl, backend: server, putAttributes: put);

  /// Saves links 0 to [count] - 1 and syncs them, so the server has them.
  Future<void> synced(int count) async {
    for (var i = 0; i < count; i++) {
      await sync.saveLocal(link(i));
    }
    final first = await run();
    expect(first.status, SyncStatus.synced, reason: first.error);
    puts.clear();
    pushesBefore.clear();
    server.pushes.clear();
  }

  test('GH73-AC15: a note goes into the atode namespace only', () async {
    await sync.saveLocal(link(1));
    final changed = await sync.putAttributesLocal(key(1), {'note': 'Read'});
    expect(changed!.customAttributes, {
      'goodlinks': goodlinks,
      'atode': {'note': 'Read'},
    });
    expect(await store.find(key(1)), changed);
  });

  test('GH73-AC16: a write that breaks the 64 KiB limit changes nothing', () {
    return () async {
      await sync.saveLocal(link(1));
      final before = await state.read();
      await expectLater(
        sync.putAttributesLocal(key(1), {'note': 'x' * 70000}),
        throwsArgumentError,
      );
      expect(await store.find(key(1)), link(1));
      expect((await state.read()).attributes, before.attributes);
      expect((await state.read()).attributes, isEmpty);
    }();
  });

  test(
    'GH73-AC17: a write is local first and queued, last value only',
    () async {
      await sync.saveLocal(link(1));
      await sync.putAttributesLocal(key(1), {'note': 'One'});
      await sync.putAttributesLocal(key(1), {'note': 'Two'});
      expect((await state.read()).attributes, {
        key(1): {'note': 'Two'},
      });
      expect(server.calls, 0);
      expect(puts, isEmpty);
    },
  );

  test('GH73-AC17: a missing link gives null and queues nothing', () async {
    expect(await sync.putAttributesLocal(key(9), {'note': 'x'}), isNull);
    expect((await state.read()).attributes, isEmpty);
  });

  test('GH73-AC17: the queue survives a write and a read of the state', () {
    const queued = SyncState(
      attributes: {
        'https://example.com/1': {
          'note': 'Read',
          'highlights': [
            {'id': 'h1', 'content': 'A line.'},
          ],
        },
      },
      attributesWait: true,
    );
    final read = SyncState.fromJson(queued.toJson());
    expect(read.attributes, queued.attributes);
    expect(read.attributesWait, isTrue);
    expect(SyncState.fromJson({'attributes': 'bad'}).attributes, isEmpty);
    expect(
      SyncState.fromJson({
        'attributes': {'k': 3},
      }).attributes,
      isEmpty,
    );
  });

  test('GH73-AC18: 150 queued values go in calls of 100 and 50, before the '
      'push, and leave the queue', () async {
    await synced(150);
    for (var i = 0; i < 150; i++) {
      await sync.putAttributesLocal(key(i), {'note': 'Note $i'});
    }
    await sync.saveLocal(link(150));
    final outcome = await run();
    expect(outcome.status, SyncStatus.synced);
    expect(puts.map((call) => call.length), [100, 50]);
    expect(pushesBefore, [0, 0]);
    expect(server.pushes, hasLength(1));
    expect((await state.read()).attributes, isEmpty);
    final atode =
        server.states[key(7)]!.link.customAttributes['atode']!
            as Map<String, Object?>;
    expect(atode['note'], 'Note 7');
    expect(
      server.states[key(7)]!.link.customAttributes['goodlinks'],
      goodlinks,
    );
  });

  test('GH73-AC18: a value that gets notFound leaves the queue', () async {
    await synced(2);
    server.states[key(1)] = server.states[key(1)]!.copyWith(deletedAt: now);
    await sync.putAttributesLocal(key(1), {'note': 'Gone'});
    await run();
    expect(puts, [
      [key(1)],
    ]);
    expect((await state.read()).attributes, isEmpty);
  });

  test('GH73-AC18: a value changed during the call stays queued', () async {
    await synced(2);
    await sync.putAttributesLocal(key(1), {'note': 'First'});
    duringPut = () async {
      await sync.putAttributesLocal(key(1), {'note': 'Second'});
    };
    await run();
    expect((await state.read()).attributes, {
      key(1): {'note': 'Second'},
    });
    final local = await store.find(key(1));
    expect(
      (local!.customAttributes['atode']! as Map<String, Object?>)['note'],
      'Second',
    );
  });

  test('GH73-AC19: a pull keeps the queued atode value and takes the other '
      'namespaces', () async {
    await synced(2);
    // Another client writes both namespaces on the server.
    final stored = server.states[key(1)]!;
    server.states[key(1)] = stored.copyWith(
      link: stored.link.copyWith(
        customAttributes: {
          'goodlinks': {'source': 'goodlinks', 'fields': <String, Object?>{}},
          'atode': {'note': 'Theirs', 'source': 'atode'},
        },
      ),
      attributesChangedAt: now,
    );
    server.log.add(key(1));
    await sync.putAttributesLocal(key(1), {'note': 'Mine'});
    // The server does not send the queue: the call is not known.
    putFailures.add(methodNotFound());
    await run();
    final local = await store.find(key(1));
    expect(local!.customAttributes['atode'], {'note': 'Mine'});
    expect(local.customAttributes['goodlinks'], {
      'source': 'goodlinks',
      'fields': <String, Object?>{},
    });
  });

  test('GH73-AC20: a server with no putAttributes keeps the queue, and the '
      'read change syncs', () async {
    await synced(2);
    await sync.putAttributesLocal(key(1), {'note': 'Waits'});
    await sync.changeLocal(key(1), (l) => l.markRead(now), now);
    putFailures.add(methodNotFound());
    final outcome = await run();
    expect(outcome.status, SyncStatus.synced);
    expect(server.states[key(1)]!.link.isRead, isTrue);
    final after = await state.read();
    expect(after.attributes.keys, [key(1)]);
    expect(after.attributesWait, isTrue);

    // A newer server takes the queue on the next run.
    await run();
    final later = await state.read();
    expect(later.attributes, isEmpty);
    expect(later.attributesWait, isFalse);
  });

  test('GH73-AC20: another error of putAttributes fails the run and keeps '
      'the queue', () async {
    await synced(2);
    await sync.putAttributesLocal(key(1), {'note': 'Kept'});
    putFailures.add(const ServerpodClientNetworkException('offline'));
    final outcome = await sync.run(
      serverUrl: serverUrl,
      backend: server,
      putAttributes: put,
      tries: 1,
    );
    expect(outcome.status, SyncStatus.failed);
    expect((await state.read()).attributes.keys, [key(1)]);
  });
}
