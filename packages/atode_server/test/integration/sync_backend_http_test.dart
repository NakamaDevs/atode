@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/server_address.dart';

const testToken = committedTestToken;

void main() {
  late Serverpod pod;
  late Client client;

  Future<void> clearLinks() async {
    final session = await pod.createSession();
    try {
      await server.LinkRow.db.deleteWhere(
        session,
        where: (t) => t.id.notEquals(null),
      );
    } finally {
      await session.close();
    }
  }

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    await clearLinks();
    client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(testToken);
  });

  tearDownAll(() async {
    client.close();
    await clearLinks();
    await pod.shutdown(exitProcess: false);
  });

  test('M4-AC15: push then pullAll returns every link once', () async {
    final links = [
      for (var i = 0; i < 230; i++)
        Link.capture(
          url: 'https://example.com/$i?utm_source=x',
          title: 'Link $i',
          savedAt: DateTime.utc(2026, 12, 7, 0, 0, i % 60, i),
          source: LinkSource.chromeExtension,
        ).copyWith(tags: ['n$i']),
    ];
    final backend = ServerpodSyncBackend(client.link, pageSize: 50);
    await backend.push(links);
    await backend.push(links.take(10));

    final first = await pullAll(backend);
    expect(first.links, unorderedEquals(links));
    expect(first.links, hasLength(230));

    final again = await pullAll(backend, since: first.cursor);
    expect(again.links, isEmpty);
    expect(again.cursor, first.cursor);
  });

  test('M11-AC14: pushStates merges over HTTP, and pullAllChanges returns '
      'each change once, tombstones too', () async {
    await clearLinks();
    final backend = ServerpodSyncBackend(client.link, pageSize: 50);
    DateTime day(int d) => DateTime.utc(2026, 12, d);
    final states = [
      for (var i = 0; i < 120; i++)
        LinkState.created(
          Link.capture(
            url: 'https://example.com/state/$i',
            title: 'State $i',
            savedAt: day(1),
            source: LinkSource.manual,
          ),
        ),
    ];
    final stored = await backend.pushStates(states);
    expect(stored, states);
    final start = await pullAllChanges(backend);
    expect(start.states, unorderedEquals(states));

    final read = states[0].copyWith(
      link: states[0].link.markRead(day(3)),
      readChangedAt: day(3),
    );
    final deleted = states[1].copyWith(deletedAt: day(4));
    // A stale state from another client loses the read field.
    final stale = states[0].copyWith(
      link: states[0].link.copyWith(favorite: true),
      favoriteChangedAt: day(2),
    );
    final merged = await backend.pushStates([read, deleted, stale]);
    expect(merged[0], read);
    expect(merged[1].isDeleted, isTrue);
    expect(merged[2].link.readAt, day(3));
    expect(merged[2].link.favorite, isTrue);

    final changed = await pullAllChanges(backend, since: start.cursor);
    expect(changed.states, hasLength(2));
    expect(
      {for (final s in changed.states) s.key: s.isDeleted},
      {states[0].key: false, states[1].key: true},
    );
    final again = await pullAllChanges(backend, since: changed.cursor);
    expect(again.states, isEmpty);

    // M11-AC11: a reset pull gets the tombstone, never the live link.
    final reset = await pullAllChanges(backend);
    expect(
      reset.states.singleWhere((s) => s.key == states[1].key).isDeleted,
      isTrue,
    );
  });
}
