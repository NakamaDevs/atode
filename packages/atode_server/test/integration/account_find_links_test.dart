/// GH-99: `account.findLinks`, the search of the web app through the
/// session cookie (GH99-AC1 to AC4).
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

final day = DateTime.utc(2026, 12, 1);

void main() {
  late Serverpod pod;
  late String origin;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    origin = publicOrigin(pod).toString();
  });

  tearDownAll(() async {
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() => resetAccounts(pod));

  Future<T> db<T>(Future<T> Function(Session session) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  /// The account of GitHub user [id], with a token client and a web
  /// session: (token client, cookie value).
  Future<(Client, String)> account(int id) async {
    final (token, cookie) = await db((session) async {
      final accounts = Accounts(session);
      final row = await accounts.findOrCreate(
        githubUserId: id,
        githubLogin: 'user$id',
      );
      final created = await accounts.createClient(row.id!, 'GH-99');
      return (created.token, await WebSessions(session).create(row.id!));
    });
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return (client, cookie);
  }

  /// The generated client as the web app uses it: the session cookie and
  /// an Origin header, through a local proxy.
  Future<Client> browser(String? cookie, {String? from}) async {
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = cookie
      ..origin = from ?? origin;
    final client = proxy.client();
    addTearDown(() async {
      client.close();
      await proxy.close();
    });
    return client;
  }

  LinkData link(
    String path, {
    int minutes = 0,
    List<String> tags = const [],
    bool read = false,
  }) {
    final at = day.add(Duration(minutes: minutes));
    return LinkData(
      url: 'https://example.com/$path',
      normalizedUrl: 'https://example.com/$path',
      title: path,
      savedAt: at,
      tags: tags,
      favorite: false,
      readAt: read ? at : null,
      source: 'chromeExtension',
    );
  }

  Future<void> attributes(Client token, String path, Object value) async {
    await token.link.putAttributes([
      AttributesUpdate(
        normalizedUrl: 'https://example.com/$path',
        namespace: 'gh99',
        value: jsonEncode(value),
      ),
    ]);
  }

  Matcher status(int code) => throwsA(
    isA<ServerpodClientHttpException>().having(
      (e) => e.statusCode,
      'statusCode',
      code,
    ),
  );

  test('GH99-AC1: the web app finds the links of its account only, with '
      'their customAttributes', () async {
    final (ada, cookie) = await account(9901);
    final (bob, _) = await account(9902);
    await ada.link.save([link('zephyr-ada'), link('other-ada', minutes: 1)]);
    await bob.link.save([link('zephyr-bob')]);
    await attributes(ada, 'zephyr-ada', {'note': 'kept'});

    final web = await browser(cookie);
    final page = await web.account.findLinks(LinkQuery(text: 'zephyr'), 50);
    expect([for (final s in page.states) s.link.title], ['zephyr-ada']);
    expect(page.cursor, isNull);
    final attributesJson = page.states.single.link.customAttributes;
    expect(
      jsonDecode(attributesJson ?? '{}'),
      containsPair('gh99', isA<Map<String, Object?>>()),
    );
  });

  test('GH99-AC2: account.findLinks gives the pages of link.find, and the '
      'cursors work in both', () async {
    final (ada, cookie) = await account(9903);
    await ada.link.save([
      for (var i = 0; i < 9; i++)
        link(
          'trains-$i',
          minutes: i,
          tags: i.isEven ? ['travel'] : [],
          read: i % 3 == 0,
        ),
    ]);
    for (var i = 0; i < 9; i++) {
      await attributes(ada, 'trains-$i', {'rank': i < 8 ? 'top' : 'low'});
    }
    final query = LinkQuery(
      text: 'trains',
      archived: false,
      tags: ['travel'],
      attributes: jsonEncode({
        'gh99': {'rank': 'top'},
      }),
    );
    final web = await browser(cookie);

    Future<List<List<String>>> pages(
      Future<LinkStatePage> Function(String? cursor) read,
    ) async {
      final out = <List<String>>[];
      String? cursor;
      do {
        final page = await read(cursor);
        out.add([for (final s in page.states) s.link.title]);
        cursor = page.cursor;
      } while (cursor != null);
      return out;
    }

    final byToken = await pages((c) => ada.link.find(query, 3, cursor: c));
    final bySession = await pages(
      (c) => web.account.findLinks(query, 3, cursor: c),
    );
    expect(bySession, byToken);
    expect(bySession, [
      ['trains-6', 'trains-4', 'trains-2'],
      ['trains-0'],
    ]);

    final first = await ada.link.find(query, 3);
    final next = await web.account.findLinks(query, 3, cursor: first.cursor);
    expect([for (final s in next.states) s.link.title], ['trains-0']);
  });

  test('GH99-AC3: account.findLinks refuses what link.find refuses', () async {
    final (_, cookie) = await account(9904);
    final web = await browser(cookie);
    final bad = <(LinkQuery, int, String?)>[
      (LinkQuery(), 0, null),
      (LinkQuery(), 101, null),
      (LinkQuery(), 10, 'not-a-cursor'),
      (LinkQuery(text: 'x' * 201), 10, null),
      (LinkQuery(source: 'fax'), 10, null),
      (LinkQuery(attributes: '[1]'), 10, null),
      (LinkQuery(attributes: 'not json'), 10, null),
      (LinkQuery(savedFrom: day, savedBefore: day), 10, null),
    ];
    for (final (query, limit, cursor) in bad) {
      await expectLater(
        web.account.findLinks(query, limit, cursor: cursor),
        throwsA(isA<InvalidListRequest>()),
        reason: '$query $limit $cursor',
      );
    }
  });

  test('GH99-AC4: account.findLinks needs the session cookie and the '
      'Origin', () async {
    final (ada, cookie) = await account(9905);
    await ada.link.save([link('zephyr')]);
    for (final web in [
      await browser(null),
      await browser('not-a-session'),
      await browser(cookie, from: 'https://evil.example'),
    ]) {
      await expectLater(
        web.account.findLinks(LinkQuery(text: 'zephyr'), 10),
        status(HttpStatus.unauthorized),
      );
    }
  });
}
