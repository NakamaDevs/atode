@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart' show Serverpod, Session;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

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
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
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
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return client;
  }

  Matcher status(int code) => throwsA(
    isA<ServerpodClientHttpException>().having(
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
        // GH54-AC20: the session ends 30 days after its last use.
        now: DateTime.now().toUtc().subtract(const Duration(days: 30)),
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

    test(
      'GH54-AC15: the cleanup removes ended sessions, not a sign-in',
      () async {
        final now = DateTime.now().toUtc();
        await signIn(305, now: now.subtract(const Duration(days: 30)));
        await signIn(305, now: now);
        Future<int> count() =>
            db((session) => server.WebSessionRow.db.count(session));
        expect(await count(), 2);
        await db(cleanUp);
        expect(await count(), 1);
      },
    );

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

  group('GH69-AC3 to AC5: the archive of the web session', () {
    final day = DateTime.utc(2026, 12, 1);

    LinkData saved(String path, int days, {bool archived = false}) => LinkData(
      url: 'https://example.com/$path',
      normalizedUrl: 'https://example.com/$path',
      title: path,
      savedAt: day.add(Duration(days: days)),
      tags: [],
      favorite: false,
      archivedAt: archived ? day.add(const Duration(days: 9)) : null,
      source: 'chromeExtension',
    );

    String key(String path) => 'https://example.com/$path';

    /// An account (GitHub user [githubUserId]) and a token client of it,
    /// with archived links a1 to a3, live links l1 and l2, and a deleted
    /// archived link d1.
    Future<Client> seeded(int githubUserId) async {
      final client = await db(
        (session) async => Accounts(session).createClient(
          (await Accounts(session).findOrCreate(
            githubUserId: githubUserId,
            githubLogin: 'user$githubUserId',
          )).id!,
          'Laptop',
        ),
      );
      final token = tokenClient(client.token);
      await token.link.save([
        saved('a1', 1, archived: true),
        saved('a2', 3, archived: true),
        saved('a3', 2, archived: true),
        saved('l1', 4),
        saved('l2', 5),
        saved('d1', 6, archived: true),
      ]);
      final d1 = saved('d1', 6, archived: true);
      await token.link.update([
        LinkStateData(
          link: d1,
          readChangedAt: d1.savedAt,
          archivedChangedAt: d1.archivedAt!,
          tagsChangedAt: d1.savedAt,
          favoriteChangedAt: d1.savedAt,
          deletedAt: day.add(const Duration(days: 10)),
        ),
      ]);
      return token;
    }

    test('archivedLinks gives the archived links, newest first', () async {
      await seeded(321);
      final client = await browser(await signIn(321));
      final all = await client.account.archivedLinks(0, 500);
      expect([for (final l in all) l.title], ['a2', 'a3', 'a1']);
      final page = await client.account.archivedLinks(1, 1);
      expect([for (final l in page) l.title], ['a3']);
      for (final (offset, limit) in [(0, 0), (0, 501), (-1, 10)]) {
        await expectLater(
          client.account.archivedLinks(offset, limit),
          throwsA(isA<InvalidListRequest>()),
          reason: '$offset, $limit',
        );
      }
    });

    group('GH69-AC18: archivedPage', () {
      Future<List<String>> pages(Client client, int limit) async {
        final titles = <String>[];
        String? cursor;
        while (true) {
          final page = await client.account.archivedPage(cursor, limit);
          titles.addAll([for (final l in page.links) l.title]);
          if (!page.hasMore) return titles;
          cursor = page.cursor;
        }
      }

      test('gives each archived link once, newest archive first', () async {
        final token = await seeded(331);
        // b2 is archived after the others, so it comes first. a1 to a3
        // have one archive time, so the row id decides: newest row first.
        await token.link.save([
          LinkData(
            url: key('b2'),
            normalizedUrl: key('b2'),
            title: 'b2',
            savedAt: day,
            tags: [],
            favorite: false,
            archivedAt: day.add(const Duration(days: 9, microseconds: 7)),
            source: 'chromeExtension',
          ),
        ]);
        final client = await browser(await signIn(331));
        final one = await client.account.archivedPage(null, 500);
        expect([for (final l in one.links) l.title], ['b2', 'a3', 'a2', 'a1']);
        expect(one.hasMore, isFalse);
        expect(await pages(client, 1), ['b2', 'a3', 'a2', 'a1']);
        expect(await pages(client, 3), ['b2', 'a3', 'a2', 'a1']);
      });

      test('a delete between two pages skips no row', () async {
        await seeded(332);
        final client = await browser(await signIn(332));
        final first = await client.account.archivedPage(null, 1);
        expect([for (final l in first.links) l.title], ['a3']);
        await client.account.deleteArchivedLinks([key('a3')]);
        final rest = await client.account.archivedPage(first.cursor, 500);
        expect([for (final l in rest.links) l.title], ['a2', 'a1']);
        expect(rest.hasMore, isFalse);
      });

      test('a bad cursor or limit, or no session, is refused', () async {
        await seeded(333);
        final client = await browser(await signIn(333));
        for (final (cursor, limit) in [
          (null, 0),
          (null, 501),
          ('not a cursor', 10),
          ('', 10),
          // A negative id, a time that is not a number, another prefix.
          ('YXJjaGl2ZWQ6MTc2NTAwMDAwMDAwMDAwMDotNA', 10),
          ('YXJjaGl2ZWQ6eDox', 10),
          ('Y2hhbmdlczoxMg', 10),
        ]) {
          await expectLater(
            client.account.archivedPage(cursor, limit),
            throwsA(isA<InvalidListRequest>()),
            reason: '$cursor, $limit',
          );
        }
        await expectLater(
          (await browser(null)).account.archivedPage(null, 10),
          unauthenticated,
        );
      });
    });

    test(
      'deleteArchivedLinks makes tombstones of archived links only',
      () async {
        final token = await seeded(322);
        final before = await token.link.changes(null, 500);
        final client = await browser(await signIn(322));

        final deleted = await client.account.deleteArchivedLinks([
          key('a1'),
          key('a2'),
          key('l1'),
          key('d1'),
          key('unknown'),
        ]);

        expect(deleted.toSet(), {key('a1'), key('a2')});
        expect(
          [for (final l in await client.account.archivedLinks(0, 500)) l.title],
          ['a3'],
        );
        final live = await token.link.list(null, 500);
        expect({for (final l in live.links) l.title}, {'a3', 'l1', 'l2'});
        final after = await token.link.changes(before.cursor, 500);
        expect(
          {
            for (final s in after.states)
              if (s.deletedAt != null) s.link.title,
          },
          {'a1', 'a2'},
        );
        expect(after.states, hasLength(2));
        final rows = await db(
          (session) => server.LinkRow.db.find(
            session,
            where: (t) => t.normalizedUrl.inSet({key('a1'), key('a2')}),
          ),
        );
        expect(rows, hasLength(2));
        expect(rows.every((r) => r.deletedAt != null), isTrue);
      },
    );

    test('a request with no session or with 101 keys is refused', () async {
      await seeded(323);
      await expectLater(
        (await browser(null)).account.deleteArchivedLinks([key('a1')]),
        unauthenticated,
      );
      final client = await browser(await signIn(323));
      await expectLater(
        client.account.deleteArchivedLinks([
          for (var i = 0; i < 101; i++) key('x$i'),
        ]),
        throwsA(isA<InvalidUpdateRequest>()),
      );
      expect(await client.account.archivedLinks(0, 500), hasLength(3));
    });
  });

  group('M10-AC7: POST /auth/sign-out', () {
    Future<HttpClientResponse> signOut(String? cookie, String? from) async {
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      final request = await http.postUrl(serverUri(pod, '/auth/sign-out'));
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
      final request = await http.getUrl(serverUri(pod, '/auth/sign-out'));
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('passkeys of the account (GH-53)', () {
    /// A passkey account with [count] passkeys, and its session.
    Future<String> passkeyAccount(int count) => db((session) async {
      final account = await server.AccountRow.db.insertRow(
        session,
        server.AccountRow(
          createdAt: DateTime.now().toUtc(),
          displayName: 'Ada',
          userHandle: 'handle-${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      for (var i = 0; i < count; i++) {
        await server.PasskeyRow.db.insertRow(
          session,
          server.PasskeyRow(
            accountId: account.id!,
            credentialId: 'credential-$i-${account.id}',
            publicKey: 'key',
            algorithm: -7,
            signCount: 0,
            backupEligible: true,
            backupState: i == 0,
            label: 'Key $i',
            createdAt: DateTime.utc(2026, 12, 1 + i),
          ),
        );
      }
      return WebSessions(session).create(account.id!);
    });

    test('GH53-AC15 me names a passkey account, and the list holds no '
        'key', () async {
      final client = await browser(await passkeyAccount(2));
      final me = await client.account.me();
      expect(me.displayName, 'Ada');
      expect(me.hasGitHub, isFalse);
      expect(me.githubLogin, '');
      final passkeys = await client.account.listPasskeys();
      expect(passkeys.map((p) => p.label), ['Key 0', 'Key 1']);
      expect(passkeys.map((p) => p.synced), [true, false]);
      expect(passkeys.first.toJson().keys, isNot(contains('publicKey')));
      expect(passkeys.first.toJson().keys, isNot(contains('credentialId')));
    });

    test('GH53-AC15 a GitHub account has hasGitHub and no passkey', () async {
      final client = await browser(await signIn(401));
      final me = await client.account.me();
      expect(me.hasGitHub, isTrue);
      expect(await client.account.listPasskeys(), isEmpty);
    });

    test('GH53-AC15 rename and delete, but not the last passkey', () async {
      final client = await browser(await passkeyAccount(2));
      final passkeys = await client.account.listPasskeys();
      final renamed = await client.account.renamePasskey(
        passkeys.first.id,
        '  Phone  ',
      );
      expect(renamed.label, 'Phone');
      await expectLater(
        client.account.renamePasskey(passkeys.first.id, ' '),
        throwsA(isA<InvalidPasskeyRequest>()),
      );
      await client.account.deletePasskey(passkeys.first.id);
      await expectLater(
        client.account.deletePasskey(passkeys.last.id),
        throwsA(
          isA<InvalidPasskeyRequest>().having(
            (e) => e.message,
            'message',
            contains('only way to sign in'),
          ),
        ),
      );
      expect(await client.account.listPasskeys(), hasLength(1));
    });

    test('GH53-AC15 a passkey of another account is not found', () async {
      final mine = await browser(await passkeyAccount(2));
      final other = await browser(await passkeyAccount(2));
      final theirs = (await other.account.listPasskeys()).first.id;
      await expectLater(
        mine.account.deletePasskey(theirs),
        throwsA(isA<InvalidPasskeyRequest>()),
      );
      await expectLater(
        mine.account.renamePasskey(theirs, 'Mine'),
        throwsA(isA<InvalidPasskeyRequest>()),
      );
      expect(await other.account.listPasskeys(), hasLength(2));
    });

    test('GH53-AC17 a new recovery code ends the old one', () async {
      final client = await browser(await passkeyAccount(1));
      final first = await client.account.newRecoveryCode();
      final second = await client.account.newRecoveryCode();
      expect(first, matches(r'^([A-Z2-9]{5}-){3}[A-Z2-9]{5}$'));
      expect(second, isNot(first));
      expect(await db(server.RecoveryCodeRow.db.count), 1);
    });

    test('GH53-AC15 the passkey calls need a session and the Origin', () async {
      final session = await passkeyAccount(1);
      await expectLater(
        (await browser(null)).account.listPasskeys(),
        unauthenticated,
      );
      await expectLater(
        (await browser(
          session,
          from: 'https://evil.example',
        )).account.newRecoveryCode(),
        unauthenticated,
      );
    });
  });
}
