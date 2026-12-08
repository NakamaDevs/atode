@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart' show Serverpod, Session;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';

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

  /// Signs in [githubUserId] the way the callback does, and returns the
  /// cookie value.
  Future<String> signIn(int githubUserId, {DateTime? now}) =>
      db((session) async {
        final account = await Accounts(session).findOrCreate(
          githubUserId: githubUserId,
          githubLogin: 'user$githubUserId',
        );
        return WebSessions(session).create(account.id!, now: now);
      });

  /// The generated client as the web app in a browser uses it: with the
  /// session cookie and an Origin header, through a local proxy.
  Future<Client> browser(
    String? session, {
    String? from,
    bool sendOrigin = true,
  }) async {
    final proxy =
        await BrowserProxy.start(
            Uri.parse('http://localhost:${pod.server.port}'),
          )
          ..session = session
          ..origin = sendOrigin ? from ?? origin : null;
    final client = proxy.client();
    addTearDown(() async {
      client.close();
      await proxy.close();
    });
    return client;
  }

  Client tokenClient(String token) {
    final client = Client('http://localhost:${pod.server.port}/')
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return client;
  }

  Matcher status(int code) => throwsA(
    isA<ServerpodClientException>().having(
      (e) => e.statusCode,
      'statusCode',
      code,
    ),
  );

  final unauthenticated = status(HttpStatus.unauthorized);
  final refused = throwsA(isA<InvalidClientRequest>());

  LinkData link(String path) => LinkData(
    url: 'https://example.com/$path',
    normalizedUrl: 'https://example.com/$path',
    title: path,
    savedAt: DateTime.utc(2026, 12, 7),
    tags: [],
    favorite: false,
    source: 'chromeExtension',
  );

  group('M8-AC13: the account endpoint needs a valid session', () {
    test('a valid session gets the GitHub login', () async {
      final session = await signIn(301);
      final me = await (await browser(session)).account.me();
      expect(me.githubLogin, 'user301');
    });

    test('no cookie, an unknown cookie, or an expired session', () async {
      final expired = await signIn(
        302,
        now: DateTime.now().toUtc().subtract(const Duration(days: 8)),
      );
      for (final cookie in [null, 'not-a-session', expired]) {
        final client = await browser(cookie);
        await expectLater(client.account.me(), unauthenticated);
        await expectLater(client.account.listClients(), unauthenticated);
        await expectLater(client.account.createClient('x'), unauthenticated);
        await expectLater(client.account.signOut(), unauthenticated);
      }
    });

    test('a wrong or missing Origin', () async {
      final session = await signIn(303);
      for (final from in ['https://evil.example', 'null', '']) {
        await expectLater(
          (await browser(session, from: from)).account.me(),
          unauthenticated,
          reason: from,
        );
      }
      await expectLater(
        (await browser(session, sendOrigin: false)).account.me(),
        unauthenticated,
        reason: 'no Origin header',
      );
    });

    test('a new sign-in removes expired sessions', () async {
      final now = DateTime.now().toUtc();
      await signIn(305, now: now.subtract(const Duration(days: 8)));
      Future<int> expired() => db(
        (session) => server.WebSessionRow.db.count(
          session,
          where: (t) => t.expiresAt <= now,
        ),
      );
      expect(await expired(), greaterThan(0));
      await signIn(305, now: now);
      expect(await expired(), 0);
    });

    test('a bearer token is not a session', () async {
      final created = await db<NewClient>(
        (session) async => Accounts(session).createClient(
          (await Accounts(
            session,
          ).findOrCreate(githubUserId: 304, githubLogin: 'user304')).id!,
          'Laptop',
        ),
      );
      await expectLater(
        tokenClient(created.token).account.me(),
        unauthenticated,
      );
    });
  });

  test(
    'M8-AC14: createClient shows the token once; listClients never does',
    () async {
      final client = await browser(await signIn(305));
      final created = await client.account.createClient('  Chrome on Mac  ');
      expect(created.client.label, 'Chrome on Mac');
      expect(created.token, matches(RegExp(r'^atode_[A-Za-z0-9_-]{43}$')));
      final saved = await tokenClient(created.token).link.save([link('a')]);
      expect(saved.single.created, isTrue);

      final clients = await client.account.listClients();
      expect(clients, hasLength(1));
      final listed = clients.single;
      expect(listed.id, created.client.id);
      expect(listed.label, 'Chrome on Mac');
      expect(listed.lastUsedAt, isNotNull);
      expect(listed.revokedAt, isNull);
      expect(listed.toJson().toString(), isNot(contains(created.token)));
      expect(listed.toJson().keys.toSet(), {
        '__className__',
        'id',
        'label',
        'createdAt',
        'lastUsedAt',
      });

      await expectLater(client.account.createClient(''), refused);
      await expectLater(client.account.createClient('   '), refused);
      await expectLater(client.account.createClient('x' * 101), refused);
      expect(await client.account.listClients(), hasLength(1));
    },
  );

  test('M8-AC15: rotate and revoke', () async {
    final client = await browser(await signIn(306));
    final created = await client.account.createClient('Phone');
    final rotated = await client.account.rotateToken(created.client.id);
    expect(rotated.client.id, created.client.id);
    expect(rotated.token, isNot(created.token));
    await expectLater(
      tokenClient(created.token).link.list(null, 1),
      unauthenticated,
    );
    expect(
      (await tokenClient(rotated.token).link.list(null, 1)).links,
      isEmpty,
    );

    await client.account.revokeClient(created.client.id);
    await expectLater(
      tokenClient(rotated.token).link.list(null, 1),
      unauthenticated,
    );
    final listed = (await client.account.listClients()).single;
    expect(listed.revokedAt, isNotNull);
    await expectLater(client.account.rotateToken(created.client.id), refused);
  });

  test('M8-AC15: a client of another account is not found', () async {
    final ada = await browser(await signIn(307));
    final bob = await browser(await signIn(308));
    final adas = await ada.account.createClient('Ada laptop');
    await expectLater(bob.account.rotateToken(adas.client.id), refused);
    await expectLater(bob.account.revokeClient(adas.client.id), refused);
    expect(
      (await tokenClient(adas.token).link.list(null, 1)).links,
      isEmpty,
      reason: 'the token still works',
    );
    expect(await bob.account.listClients(), isEmpty);
  });

  test('M8-AC16: signOut ends the session', () async {
    final session = await signIn(309);
    await (await browser(session)).account.signOut();
    await expectLater((await browser(session)).account.me(), unauthenticated);
    final rows = await db((s) => server.WebSessionRow.db.count(s));
    expect(rows, 0);
  });

  group('M10-AC6: recentLinks', () {
    LinkData saved(String path, DateTime at, {DateTime? archivedAt}) =>
        LinkData(
          url: 'https://example.com/$path',
          normalizedUrl: 'https://example.com/$path',
          title: path,
          savedAt: at,
          tags: [],
          favorite: false,
          archivedAt: archivedAt,
          source: 'chromeExtension',
        );

    test('the newest links of the account, archived ones included', () async {
      final ada = await db(
        (session) async => Accounts(session).createClient(
          (await Accounts(
            session,
          ).findOrCreate(githubUserId: 311, githubLogin: 'user311')).id!,
          'Laptop',
        ),
      );
      final bob = await db(
        (session) async => Accounts(session).createClient(
          (await Accounts(
            session,
          ).findOrCreate(githubUserId: 312, githubLogin: 'user312')).id!,
          'Laptop',
        ),
      );
      final day = DateTime.utc(2026, 12, 1);
      await tokenClient(ada.token).link.save([
        saved('old', day),
        saved('new', day.add(const Duration(days: 2))),
        saved(
          'archived',
          day.add(const Duration(days: 1)),
          archivedAt: day.add(const Duration(days: 3)),
        ),
      ]);
      await tokenClient(bob.token).link.save([saved('bob', day)]);

      final client = await browser(await signIn(311));
      final all = await client.account.recentLinks(500);
      expect([for (final l in all) l.title], ['new', 'archived', 'old']);
      expect(all[1].archivedAt, isNotNull);
      final two = await client.account.recentLinks(2);
      expect([for (final l in two) l.title], ['new', 'archived']);
    });

    test('a limit outside 1 to 500 is refused', () async {
      final client = await browser(await signIn(313));
      for (final limit in [0, 501, -1]) {
        await expectLater(
          client.account.recentLinks(limit),
          throwsA(isA<InvalidListRequest>()),
          reason: '$limit',
        );
      }
    });

    test('no session or a wrong Origin gets 401', () async {
      final session = await signIn(314);
      await expectLater(
        (await browser(null)).account.recentLinks(10),
        unauthenticated,
      );
      await expectLater(
        (await browser(
          session,
          from: 'https://evil.example',
        )).account.recentLinks(10),
        unauthenticated,
      );
    });
  });

  group('M10-AC7: POST /auth/sign-out', () {
    Future<HttpClientResponse> signOut(String? cookie, String? from) async {
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      final request = await http.postUrl(
        Uri.parse('http://localhost:${pod.server.port}/auth/sign-out'),
      );
      request.followRedirects = false;
      if (cookie != null) {
        request.headers.add('cookie', 'atode_session=$cookie');
      }
      if (from != null) request.headers.add('origin', from);
      final response = await request.close();
      await response.drain<void>();
      return response;
    }

    test('ends the session and clears the cookie', () async {
      final session = await signIn(321);
      final response = await signOut(session, origin);
      expect(response.statusCode, HttpStatus.seeOther);
      expect(response.headers.value('location'), '/');
      final cleared = response.cookies.singleWhere(
        (c) => c.name == 'atode_session',
      );
      expect(cleared.value, isEmpty);
      expect(cleared.maxAge, 0);
      expect(cleared.httpOnly, isTrue);
      expect(cleared.secure, isTrue);
      await expectLater((await browser(session)).account.me(), unauthenticated);
    });

    test('a wrong or missing Origin gets 403 and keeps the session', () async {
      final session = await signIn(322);
      for (final from in ['https://evil.example', null]) {
        final response = await signOut(session, from);
        expect(response.statusCode, HttpStatus.forbidden, reason: '$from');
      }
      expect(
        (await (await browser(session)).account.me()).githubLogin,
        'user322',
      );
    });

    test('with no session it still clears the cookie', () async {
      final response = await signOut(null, origin);
      expect(response.statusCode, HttpStatus.seeOther);
      expect(response.cookies.single.maxAge, 0);
    });

    test('GET is refused', () async {
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      final request = await http.getUrl(
        Uri.parse('http://localhost:${pod.server.port}/auth/sign-out'),
      );
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
