@TestOn('vm')
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

/// The token in config/passwords.yaml for the test run mode.
const testToken = 'atode-test-token-for-local-tests-only';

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
    pod = buildServer(['--mode', 'test', '--apply-migrations']);
    await pod.start();
    await clearLinks();
    client = Client('http://localhost:${pod.server.port}/')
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
}
