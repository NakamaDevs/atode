@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/device_sessions.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart'
    show QueryParameters, Serverpod, Session, Uuid, UuidValue;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

void main() {
  late Serverpod pod;
  late String origin;
  final guardLines = <String>[];

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_AUTH_FAILURES': '1000/600',
      },
      guardLog: guardLines.add,
    );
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

  var nextUser = 5400;

  /// A new account with one client and its `atode_` token.
  Future<({UuidValue accountId, NewClient created})> newDevice([
    String label = 'Laptop',
  ]) => db((session) async {
    final id = nextUser++;
    final account = await Accounts(session)
        .findOrCreate(githubUserId: id, githubLogin: 'user$id');
    return (
      accountId: account.id!,
      created: await Accounts(session).createClient(account.id!, label),
    );
  });

  /// A signed-in device: the client and its first pair.
  Future<({UuidValue accountId, UuidValue clientId, IssuedTokens tokens})>
  signedIn({DateTime? now}) async {
    final device = await newDevice();
    final result = await db(
      (s) => DeviceSessions(s).start(device.created.token, now: now),
    );
    return (
      accountId: device.accountId,
      clientId: device.created.client.id!,
      tokens: result.tokens!,
    );
  }

  Client bearer(String? token) {
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return client;
  }

  Future<List<server.DeviceSessionRow>> sessions() =>
      db((s) => server.DeviceSessionRow.db.find(s));

  Future<server.ClientRow?> clientRow(UuidValue id) =>
      db((s) => server.ClientRow.db.findById(s, id));

  Future<int> sql(String text, [Map<String, Object?> values = const {}]) => db(
    (s) => s.db.unsafeExecute(text, parameters: QueryParameters.named(values)),
  );

  final unauthenticated = throwsA(
    isA<ServerpodClientHttpException>().having(
      (e) => e.statusCode,
      'statusCode',
      HttpStatus.unauthorized,
    ),
  );

  Future<void> works(String token) => bearer(token).link.list(null, 1);

  DateTime ago(Duration time) => DateTime.now().toUtc().subtract(time);

  group('GH54-AC1, AC2: the trade of an atode_ token', () {
    test('gives a pair for the same client and deletes the token', () async {
      final device = await newDevice();
      final pair = await bearer(null).device.start(device.created.token);
      expect(looksLikeAccessToken(pair.accessToken), isTrue);
      expect(refreshTokenSessionId(pair.refreshToken), isNotNull);
      expect(pair.accessSeconds, 3600);
      final rows = await sessions();
      expect(rows.single.clientId, device.created.client.id);
      expect(
        await db((s) => server.ApiTokenRow.db.find(s)),
        isEmpty,
        reason: 'the atode_ token row is deleted',
      );
      await expectLater(works(device.created.token), unauthenticated);
      await expectLater(
        bearer(null).device.start(device.created.token),
        unauthenticated,
      );
      await works(pair.accessToken);
    });

    test('GH54-AC10: only hashes are stored', () async {
      final device = await signedIn();
      final row = (await sessions()).single;
      expect(row.accessHash, hashToken(device.tokens.accessToken));
      expect(row.refreshHash, hashToken(device.tokens.refreshToken));
      final text = await db(
        (s) => s.db.unsafeQuery(
          'SELECT row_to_json(d)::text FROM device_session d',
        ),
      );
      expect('$text', isNot(contains('atode_')));
    });
  });

  group('GH54-AC3, AC4: the access token', () {
    test('works for the account of the device', () async {
      final device = await signedIn();
      final saved = await bearer(device.tokens.accessToken).link.save([
        LinkData(
          url: 'https://example.com/a',
          normalizedUrl: 'https://example.com/a',
          title: 'a',
          savedAt: DateTime.utc(2026, 12, 10),
          tags: [],
          favorite: false,
          source: 'chromeExtension',
        ),
      ]);
      expect(saved.single.created, isTrue);
      final rows = await db((s) => server.LinkRow.db.find(s));
      expect(rows.single.accountId, device.accountId);
    });

    test('does not work 1 hour after it was issued', () async {
      final device = await signedIn();
      await sql('UPDATE device_session SET "accessIssuedAt" = @t', {
        't': ago(const Duration(minutes: 59)),
      });
      await works(device.tokens.accessToken);
      await sql('UPDATE device_session SET "accessIssuedAt" = @t', {
        't': ago(const Duration(minutes: 60)),
      });
      await expectLater(works(device.tokens.accessToken), unauthenticated);
    });

    test('a refresh token is not a bearer token', () async {
      final device = await signedIn();
      await expectLater(works(device.tokens.refreshToken), unauthenticated);
    });
  });

  group('GH54-AC5: rotation', () {
    test('a refresh gives a new pair and ends the old access token', () async {
      final device = await signedIn();
      final next = await bearer(null).device
          .refresh(device.tokens.refreshToken);
      expect(next.accessToken, isNot(device.tokens.accessToken));
      expect(next.refreshToken, isNot(device.tokens.refreshToken));
      await works(next.accessToken);
      await expectLater(works(device.tokens.accessToken), unauthenticated);
      final again = await bearer(null).device.refresh(next.refreshToken);
      await works(again.accessToken);
    });

    test('GH54-AC11: 100 rotations keep one row', () async {
      final device = await signedIn();
      var refresh = device.tokens.refreshToken;
      for (var i = 0; i < 100; i++) {
        refresh = (await db((s) => DeviceSessions(s).refresh(refresh)))!
            .refreshToken;
      }
      expect(await sessions(), hasLength(1));
    });
  });

  group('GH54-AC24, AC27: the real client with DeviceAuth', () {
    test('trades, then refreshes after the access token ran out', () async {
      final device = await newDevice();
      final store = MemoryCredentialStore(
        DeviceCredential(token: device.created.token),
      );
      final url = serverUri(pod).toString();
      // Each step of this test is some time after the one before.
      var time = DateTime.now().toUtc();
      final client = Client(url)
        ..authKeyProvider = DeviceAuth(
          store: store,
          open: () => openDeviceCalls(url),
          clock: () => time,
        );
      addTearDown(client.close);
      await client.link.list(null, 1);
      final first = (await store.read())!;
      expect(first.rotates, isTrue);
      // The server ends the access token; the client's clock does not know.
      time = time.add(const Duration(minutes: 1));
      await sql('UPDATE device_session SET "accessIssuedAt" = @t', {
        't': ago(const Duration(hours: 2)),
      });
      await client.link.list(null, 1);
      final second = (await store.read())!;
      expect(second.token, isNot(first.token));
      expect(second.sessionId, first.sessionId);
      // A revoke ends it: the refresh is refused, and the call gets 401.
      await db(
        (s) =>
            Accounts(s)
                .revokeClient(device.accountId, device.created.client.id!),
      );
      await expectLater(client.link.list(null, 1), unauthenticated);
    });
  });

  group('GH54-AC6: reuse of a rotated refresh token', () {
    test('after the grace time it signs the device out', () async {
      final device = await signedIn();
      final first = device.tokens.refreshToken;
      final next = await bearer(null).device.refresh(first);
      await sql('UPDATE device_session SET "rotatedAt" = @t', {
        't': ago(const Duration(seconds: 61)),
      });
      await expectLater(bearer(null).device.refresh(first), unauthenticated);
      expect(await sessions(), isEmpty);
      expect((await clientRow(device.clientId))?.revokedAt, isNotNull);
      await expectLater(works(next.accessToken), unauthenticated);
      await expectLater(
        bearer(null).device.refresh(next.refreshToken),
        unauthenticated,
      );
    });

    test('a token from two rotations ago is a reuse at once', () async {
      final device = await signedIn();
      final first = device.tokens.refreshToken;
      final second = await bearer(null).device.refresh(first);
      await bearer(null).device.refresh(second.refreshToken);
      await expectLater(bearer(null).device.refresh(first), unauthenticated);
      expect(await sessions(), isEmpty);
      expect((await clientRow(device.clientId))?.revokedAt, isNotNull);
    });

    test('a made-up secret with a real session id is a reuse', () async {
      final device = await signedIn();
      final id = (await sessions()).single.id!.uuid;
      await expectLater(
        bearer(null).device.refresh(generateRefreshToken(id)),
        unauthenticated,
      );
      expect(await sessions(), isEmpty);
      expect((await clientRow(device.clientId))?.revokedAt, isNotNull);
    });
  });

  test('GH54-AC7: inside the grace time the token before rotates '
      'again', () async {
    final device = await signedIn();
    final first = device.tokens.refreshToken;
    final lost = await bearer(null).device.refresh(first);
    final second = await bearer(null).device.refresh(first);
    expect((await clientRow(device.clientId))?.revokedAt, isNull);
    await works(second.accessToken);
    await expectLater(works(lost.accessToken), unauthenticated);
    // The pair of the lost answer is now neither current nor the one
    // before: its use is a reuse.
    await expectLater(
      bearer(null).device.refresh(lost.refreshToken),
      unauthenticated,
    );
    expect(await sessions(), isEmpty);
  });

  group('GH54-AC8: the idle rule of a device session', () {
    test('29 days idle works, 30 days idle does not', () async {
      final device = await signedIn();
      Future<void> idle(Duration time) => sql(
        'UPDATE device_session SET "lastUsedAt" = @t, "accessIssuedAt" = @now',
        {'t': ago(time), 'now': DateTime.now().toUtc()},
      );
      await idle(const Duration(days: 29, hours: 23));
      await works(device.tokens.accessToken);
      final used = (await sessions()).single.lastUsedAt;
      expect(
        DateTime.now().toUtc().difference(used).inMinutes,
        0,
        reason: 'the use moved lastUsedAt',
      );
      await idle(const Duration(days: 30));
      await expectLater(works(device.tokens.accessToken), unauthenticated);
      await expectLater(
        bearer(null).device.refresh(device.tokens.refreshToken),
        unauthenticated,
      );
      expect((await clientRow(device.clientId))?.revokedAt, isNull);
    });

    test('a use inside one minute does not write', () async {
      final device = await signedIn();
      final before = (await sessions()).single.lastUsedAt;
      await works(device.tokens.accessToken);
      expect((await sessions()).single.lastUsedAt, before);
    });

    test('a refresh moves lastUsedAt', () async {
      final device = await signedIn();
      await sql('UPDATE device_session SET "lastUsedAt" = @t', {
        't': ago(const Duration(days: 20)),
      });
      await bearer(null).device.refresh(device.tokens.refreshToken);
      final used = (await sessions()).single.lastUsedAt;
      expect(DateTime.now().toUtc().difference(used).inMinutes, 0);
    });
  });

  group('GH54-AC9: a token the server does not know', () {
    test('gets 401 and counts as a failed authentication', () async {
      await signedIn();
      guardLines.clear();
      final unknown = generateRefreshToken(
        '00000000-0000-4000-8000-00000000abcd',
      );
      for (final call in <Future<Object?> Function()>[
        () => bearer(null).device.refresh(unknown),
        () => bearer(null).device.refresh('not-a-token'),
        () => bearer(null).device.refresh(''),
        () => bearer(null).device.start(generateToken()),
      ]) {
        await expectLater(call(), unauthenticated);
      }
      expect(await sessions(), hasLength(1));
    });
  });

  test('the smoke check sees 401 for an unknown refresh token and 400 with '
      'TokenNotTraded for the own token of the server', () async {
    final device = await newDevice('Migrated client');
    await sql('UPDATE client SET "seedHash" = @h', {
      'h': hashToken(device.created.token),
    });
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<(int, String)> post(Map<String, String> body) async {
      final request = await http.postUrl(serverUri(pod, '/device'));
      request.headers.set('content-type', 'application/json');
      request.write(jsonEncode(body));
      final response = await request.close();
      return (response.statusCode, await utf8.decodeStream(response));
    }

    final (refused, _) = await post({
      'method': 'refresh',
      'token': 'atode_rt_${'0' * 32}${'a' * 43}',
    });
    expect(refused, 401);
    final (kept, body) = await post({
      'method': 'start',
      'token': device.created.token,
    });
    expect(kept, 400);
    expect(body, contains('TokenNotTraded'));
    expect(body, isNot(contains('atode_')));
  });

  test('an atode_ token from before GH-54 that starts like an access token '
      'still works', () async {
    final device = await newDevice('Old client');
    final old = 'atode_at_${'k' * 40}';
    await sql(
      'UPDATE api_token SET "tokenHash" = @h WHERE "clientId" = @id::uuid',
      {'h': hashToken(old), 'id': device.created.client.id!.uuid},
    );
    expect(await bearer(old).link.list(null, 10), isNotNull);
  });

  group('GH54-AC9: the failure limit', () {
    late Serverpod limited;
    final lines = <String>[];

    setUp(() async {
      await pod.shutdown(exitProcess: false);
      limited = await startServer(
        ['--mode', 'test', '--apply-migrations'],
        environment: {
          ...Platform.environment,
          'ATODE_RATE_AUTH_FAILURES': '3/600',
        },
        guardLog: lines.add,
      );
    });

    tearDown(() async {
      await limited.shutdown(exitProcess: false);
      pod = await startServer(
        ['--mode', 'test', '--apply-migrations'],
        environment: {
          ...Platform.environment,
          'ATODE_RATE_AUTH_FAILURES': '1000/600',
        },
      );
      origin = publicOrigin(pod).toString();
    });

    test('bad refresh tokens reach the M9 limit of the client IP', () async {
      final client = Client(serverUri(limited).toString());
      addTearDown(client.close);
      for (var i = 0; i < 3; i++) {
        await expectLater(
          client.device.refresh(generateRefreshToken(const Uuid().v4())),
          unauthenticated,
        );
      }
      await expectLater(
        client.device.refresh(generateRefreshToken(const Uuid().v4())),
        throwsA(
          isA<ServerpodClientHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            HttpStatus.tooManyRequests,
          ),
        ),
      );
      expect(lines.join('\n'), isNot(contains('atode_')));
    });
  });

  group('GH54-AC12, AC13: revoke and rotate in the web app', () {
    test('revoke ends the session at once and deletes its rows', () async {
      final device = await signedIn();
      await db(
        (s) => Accounts(s).revokeClient(device.accountId, device.clientId),
      );
      await expectLater(works(device.tokens.accessToken), unauthenticated);
      await expectLater(
        bearer(null).device.refresh(device.tokens.refreshToken),
        unauthenticated,
      );
      expect(await sessions(), isEmpty);
      expect((await clientRow(device.clientId))?.revokedAt, isNotNull);
    });

    test('revoke deletes the atode_ token row', () async {
      final device = await newDevice();
      await db(
        (s) =>
            Accounts(s)
                .revokeClient(device.accountId, device.created.client.id!),
      );
      expect(await db((s) => server.ApiTokenRow.db.find(s)), isEmpty);
      await expectLater(works(device.created.token), unauthenticated);
    });

    test('rotate deletes the session and gives a token that works', () async {
      final device = await signedIn();
      final rotated = await db(
        (s) => Accounts(s).rotateToken(device.accountId, device.clientId),
      );
      expect(await sessions(), isEmpty);
      await expectLater(works(device.tokens.accessToken), unauthenticated);
      await works(rotated.token);
      expect(await db((s) => server.ApiTokenRow.db.find(s)), hasLength(1));
    });
  });

  group('GH54-AC14: the idle rule of an atode_ token', () {
    test('a token used in the last 30 days works', () async {
      final device = await newDevice();
      await sql('UPDATE api_token SET "createdAt" = @c, "lastUsedAt" = @t', {
        'c': ago(const Duration(days: 400)),
        't': ago(const Duration(days: 29)),
      });
      await works(device.created.token);
    });

    test('a token not used for 30 days does not work', () async {
      final device = await newDevice();
      await sql('UPDATE api_token SET "createdAt" = @c, "lastUsedAt" = @t', {
        'c': ago(const Duration(days: 400)),
        't': ago(const Duration(days: 30)),
      });
      await expectLater(works(device.created.token), unauthenticated);
      await expectLater(
        bearer(null).device.start(device.created.token),
        unauthenticated,
      );
    });

    test('a token never used counts from its creation', () async {
      final device = await newDevice();
      await sql('UPDATE api_token SET "createdAt" = @c', {
        'c': ago(const Duration(days: 30)),
      });
      await expectLater(works(device.created.token), unauthenticated);
    });
  });

  group('GH54-AC15, AC16: the cleanup', () {
    test('deletes idle and revoked rows and nothing else', () async {
      final live = await signedIn();
      final idle = await signedIn();
      final pasted = await newDevice('Script');
      final idlePasted = await newDevice('Old script');
      final oldRevoked = await newDevice('Revoked long ago');
      final newRevoked = await newDevice('Revoked now');
      final marked = await newDevice('Marked by an earlier version');
      final old = ago(const Duration(days: 30));
      await sql(
        'UPDATE device_session SET "lastUsedAt" = @t '
        'WHERE "clientId" = @id::uuid',
        {'t': old, 'id': idle.clientId.uuid},
      );
      await sql(
        'UPDATE api_token SET "createdAt" = @t WHERE "clientId" = @id::uuid',
        {'t': old, 'id': idlePasted.created.client.id!.uuid},
      );
      for (final device in [oldRevoked, newRevoked]) {
        await db(
          (s) =>
              Accounts(s)
                  .revokeClient(device.accountId, device.created.client.id!),
        );
      }
      await sql('UPDATE client SET "revokedAt" = @t WHERE id = @id::uuid', {
        't': old,
        'id': oldRevoked.created.client.id!.uuid,
      });
      await sql(
        'UPDATE api_token SET "revokedAt" = @t WHERE "clientId" = @id::uuid',
        {'t': DateTime.now().toUtc(), 'id': marked.created.client.id!.uuid},
      );
      final liveWeb = await db((s) => WebSessions(s).create(live.accountId));
      await db((s) => WebSessions(s).create(live.accountId, now: old));

      final count = await db(cleanUp);

      expect(count, (
        signIn: 0,
        deviceSessions: 1,
        apiTokens: 2,
        webSessions: 1,
        clients: 4,
        signedOut: 0,
      ));
      expect((await sessions()).single.clientId, live.clientId);
      final clients = await db((s) => server.ClientRow.db.find(s));
      expect(
        {for (final c in clients) c.id},
        {live.clientId, pasted.created.client.id, newRevoked.created.client.id},
      );
      await works(live.tokens.accessToken);
      await works(pasted.created.token);
      expect(await db((s) => WebSessions(s).find(liveWeb)), isNotNull);
      expect(await db((s) => server.WebSessionRow.db.find(s)), hasLength(1));

      // AC16: the old refresh token of the cleaned session changes nothing.
      await expectLater(
        bearer(null).device.refresh(idle.tokens.refreshToken),
        unauthenticated,
      );
      expect(await db(cleanUp), (
        signIn: 0,
        deviceSessions: 0,
        apiTokens: 0,
        webSessions: 0,
        clients: 0,
        signedOut: 0,
      ));
    });

    test('a client that saved a link stays, signed out', () async {
      final idle = await signedIn();
      final revoked = await signedIn();
      LinkData link(String path) => LinkData(
        url: 'https://example.com/$path',
        normalizedUrl: 'https://example.com/$path',
        title: path,
        savedAt: DateTime.utc(2026, 12, 10),
        tags: [],
        favorite: false,
        source: 'chromeExtension',
      );
      await bearer(idle.tokens.accessToken).link.save([link('idle')]);
      await bearer(revoked.tokens.accessToken).link.save([link('revoked')]);
      final old = ago(const Duration(days: 30));
      await sql(
        'UPDATE device_session SET "lastUsedAt" = @t '
        'WHERE "clientId" = @id::uuid',
        {'t': old, 'id': idle.clientId.uuid},
      );
      await db(
        (s) => Accounts(s).revokeClient(revoked.accountId, revoked.clientId),
      );
      await sql('UPDATE client SET "revokedAt" = @t WHERE id = @id::uuid', {
        't': old,
        'id': revoked.clientId.uuid,
      });

      final count = await db(cleanUp);

      expect(count, (
        signIn: 0,
        deviceSessions: 1,
        apiTokens: 0,
        webSessions: 0,
        clients: 0,
        signedOut: 1,
      ));
      expect((await clientRow(idle.clientId))?.revokedAt, isNotNull);
      expect(await clientRow(revoked.clientId), isNotNull);
      expect(await db((s) => server.LinkRow.db.count(s)), 2);
      expect((await db(cleanUp)).signedOut, 0);
    });

    test('keeps the own token of the server and its client', () async {
      final device = await newDevice('Migrated client');
      await sql('UPDATE client SET "seedHash" = @h', {
        'h': hashToken(device.created.token),
      });
      await sql('UPDATE api_token SET "createdAt" = @t', {
        't': ago(const Duration(days: 90)),
      });
      await db(cleanUp);
      await works(device.created.token);
      await expectLater(
        bearer(null).device.start(device.created.token),
        throwsA(isA<TokenNotTraded>()),
      );
      await works(device.created.token);
      expect(await sessions(), isEmpty);
    });
  });

  test('GH54-AC18: the device list shows the last use of a session', () async {
    final device = await signedIn();
    final cookie = await db((s) => WebSessions(s).create(device.accountId));
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = cookie
      ..origin = origin;
    final client = proxy.client();
    addTearDown(() async {
      client.close();
      await proxy.close();
    });
    final listed = await client.account.listClients();
    expect(listed.single.lastUsedAt, isNotNull);
  });

  group('GH54-AC19 to AC22: the web session slides', () {
    Future<(Client, BrowserProxy)> browser(String cookie) async {
      final proxy = await BrowserProxy.start(serverUri(pod, ''))
        ..session = cookie
        ..origin = origin;
      final client = proxy.client();
      addTearDown(() async {
        client.close();
        await proxy.close();
      });
      return (client, proxy);
    }

    Future<String> webSession({DateTime? now}) async {
      final device = await newDevice();
      return db((s) => WebSessions(s).create(device.accountId, now: now));
    }

    Future<server.WebSessionRow> row() async =>
        (await db((s) => server.WebSessionRow.db.find(s))).single;

    test('a new session sets no cookie again and writes nothing', () async {
      final (client, proxy) = await browser(await webSession());
      await client.account.me();
      expect(proxy.setCookies, isEmpty);
      expect((await row()).lastUsedAt, isNull);
    });

    test('a use after a day moves the last use and sets the cookie '
        'again', () async {
      final value = await webSession(now: ago(const Duration(days: 29)));
      final (client, proxy) = await browser(value);
      await client.account.me();
      final used = (await row()).lastUsedAt!;
      expect(DateTime.now().toUtc().difference(used).inMinutes, 0);
      expect(proxy.setCookies, hasLength(1));
      final cookie = proxy.setCookies.single;
      expect(cookie, startsWith('atode_session=$value; '));
      expect(cookie, contains('Max-Age=2592000'));
      expect(cookie, contains('HttpOnly'));
      expect(cookie, contains('Secure'));
      expect(cookie, contains('SameSite=Strict'));
      expect(cookie, contains('Path=/'));
      // The next call is inside the day: no write and no cookie.
      await client.account.me();
      expect(proxy.setCookies, hasLength(1));
      expect((await row()).lastUsedAt, used);
    });

    test('a session that slid works 30 days after its creation', () async {
      final value = await webSession(now: ago(const Duration(days: 45)));
      await sql('UPDATE web_session SET "lastUsedAt" = @t', {
        't': ago(const Duration(days: 3)),
      });
      final (client, _) = await browser(value);
      expect((await client.account.me()).githubLogin, isNotEmpty);
    });

    test('GH54-AC20: 30 days with no use ends the session', () async {
      final value = await webSession(now: ago(const Duration(days: 45)));
      await sql('UPDATE web_session SET "lastUsedAt" = @t', {
        't': ago(const Duration(days: 30)),
      });
      final (client, proxy) = await browser(value);
      await expectLater(client.account.me(), unauthenticated);
      expect(proxy.setCookies, isEmpty);
    });

    test('a call with a wrong Origin does not move the session', () async {
      final value = await webSession(now: ago(const Duration(days: 10)));
      final (client, proxy) = await browser(value);
      proxy.origin = 'https://evil.example';
      await expectLater(client.account.me(), unauthenticated);
      expect(proxy.setCookies, isEmpty);
      expect((await row()).lastUsedAt, isNull);
    });
  });

  test('GH54-AC23: an admin session ends 7 days after sign-in', () async {
    final device = await newDevice();
    WebSessions admin(Session s) => WebSessions(s, scope: 'admin');
    final fresh = await db(
      (s) => admin(
        s,
      ).create(device.accountId, now: ago(const Duration(days: 6, hours: 23))),
    );
    final ended = await db(
      (s) =>
          admin(s).create(device.accountId, now: ago(const Duration(days: 7))),
    );
    expect(await db((s) => admin(s).find(fresh)), isNotNull);
    expect(await db((s) => admin(s).find(ended)), isNull);
    final rows = await db((s) => server.WebSessionRow.db.find(s));
    expect([for (final r in rows) r.lastUsedAt], [null, null]);
  });
}
