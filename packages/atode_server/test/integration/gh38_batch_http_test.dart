@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/auth/api_token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

/// GH-38: the batch calls `save` and `update` over HTTP. A retried batch
/// stores nothing twice (GH38-AC5), and the server refuses a batch over its
/// limits (GH38-AC6). These tests lock in what M4 and M11 built.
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

  Future<int> rows() async {
    final session = await pod.createSession();
    try {
      return await server.LinkRow.db.count(session);
    } finally {
      await session.close();
    }
  }

  DateTime day(int d) => DateTime.utc(2026, 12, d);

  Link link(int i) => Link.capture(
    url: 'https://example.com/gh38/$i',
    title: 'Link $i',
    savedAt: day(1),
    source: LinkSource.chromeExtension,
  );

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    client = Client('http://localhost:${pod.server.port}/')
      ..authKeyProvider = ApiTokenAuth(committedTestToken);
  });

  setUp(clearLinks);

  tearDownAll(() async {
    client.close();
    await clearLinks();
    await pod.shutdown(exitProcess: false);
  });

  test('GH38-AC5: a save batch sent twice stores each link once', () async {
    final batch = [for (var i = 0; i < 100; i++) link(i).toData()];
    final first = await client.link.save(batch);
    expect(first.where((o) => o.created), hasLength(100));
    final cursor = (await client.link.list(null, 500)).cursor;

    final again = await client.link.save(batch);
    expect(again.where((o) => o.created), isEmpty);
    expect([for (final o in again) o.link.url], [for (final d in batch) d.url]);
    expect(await rows(), 100);
    expect((await client.link.changes(cursor, 500)).states, isEmpty);
  });

  test('GH38-AC5: an update batch sent twice changes nothing the second '
      'time', () async {
    await client.link.save([for (var i = 0; i < 3; i++) link(i).toData()]);
    final read = LinkState.created(link(0))
        .copyWith(link: link(0).markRead(day(2)), readChangedAt: day(2));
    final gone = LinkState.created(link(1)).copyWith(deletedAt: day(3));
    final added = LinkState.created(link(9));
    final batch = [
      for (final s in [read, gone, added]) s.toData(),
    ];

    final first = await client.link.update(batch);
    final cursor = (await client.link.changes(null, 500)).cursor;
    final again = await client.link.update(batch);

    String json(List<LinkStateData> states) =>
        jsonEncode([for (final s in states) s.toJson()]);
    expect(json(again), json(first));
    expect(await rows(), 4);
    expect((await client.link.changes(cursor, 500)).states, isEmpty);
    final live = [
      for (final d in (await client.link.list(null, 500)).links) d.url,
    ];
    expect(live, unorderedEquals([link(0).url, link(2).url, link(9).url]));
  });

  group('GH38-AC6: the server refuses a batch over its limits', () {
    test('101 links in one save, with the limit in the message', () async {
      await expectLater(
        client.link.save([for (var i = 0; i < 101; i++) link(i).toData()]),
        throwsA(
          isA<InvalidSaveRequest>().having(
            (e) => e.message,
            'message',
            contains('at most 100'),
          ),
        ),
      );
      expect(await rows(), 0);
    });

    test('101 states in one update, with the limit in the message', () async {
      await expectLater(
        client.link.update([
          for (var i = 0; i < 101; i++) LinkState.created(link(i)).toData(),
        ]),
        throwsA(
          isA<InvalidUpdateRequest>().having(
            (e) => e.message,
            'message',
            contains('at most 100'),
          ),
        ),
      );
      expect(await rows(), 0);
    });

    test('a request over 512 KiB', () async {
      final http = HttpClient();
      addTearDown(http.close);
      final big = link(1).toData().copyWith(title: 'x' * (600 * 1024));
      final request = await http.postUrl(
        Uri.parse('http://localhost:${pod.server.port}/link'),
      );
      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.authorizationHeader, 'Bearer $committedTestToken');
      request.write(
        jsonEncode({
          'method': 'save',
          'links': [big.toJson()],
        }),
      );
      // The server may answer with an error status, or close the connection
      // before it reads the whole body. Both refuse the request.
      int? status;
      try {
        final response = await request.close();
        await response.drain<void>();
        status = response.statusCode;
      } on IOException {
        status = null;
      }
      if (status != null) expect(status, greaterThanOrEqualTo(400));
      expect(await rows(), 0);
    });
  });
}
