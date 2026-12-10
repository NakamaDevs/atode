@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/admin/admin_server.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session, Uuid;
import 'package:test/test.dart';

import 'test_tools/reset.dart';

typedef Reply = ({int status, Object? json, HttpHeaders headers});

void main() {
  late Serverpod pod;
  late HttpClient http;
  final adminLines = <String>[];

  const adminId = 2001;
  const otherId = 3001;
  const pageSize = 2;

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      adminSignInConfig: (origin) => GitHubSignInConfig(
        clientId: null,
        clientSecret: null,
        webBase: Uri.parse('http://127.0.0.1:9'),
        apiBase: Uri.parse('http://127.0.0.1:9'),
        allowedIds: {adminId},
        publicOrigin: origin,
      ),
      adminPageSize: pageSize,
      adminLog: adminLines.add,
    );
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() async {
    await resetAccounts(pod);
    adminLines.clear();
  });

  String origin() => 'http://localhost:${pod.webServer.port}';

  Uri admin(String path) =>
      Uri.parse('http://[::1]:${pod.webServer.port}$path');

  Future<T> withSession<T>(Future<T> Function(Session s) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<AccountRow> account(int githubId, String login, {DateTime? at}) =>
      withSession((s) async {
        final row = await Accounts(s)
            .findOrCreate(githubUserId: githubId, githubLogin: login);
        if (at == null) return row;
        return AccountRow.db.updateRow(s, row.copyWith(createdAt: at));
      });

  /// An admin session cookie for the account of [githubId].
  Future<Cookie> sessionOf(AccountRow row) => withSession(
    (s) async => Cookie(
      adminSessionCookie,
      await WebSessions(s, scope: adminSessionScope).create(row.id!),
    ),
  );

  Future<NewClient> client(AccountRow row, String label) =>
      withSession((s) => Accounts(s).createClient(row.id!, label));

  Future<void> link(
    AccountRow row,
    ClientRow by,
    String url, {
    bool deleted = false,
  }) => withSession((s) async {
    final now = DateTime.now().toUtc();
    await LinkRow.db.insertRow(
      s,
      LinkRow(
        url: url,
        normalizedUrl: url,
        title: url,
        savedAt: now,
        tags: const [],
        favorite: false,
        source: 'manual',
        readChangedAt: now,
        archivedChangedAt: now,
        tagsChangedAt: now,
        favoriteChangedAt: now,
        deletedAt: deleted ? now : null,
        changeSeq: DateTime.now().microsecondsSinceEpoch,
        accountId: row.id!,
        clientId: by.id!,
      ),
    );
  });

  Future<Reply> send(
    String method,
    String path, {
    Cookie? cookie,
    String? from,
    Object? body,
  }) async {
    final request = await http.openUrl(method, admin(path));
    request.followRedirects = false;
    if (cookie != null) request.cookies.add(cookie);
    if (from != null) request.headers.set('origin', from);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(body)));
    }
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    return (
      status: response.statusCode,
      json: text.isEmpty || !text.startsWith(RegExp(r"[{\[]"))
          ? text
          : jsonDecode(text),
      headers: response.headers,
    );
  }

  Future<int> tokenStatus(String token) async {
    final request = await http.postUrl(
      Uri.parse('http://[::1]:${pod.server.port}/link'),
    );
    request.headers
      ..set('authorization', 'Bearer $token')
      ..contentType = ContentType.json;
    request.write('{"cursor":null,"limit":1,"method":"list"}');
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  test('GH13-AC7: an admin removed from the list gets 403 and no account '
      'data', () async {
    final other = await account(otherId, 'ada');
    final cookie = await sessionOf(other);
    final reply = await send('GET', '/admin/api/accounts', cookie: cookie);
    expect(reply.status, HttpStatus.forbidden);
    expect(jsonEncode(reply.json), isNot(contains('ada')));
  });

  test(
    'GH13-AC10: accounts with link and client counts, by created time',
    () async {
      final grace = await account(
        adminId,
        'grace',
        at: DateTime.utc(2026, 12, 1),
      );
      final ada = await account(otherId, 'ada', at: DateTime.utc(2026, 12, 2));
      final laptop = await client(ada, 'Laptop');
      final phone = await client(ada, 'Phone');
      await withSession(
        (s) => Accounts(s).revokeClient(ada.id!, phone.client.id!),
      );
      await link(ada, laptop.client, 'https://a.example/1');
      await link(ada, laptop.client, 'https://a.example/2');
      await link(ada, laptop.client, 'https://a.example/3', deleted: true);

      final reply = await send(
        'GET',
        '/admin/api/accounts',
        cookie: await sessionOf(grace),
      );
      expect(reply.status, HttpStatus.ok);
      final rows = (reply.json! as Map)['accounts'] as List;
      expect(
        [for (final r in rows) (r as Map)['githubLogin']],
        ['grace', 'ada'],
      );
      final adaRow = rows[1] as Map;
      expect(adaRow['links'], 2);
      expect(adaRow['clients'], 1);
      expect(adaRow['id'], ada.id!.uuid);
      expect(adaRow['createdAt'], '2026-12-02T00:00:00.000Z');
    },
  );

  test(
    'GH13-AC11: the clients of an account, with no token, hash, or link',
    () async {
      final grace = await account(adminId, 'grace');
      final ada = await account(otherId, 'ada');
      final laptop = await client(ada, 'Laptop');
      await link(ada, laptop.client, 'https://secret.example/');
      final reply = await send(
        'GET',
        '/admin/api/accounts/${ada.id!.uuid}/clients',
        cookie: await sessionOf(grace),
      );
      expect(reply.status, HttpStatus.ok);
      final rows = (reply.json! as Map)['clients'] as List;
      expect(rows, hasLength(1));
      final row = rows.single as Map;
      expect(row.keys.toSet(), {
        'id',
        'label',
        'createdAt',
        'lastUsedAt',
        'revokedAt',
      });
      expect(row['label'], 'Laptop');
      expect(row['revokedAt'], isNull);
      final text = jsonEncode(reply.json);
      expect(text, isNot(contains(laptop.token)));
      expect(text, isNot(contains('secret.example')));

      final missing = await send(
        'GET',
        '/admin/api/accounts/${const Uuid().v4()}/clients',
        cookie: await sessionOf(grace),
      );
      expect(missing.status, HttpStatus.notFound);
    },
  );

  test('GH13-AC12: an admin revokes a client; the token stops working, and '
      'the log names the admin and the client', () async {
    final grace = await account(adminId, 'grace');
    final ada = await account(otherId, 'ada');
    final laptop = await client(ada, 'Laptop');
    expect(await tokenStatus(laptop.token), HttpStatus.ok);
    final cookie = await sessionOf(grace);
    final path = '/admin/api/clients/${laptop.client.id!.uuid}/revoke';

    final reply = await send('POST', path, cookie: cookie, from: origin());
    expect(reply.status, HttpStatus.ok);
    expect(((reply.json! as Map)['client'] as Map)['revokedAt'], isNotNull);
    expect(await tokenStatus(laptop.token), HttpStatus.unauthorized);
    expect(adminLines, [
      'Admin grace revoked client ${laptop.client.id!.uuid} of account '
          '${ada.id!.uuid}',
    ]);
    expect(adminLines.single, isNot(contains(laptop.token)));

    final again = await send('POST', path, cookie: cookie, from: origin());
    expect(again.status, HttpStatus.ok);
    expect(
      ((again.json! as Map)['client'] as Map)['revokedAt'],
      ((reply.json! as Map)['client'] as Map)['revokedAt'],
    );
  });

  test(
    'GH13-AC8: a revoke from another origin, or with no origin, is 403',
    () async {
      final grace = await account(adminId, 'grace');
      final ada = await account(otherId, 'ada');
      final laptop = await client(ada, 'Laptop');
      final cookie = await sessionOf(grace);
      final path = '/admin/api/clients/${laptop.client.id!.uuid}/revoke';
      for (final from in [null, 'https://atode.nakamadevs.com', 'null']) {
        final reply = await send('POST', path, cookie: cookie, from: from);
        expect(reply.status, HttpStatus.forbidden, reason: '$from');
      }
      expect(await tokenStatus(laptop.token), HttpStatus.ok);
      final get = await send('GET', path, cookie: cookie, from: origin());
      expect(get.status, HttpStatus.methodNotAllowed);
    },
  );

  test('GH13-AC13: the account list pages with a cursor', () async {
    final grace = await account(adminId, 'grace', at: DateTime.utc(2026, 1, 1));
    for (var i = 0; i < 4; i++) {
      await account(5000 + i, 'user$i', at: DateTime.utc(2026, 2, 1 + i));
    }
    final cookie = await sessionOf(grace);
    final logins = <String>[];
    String? cursor;
    var pages = 0;
    do {
      final reply = await send(
        'GET',
        '/admin/api/accounts${cursor == null ? '' : '?cursor=$cursor'}',
        cookie: cookie,
      );
      expect(reply.status, HttpStatus.ok);
      final body = reply.json! as Map;
      final rows = body['accounts'] as List;
      expect(rows.length, lessThanOrEqualTo(pageSize));
      logins.addAll([
        for (final r in rows) (r as Map)['githubLogin'] as String,
      ]);
      cursor = body['cursor'] as String?;
      pages++;
    } while (cursor != null && pages < 10);
    expect(logins, ['grace', 'user0', 'user1', 'user2', 'user3']);
    expect(pages, 3);
    final bad = await send(
      'GET',
      '/admin/api/accounts?cursor=not-a-cursor',
      cookie: cookie,
    );
    expect(bad.status, HttpStatus.badRequest);
  });

  test('GH13-AC17: admin answers carry the web app headers, and JSON is not '
      'stored', () async {
    final grace = await account(adminId, 'grace');
    final reply = await send(
      'GET',
      '/admin/api/accounts',
      cookie: await sessionOf(grace),
    );
    expect(
      reply.headers.value('content-security-policy'),
      contains("default-src 'none'"),
    );
    expect(reply.headers.value('x-content-type-options'), 'nosniff');
    expect(reply.headers.value('referrer-policy'), 'same-origin');
    expect(reply.headers.value('cache-control'), 'no-store');
    final signedOut = await send('GET', '/admin/api/accounts');
    expect(signedOut.headers.value('cache-control'), 'no-store');
    expect(signedOut.headers.value('x-content-type-options'), 'nosniff');
  });

  test('GH13-AC20, GH13-AC17: without the Atode Admin app, the admin '
      'sign-in answers 503 with the admin headers', () async {
    final reply = await send('GET', '/auth/github/start');
    expect(reply.status, HttpStatus.serviceUnavailable);
    expect(
      reply.headers.value('content-security-policy'),
      contains("default-src 'none'"),
    );
    expect(reply.headers.value('x-content-type-options'), 'nosniff');
    expect(reply.headers.value('referrer-policy'), 'same-origin');
    expect(reply.headers.value('cache-control'), 'no-store');
  });

  test('a malformed id in an admin path is 404, not 500', () async {
    final grace = await account(adminId, 'grace');
    final cookie = await sessionOf(grace);
    final dashes = '-' * 36;
    final clients = await send(
      'GET',
      '/admin/api/accounts/$dashes/clients',
      cookie: cookie,
    );
    expect(clients.status, HttpStatus.notFound);
    final revoke = await send(
      'POST',
      '/admin/api/clients/$dashes/revoke',
      cookie: cookie,
      from: origin(),
    );
    expect(revoke.status, HttpStatus.notFound);
  });

  test(
    'GH13-AC9: the public port answers no admin path as an admin route',
    () async {
      final grace = await account(adminId, 'grace');
      final ada = await account(otherId, 'ada');
      final laptop = await client(ada, 'Laptop');
      final cookie = await sessionOf(grace);
      final paths = [
        ('GET', '/admin/api/me'),
        ('GET', '/admin/api/accounts'),
        ('GET', '/admin/api/accounts/${ada.id!.uuid}/clients'),
        ('POST', '/admin/api/clients/${laptop.client.id!.uuid}/revoke'),
      ];
      for (final (method, path) in paths) {
        final request = await http.openUrl(
          method,
          Uri.parse('http://[::1]:${pod.server.port}$path'),
        );
        request.followRedirects = false;
        request.cookies.add(cookie);
        request.headers.set('origin', 'http://localhost:${pod.server.port}');
        final response = await request.close();
        final body = await utf8.decoder.bind(response).join();
        expect(response.statusCode, isNot(HttpStatus.ok), reason: path);
        expect(body, isNot(contains('grace')), reason: path);
        expect(body, isNot(contains('Laptop')), reason: path);
      }
      expect(await tokenStatus(laptop.token), HttpStatus.ok);
    },
  );

  group('invites (GH-53)', () {
    test('GH53-AC12 an admin makes an invite; the link shows one time and '
        'only its hash is stored', () async {
      final grace = await account(adminId, 'grace');
      final cookie = await sessionOf(grace);
      final reply = await send(
        'POST',
        '/admin/api/invites',
        cookie: cookie,
        from: origin(),
        body: {'note': 'For Ada'},
      );
      expect(reply.status, HttpStatus.ok, reason: '${reply.json}');
      final json = reply.json! as Map;
      final link = Uri.parse(json['link'] as String);
      expect(link.path, '/invite');
      expect(link.port, pod.server.port);
      expect(link.fragment, hasLength(43));
      expect(link.hasQuery, isFalse);
      final invite = json['invite'] as Map;
      expect(invite['state'], 'open');
      expect(invite['note'], 'For Ada');
      final days = DateTime.parse(invite['expiresAt'] as String)
          .difference(DateTime.parse(invite['createdAt'] as String));
      expect(days, const Duration(days: 7));
      expect(adminLines.single, startsWith('Admin grace made invite '));
      expect(adminLines.single, isNot(contains(link.fragment)));

      final list = await send('GET', '/admin/api/invites', cookie: cookie);
      expect(list.status, HttpStatus.ok);
      expect('${list.json}', isNot(contains(link.fragment)));
      expect(((list.json! as Map)['invites'] as List).single, invite);
      await withSession((s) async {
        final row = (await InviteRow.db.find(s)).single;
        expect(row.codeHash, isNot(link.fragment));
        expect(row.createdBy, grace.id);
      });
    });

    test('GH53-AC12 an admin cancels an invite', () async {
      final cookie = await sessionOf(await account(adminId, 'grace'));
      final made = await send(
        'POST',
        '/admin/api/invites',
        cookie: cookie,
        from: origin(),
        body: {'note': ''},
      );
      final id = ((made.json! as Map)['invite'] as Map)['id'];
      final reply = await send(
        'POST',
        '/admin/api/invites/$id/cancel',
        cookie: cookie,
        from: origin(),
      );
      expect(reply.status, HttpStatus.ok, reason: '${reply.json}');
      expect(((reply.json! as Map)['invite'] as Map)['state'], 'canceled');
      final again = await send(
        'POST',
        '/admin/api/invites/$id/cancel',
        cookie: cookie,
        from: origin(),
      );
      // A second cancel changes nothing, and writes no log line.
      expect(again.status, HttpStatus.conflict);
      expect(((again.json! as Map)['invite'] as Map)['state'], 'canceled');
      expect(
        adminLines.where((line) => line.contains('canceled invite')),
        hasLength(1),
      );
      final unknown = await send(
        'POST',
        '/admin/api/invites/${const Uuid().v4()}/cancel',
        cookie: cookie,
        from: origin(),
      );
      expect(unknown.status, HttpStatus.notFound);
    });

    test('GH53-AC13 a recovery invite names an account that exists', () async {
      final cookie = await sessionOf(await account(adminId, 'grace'));
      final ada = await account(otherId, 'ada');
      final good = await send(
        'POST',
        '/admin/api/invites',
        cookie: cookie,
        from: origin(),
        body: {'note': 'Lost phone', 'accountId': ada.id!.uuid},
      );
      expect(good.status, HttpStatus.ok, reason: '${good.json}');
      expect(((good.json! as Map)['invite'] as Map)['accountId'], ada.id!.uuid);
      final unknown = await send(
        'POST',
        '/admin/api/invites',
        cookie: cookie,
        from: origin(),
        body: {'note': '', 'accountId': const Uuid().v4()},
      );
      expect(unknown.status, HttpStatus.notFound);
      final bad = await send(
        'POST',
        '/admin/api/invites',
        cookie: cookie,
        from: origin(),
        body: {'note': '', 'accountId': 'not-a-uuid'},
      );
      expect(bad.status, HttpStatus.badRequest);
    });

    test('GH53-AC12 the invite routes need an admin and the admin '
        'Origin', () async {
      final adminCookie = await sessionOf(await account(adminId, 'grace'));
      final notAdmin = await sessionOf(await account(otherId, 'ada'));
      final none = await send('GET', '/admin/api/invites');
      expect(none.status, HttpStatus.unauthorized);
      final other = await send(
        'POST',
        '/admin/api/invites',
        cookie: notAdmin,
        from: origin(),
        body: {'note': ''},
      );
      expect(
        other.status,
        isIn([HttpStatus.unauthorized, HttpStatus.forbidden]),
      );
      for (final from in ['https://evil.example', null]) {
        final reply = await send(
          'POST',
          '/admin/api/invites',
          cookie: adminCookie,
          from: from,
          body: {'note': ''},
        );
        expect(reply.status, HttpStatus.forbidden, reason: '$from');
      }
      expect(await withSession(InviteRow.db.count), 0);
    });
  });
}
