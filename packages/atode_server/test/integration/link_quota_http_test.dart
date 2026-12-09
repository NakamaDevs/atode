@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/links/link_quota.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';

/// The limit of the server of these tests.
const limit = 4;

Link link(String path) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: DateTime.utc(2026, 12, 9),
  source: LinkSource.chromeExtension,
);

void main() {
  late Serverpod pod;
  late Client client;
  late String token;
  late LinkQuota before;
  final lines = <String>[];
  late List<String> startLines;

  setUpAll(() async {
    before = LinkQuota.current;
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {...Platform.environment, maxLinksVariable: '$limit'},
      quotaLog: lines.add,
    );
    startLines = List.of(lines);
    await resetAccounts(pod);
    final session = await pod.createSession();
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 4040,
        githubLogin: 'user4040',
      );
      token = (await accounts.createClient(account.id!, 'GH-40 test')).token;
    } finally {
      await session.close();
    }
    client = Client('http://localhost:${pod.server.port}/')
      ..authKeyProvider = ApiTokenAuth(token);
  });

  tearDownAll(() async {
    client.close();
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    LinkQuota.current = before;
  });

  setUp(() => resetLinks(pod));

  Future<int> live() async => (await client.link.list(null, 500)).links.length;

  test('GH40-AC1: the server reads the limit from the environment at '
      'start', () {
    expect(LinkQuota.current.maxLinks, limit);
  });

  test('GH40-AC13: a client catches LinkQuotaExceeded with the limit, the '
      'count, and the message', () async {
    final backend = ServerpodSyncBackend(client.link);
    await backend.push([for (var i = 0; i < limit; i++) link('a$i')]);

    await expectLater(
      backend.push([link('b1'), link('b2')]),
      throwsA(
        isA<LinkQuotaExceeded>()
            .having((e) => e.limit, 'limit', limit)
            .having((e) => e.liveLinks, 'liveLinks', limit)
            .having(
              (e) => e.message,
              'message',
              'The account holds at most $limit links. It has $limit, and '
                  'this call adds 2. Nothing was stored.',
            ),
      ),
    );
    await expectLater(
      backend.pushStates([LinkState.created(link('c'))]),
      throwsA(isA<LinkQuotaExceeded>()),
    );
    expect(await live(), limit);
  });

  test('GH40-AC13: the HTTP status of a refused call is 400', () async {
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<({int status, String body})> save(int count, String prefix) async {
      final request = await http.postUrl(
        Uri.parse('http://localhost:${pod.server.port}/link'),
      );
      request.headers.set('content-type', 'application/json');
      request.headers.set('authorization', 'Bearer $token');
      request.write(
        jsonEncode({
          'method': 'save',
          'links': [
            for (var i = 0; i < count; i++)
              {
                'url': 'https://example.com/$prefix$i',
                'normalizedUrl': 'https://example.com/$prefix$i',
                'title': '$prefix$i',
                'savedAt': '2026-12-09T00:00:00.000Z',
                'tags': <String>[],
                'favorite': false,
                'source': 'manual',
              },
          ],
        }),
      );
      final response = await request.close();
      return (
        status: response.statusCode,
        body: await utf8.decodeStream(response),
      );
    }

    expect((await save(limit, 'a')).status, HttpStatus.ok);
    final refused = await save(1, 'b');
    expect(refused.status, HttpStatus.badRequest);
    expect(refused.body, contains('LinkQuotaExceeded'));
    expect(refused.body, contains('"limit":$limit'));
  });

  test('GH40-AC12: two saves at the same time do not pass the limit '
      'together', () async {
    await client.link.save([link('first').toData()]);
    final results = await Future.wait([
      for (final batch in ['a', 'b'])
        client.link
            .save([link('${batch}1').toData(), link('${batch}2').toData()])
            .then((_) => true)
            .onError<LinkQuotaExceeded>((_, _) => false),
    ]);
    expect(results.where((stored) => stored), hasLength(1));
    expect(await live(), limit - 1);
  });

  test('GH40-AC14: the server writes a link_count line for each account at '
      'start', () {
    // In the test run mode the bootstrap makes the owner's account before
    // the count.
    final counts = [
      for (final line in startLines) jsonDecode(line) as Map<String, Object?>,
    ];
    expect(counts, isNotEmpty);
    for (final count in counts) {
      expect(count.keys, ['event', 'account', 'liveLinks', 'deleted', 'limit']);
      expect(count['event'], 'link_count');
      expect(count['limit'], limit);
    }
  });
}
