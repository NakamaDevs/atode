@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session, UuidValue;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

/// Account deletion: a signed-in person deletes the account and all its
/// data, after typing the account name. All data here is synthetic.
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

  Future<Client> browser(String? session, {String? from}) async {
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = session
      ..origin = from ?? origin;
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

  final unauthenticated = throwsA(
    isA<ServerpodClientHttpException>().having(
      (e) => e.statusCode,
      'statusCode',
      HttpStatus.unauthorized,
    ),
  );
  final refused = throwsA(isA<InvalidClientRequest>());

  LinkData link(String path) => LinkData(
    url: 'https://example.test/$path',
    normalizedUrl: 'https://example.test/$path',
    title: 'Synthetic $path',
    savedAt: DateTime.utc(2026, 12, 7),
    tags: ['synthetic'],
    favorite: false,
    source: 'chromeExtension',
  );

  /// One synthetic account with a row in every table that can hold its
  /// data. Returns the account, a web session cookie, and a device token.
  Future<({UuidValue id, String cookie, String token})> fill(
    int githubUserId,
  ) async {
    final made = await db((session) async {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: githubUserId,
        githubLogin: 'user$githubUserId',
      );
      final id = account.id!;
      final client = await accounts.createClient(id, 'Synthetic laptop');
      final cookie = await WebSessions(session).create(id);
      await WebSessions(session).create(id);
      final now = DateTime.now().toUtc();
      await server.AccountRow.db.updateRow(
        session,
        account.copyWith(email: 'u$githubUserId@example.test'),
        columns: (t) => [t.email],
      );
      await server.PasskeyRow.db.insertRow(
        session,
        server.PasskeyRow(
          accountId: id,
          credentialId: 'cred-$githubUserId',
          publicKey: 'key',
          algorithm: -7,
          signCount: 0,
          backupEligible: false,
          backupState: false,
          label: 'Synthetic key',
          createdAt: now,
        ),
      );
      await server.RecoveryCodeRow.db.insertRow(
        session,
        server.RecoveryCodeRow(
          accountId: id,
          codeHash: hashToken('recovery-$githubUserId'),
          createdAt: now,
        ),
      );
      await server.EmailVerificationRow.db.insertRow(
        session,
        server.EmailVerificationRow(
          accountId: id,
          email: 'new$githubUserId@example.test',
          codeHash: hashToken('verify-$githubUserId'),
          createdAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
        ),
      );
      await server.EmailSendRow.db.insertRow(
        session,
        server.EmailSendRow(accountId: id, kind: 'verify', createdAt: now),
      );
      await server.BackupReportRow.db.insertRow(
        session,
        server.BackupReportRow(
          clientId: client.client.id!,
          accountId: id,
          device: 'desktop-macos',
          at: now,
          ok: true,
          linkCount: 2,
          appVersion: '0.0.0',
          formatVersion: 1,
          receivedAt: now,
        ),
      );
      await server.AuthChallengeRow.db.insertRow(
        session,
        server.AuthChallengeRow(
          challengeHash: hashToken('challenge-$githubUserId'),
          purpose: 'sign-in',
          accountId: id,
          createdAt: now,
        ),
      );
      await server.AuthorizationRequestRow.db.insertRow(
        session,
        server.AuthorizationRequestRow(
          cookieHash: hashToken('authz-$githubUserId'),
          clientKind: 'cli',
          redirectUri: 'http://127.0.0.1:1/callback',
          state: 's',
          codeChallenge: 'c',
          label: 'Synthetic',
          accountId: id,
          createdAt: now,
        ),
      );
      await server.InviteRow.db.insertRow(
        session,
        server.InviteRow(
          codeHash: hashToken('used-invite-$githubUserId'),
          note: 'Synthetic',
          accountId: id,
          createdAt: now,
          expiresAt: now.add(const Duration(days: 1)),
          usedAt: now,
        ),
      );
      await server.InviteRow.db.insertRow(
        session,
        server.InviteRow(
          codeHash: hashToken('open-invite-$githubUserId'),
          note: 'Synthetic',
          createdBy: id,
          createdAt: now,
          expiresAt: now.add(const Duration(days: 1)),
        ),
      );
      return (id: id, cookie: cookie, token: client.token);
    });
    // Links through the API, so the store writes them as a client does.
    await tokenClient(made.token).link
        .save([link('a$githubUserId'), link('b')]);
    await db((session) async {
      final row = await server.LinkRow.db.findFirstRow(
        session,
        where: (t) =>
            t.accountId.equals(made.id) &
            t.normalizedUrl.equals('https://example.test/b'),
      );
      await server.ArticleRow.db.insertRow(
        session,
        server.ArticleRow(
          linkId: row!.id!,
          markdown: '# Synthetic article',
          source: 'synthetic',
          sha256: 'x',
          bytes: 19,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await session.db.unsafeExecute(
        'UPDATE link SET "customAttributes" = '
        '\'{"atode": {"note": "Synthetic note"}}\'::jsonb '
        'WHERE id = ${row.id}',
      );
    });
    return made;
  }

  /// The rows that name [id] in each table that can hold account data.
  Future<Map<String, int>> rowsOf(UuidValue id) => db((session) async {
    const byAccount = {
      'account': 'id',
      'client': '"accountId"',
      'link': '"accountId"',
      'web_session': '"accountId"',
      'passkey': '"accountId"',
      'recovery_code': '"accountId"',
      'email_send': '"accountId"',
      'email_verification': '"accountId"',
      'backup_report': '"accountId"',
      'auth_challenge': '"accountId"',
      'authorization_request': '"accountId"',
      'invite': '"accountId"',
    };
    final counts = <String, int>{};
    for (final MapEntry(key: table, value: column) in byAccount.entries) {
      final result = await session.db.unsafeQuery(
        'SELECT count(*) FROM $table WHERE $column = \'$id\'',
      );
      counts[table] = result.first[0]! as int;
    }
    Future<int> count(String sql) async =>
        (await session.db.unsafeQuery(sql)).first[0]! as int;
    final clients = 'SELECT id FROM client WHERE "accountId" = \'$id\'';
    counts['api_token'] = await count(
      'SELECT count(*) FROM api_token WHERE "clientId" IN ($clients)',
    );
    counts['article'] = await count(
      'SELECT count(*) FROM article WHERE "linkId" IN '
      '(SELECT id FROM link WHERE "accountId" = \'$id\')',
    );
    counts['invite createdBy'] = await count(
      'SELECT count(*) FROM invite WHERE "createdBy" = \'$id\'',
    );
    return counts;
  });

  group('the request must be signed in and confirmed', () {
    test(
      'no session, or a wrong Origin, gets 401 and deletes nothing',
      () async {
        final a = await fill(801);
        await expectLater(
          (await browser(null)).account.deleteAccount('user801'),
          unauthenticated,
        );
        await expectLater(
          (await browser(
            a.cookie,
            from: 'https://evil.example',
          )).account.deleteAccount('user801'),
          unauthenticated,
        );
        expect((await rowsOf(a.id))['account'], 1);
        expect((await rowsOf(a.id))['link'], 2);
      },
    );

    test('a device token cannot delete the account', () async {
      final a = await fill(802);
      await expectLater(
        tokenClient(a.token).account.deleteAccount('user802'),
        unauthenticated,
      );
      expect((await rowsOf(a.id))['account'], 1);
    });

    test('a wrong confirmation is refused and deletes nothing', () async {
      final a = await fill(803);
      final client = await browser(a.cookie);
      for (final typed in ['', 'user80', 'USER803', ' user803x', 'user804']) {
        await expectLater(
          client.account.deleteAccount(typed),
          refused,
          reason: typed,
        );
      }
      final rows = await rowsOf(a.id);
      expect(rows['account'], 1);
      expect(rows['link'], 2);
      expect(rows['passkey'], 1);
    });
  });

  group('GH105-AC6: a fresh sign-in', () {
    Future<String> sessionFrom(UuidValue id, Duration age) => db(
      (session) =>
          WebSessions(session)
              .create(id, now: DateTime.now().toUtc().subtract(age)),
    );

    test('an old session is refused and deletes nothing', () async {
      final a = await fill(805);
      final cookie = await sessionFrom(
        a.id,
        freshSignInLimit + const Duration(seconds: 5),
      );
      final client = await browser(cookie);
      expect((await client.account.me()).freshSignIn, isFalse);
      await expectLater(
        client.account.deleteAccount('user805'),
        throwsA(isA<FreshSignInRequired>()),
      );
      expect((await rowsOf(a.id))['link'], 2);
    });

    test('a use of an old session does not make it fresh', () async {
      final a = await fill(806);
      final cookie = await sessionFrom(a.id, const Duration(days: 2));
      final client = await browser(cookie);
      // This use moves `lastUsedAt` (GH54-AC19).
      await client.account.me();
      await expectLater(
        client.account.deleteAccount('user806'),
        throwsA(isA<FreshSignInRequired>()),
      );
      expect((await rowsOf(a.id))['account'], 1);
    });

    test('a session inside the limit deletes', () async {
      final a = await fill(807);
      final cookie = await sessionFrom(
        a.id,
        freshSignInLimit - const Duration(seconds: 30),
      );
      final client = await browser(cookie);
      expect((await client.account.me()).freshSignIn, isTrue);
      await client.account.deleteAccount('user807');
      expect((await rowsOf(a.id))['account'], 0);
    });
  });

  group('GH105-AC11: writes during a deletion', () {
    test('every writer stops, and no row stays', () async {
      for (var round = 0; round < 5; round++) {
        final a = await fill(830 + round);
        final name = 'user${830 + round}';
        final codes = <int>{};
        var deleted = false;
        var late = 0;
        Future<void> writer(Future<void> Function(int i) call) async {
          for (var i = 0; i < 2000; i++) {
            final after = deleted;
            try {
              await call(i);
              if (after) late++;
            } on ServerpodClientHttpException catch (e) {
              codes.add(e.statusCode);
              return;
            }
          }
          fail('The writer never got a refusal.');
        }

        final device = tokenClient(a.token);
        final state = (await device.link.recent(1)).states.single;
        final writers = [
          for (var w = 0; w < 3; w++)
            writer((i) => device.link.save([link('w$w-$i')])),
          writer((i) => device.link.update([state])),
          writer(
            (i) => device.article.put([
              ArticleUpdate(
                normalizedUrl: 'https://example.test/b',
                markdown: 'Text $i',
                source: 'synthetic',
              ),
            ], false),
          ),
          writer(
            (i) => device.backup.report(
              BackupReportData(
                device: 'desktop-macos',
                at: DateTime.now().toUtc(),
                ok: false,
                linkCount: 1,
                error: 'Synthetic',
                appVersion: '0.0.0',
                formatVersion: 1,
              ),
            ),
          ),
        ];
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await (await browser(a.cookie)).account.deleteAccount(name);
        deleted = true;
        await Future.wait(writers);

        // A 500 would mean that only a foreign key stopped the write.
        expect(codes, {HttpStatus.unauthorized});
        expect(late, 0);
        expect((await rowsOf(a.id)).values.toSet(), {0});
      }
    });

    test('a write that waits for the lock gets 401', () async {
      final a = await fill(840);
      final gate = Completer<void>();
      final held = Completer<void>();
      final blocker = db(
        (session) => PostgresLinkStore.writeLocked(session, (_) async {
          held.complete();
          await gate.future;
        }),
      );
      await held.future;
      final client = await browser(a.cookie);
      final deletion = client.account.deleteAccount('user840');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final save = expectLater(
        tokenClient(a.token).link.save([link('late')]),
        unauthenticated,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      gate.complete();
      await blocker;
      await deletion;
      await save;
      expect((await rowsOf(a.id)).values.toSet(), {0});
    });

    test('a deadlock with a sign-in does not stop the deletion', () async {
      final a = await fill(842);
      final locked = Completer<void>();
      // As a recovery does: it holds the invite, then needs the account.
      final signIn = db(
        (session) => session.db.transaction((transaction) async {
          // The other side gives up first, so the deletion is the victim.
          await session.db.unsafeExecute(
            "SET LOCAL deadlock_timeout = '20s'",
            transaction: transaction,
          );
          await session.db.unsafeExecute(
            'UPDATE invite SET note = note WHERE "accountId" = \'${a.id}\'',
            transaction: transaction,
          );
          locked.complete();
          await Future<void>.delayed(const Duration(milliseconds: 400));
          await session.db.unsafeExecute(
            'SELECT 1 FROM account WHERE id = \'${a.id}\' FOR KEY SHARE',
            transaction: transaction,
          );
        }),
      );
      await locked.future;
      await (await browser(a.cookie)).account.deleteAccount('user842');
      await signIn;
      expect((await rowsOf(a.id)).values.toSet(), {0});
    });

    test('the cleanup takes a row with no foreign key', () async {
      final a = await fill(841);
      await (await browser(a.cookie)).account.deleteAccount('user841');
      await db(
        (session) => server.AuthChallengeRow.db.insertRow(
          session,
          server.AuthChallengeRow(
            challengeHash: hashToken('late'),
            purpose: 'register',
            accountId: a.id,
            createdAt: DateTime.now().toUtc(),
          ),
        ),
      );
      await db(cleanUp);
      expect((await rowsOf(a.id))['auth_challenge'], 0);
    });
  });

  group('the deletion removes the account and all its data', () {
    test('every row of the account goes, and other accounts stay', () async {
      final a = await fill(811);
      final b = await fill(812);
      final before = await rowsOf(a.id);
      expect(
        before.values.every((count) => count > 0),
        isTrue,
        reason: '$before',
      );
      final other = await rowsOf(b.id);

      // Spaces around the name are not part of it.
      await (await browser(a.cookie)).account.deleteAccount(' user811 ');

      expect((await rowsOf(a.id)).values.toSet(), {
        0,
      }, reason: '${await rowsOf(a.id)}');
      expect(await rowsOf(b.id), other);
      // The other account still works, with the same shared URL.
      final page = await tokenClient(b.token).link.recent(10);
      expect(page.states, hasLength(2));
    });

    test('the web sessions and the device tokens stop at once', () async {
      final a = await fill(813);
      await (await browser(a.cookie)).account.deleteAccount('user813');
      await expectLater(
        (await browser(a.cookie)).account.me(),
        unauthenticated,
      );
      await expectLater(tokenClient(a.token).link.recent(10), unauthenticated);
    });

    test(
      'a new sign-in of the same person makes a new, empty account',
      () async {
        final a = await fill(814);
        await (await browser(a.cookie)).account.deleteAccount('user814');
        final again = await db(
          (session) =>
              Accounts(session)
                  .findOrCreate(githubUserId: 814, githubLogin: 'user814'),
        );
        expect(again.id, isNot(a.id));
        expect(again.email, isNull);
        expect((await rowsOf(again.id!))['link'], 0);
      },
    );

    test('a passkey account confirms with its display name', () async {
      final id = await db((session) async {
        final row = await server.AccountRow.db.insertRow(
          session,
          server.AccountRow(
            createdAt: DateTime.now().toUtc(),
            userHandle: 'synthetic-handle',
            displayName: 'Synthetic Person',
          ),
        );
        return row.id!;
      });
      final cookie = await db((session) => WebSessions(session).create(id));
      final client = await browser(cookie);
      await expectLater(client.account.deleteAccount('user'), refused);
      await client.account.deleteAccount('Synthetic Person');
      expect((await rowsOf(id))['account'], 0);
    });
  });

  test('the account of the server token cannot be deleted here', () async {
    final a = await fill(821);
    await db((session) async {
      final client = await server.ClientRow.db.findFirstRow(
        session,
        where: (t) => t.accountId.equals(a.id),
      );
      await server.ClientRow.db.updateRow(
        session,
        client!.copyWith(seedHash: hashToken('seed')),
        columns: (t) => [t.seedHash],
      );
    });
    await expectLater(
      (await browser(a.cookie)).account.deleteAccount('user821'),
      throwsA(
        isA<InvalidClientRequest>().having(
          (e) => e.message,
          'message',
          contains('server token'),
        ),
      ),
    );
    expect((await rowsOf(a.id))['account'], 1);
  });
}
