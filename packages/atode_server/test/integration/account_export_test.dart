@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_client/atode_client.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/exports/account_exports.dart';
import 'package:atode_server/src/generated/protocol.dart' as server;
import 'package:serverpod/serverpod.dart' show Serverpod, Session, UuidValue;
import 'package:test/test.dart';

import 'test_tools/browser_client.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

typedef Person = ({UuidValue id, String cookie, String token});
typedef Download = ({int status, List<int> body, HttpHeaders headers});

/// GH-106: the export of an account. All data here is synthetic.
void main() {
  late Serverpod pod;
  late String origin;
  late Directory work;
  var next = 900;

  setUpAll(() async {
    pod = await startServer(['--mode', 'test', '--apply-migrations']);
    origin = publicOrigin(pod).toString();
  });

  tearDownAll(() async {
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() async {
    await resetAccounts(pod);
    AccountExports.current
      ..clock = DateTime.now
      ..afterPage = null;
    work = await Directory.systemTemp.createTemp('atode-export-test-');
    addTearDown(() => work.delete(recursive: true));
  });

  Future<T> db<T>(Future<T> Function(Session session) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<Person> person() => db((session) async {
    final id = next++;
    final accounts = Accounts(session);
    final account = await accounts.findOrCreate(
      githubUserId: id,
      githubLogin: 'user$id',
    );
    final client = await accounts.createClient(account.id!, 'Laptop $id');
    return (
      id: account.id!,
      cookie: await WebSessions(session).create(account.id!),
      token: client.token,
    );
  });

  Future<Client> browser(String? cookie) async {
    final proxy = await BrowserProxy.start(serverUri(pod, ''))
      ..session = cookie
      ..origin = origin;
    final client = proxy.client();
    addTearDown(() async {
      client.close();
      await proxy.close();
    });
    return client;
  }

  Client device(String token) {
    final client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    addTearDown(client.close);
    return client;
  }

  LinkData link(String path, {DateTime? archivedAt}) => LinkData(
    url: 'https://example.test/$path',
    normalizedUrl: 'https://example.test/$path',
    title: 'Títle "$path" 日本',
    savedAt: DateTime.utc(2026, 12, 7),
    tags: ['synthetic', 'a,b'],
    favorite: true,
    archivedAt: archivedAt,
    source: 'chromeExtension',
    customAttributes: '{"atode":{"note":"Note $path"}}',
  );

  Future<ExportStatus> settled(Client client) async {
    for (var i = 0; i < 600; i++) {
      final status = await client.account.exportStatus();
      if (status.state != 'running') return status;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    fail('The export did not end.');
  }

  Future<Download> download({
    String? cookie,
    String? from,
    String? bearer,
    String method = 'POST',
  }) async {
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final request = await http.openUrl(
      method,
      serverUri(pod, '/account/export'),
    );
    if (cookie != null) request.cookies.add(Cookie('atode_session', cookie));
    if (from != null) request.headers.set('origin', from);
    if (bearer != null) {
      request.headers.set('authorization', 'Bearer $bearer');
    }
    final response = await request.close();
    return (
      status: response.statusCode,
      body: [for (final chunk in await response.toList()) ...chunk],
      headers: response.headers,
    );
  }

  /// Unpacks the download of [cookie] with the `unzip` of the system.
  Future<Directory> unpack(String cookie) async {
    final answer = await download(cookie: cookie, from: origin);
    expect(answer.status, 200);
    final zip = File('${work.path}/export.zip')..writeAsBytesSync(answer.body);
    final result = await Process.run('unzip', [
      '-q',
      zip.path,
      '-d',
      work.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return work.listSync().whereType<Directory>().single;
  }

  Future<Directory> export(Person who) async {
    final client = await browser(who.cookie);
    await client.account.startExport();
    expect((await settled(client)).state, 'ready');
    return unpack(who.cookie);
  }

  test('GH106-AC1, AC2: only the person gets the file', () async {
    final a = await person();
    final b = await person();
    await device(a.token).link.save([link('secret-of-a')]);
    final client = await browser(a.cookie);
    await client.account.startExport();
    final ready = await settled(client);
    expect(ready.state, 'ready');
    expect(ready.links, 1);

    final good = await download(cookie: a.cookie, from: origin);
    expect(good.status, 200);
    expect(good.body, hasLength(ready.bytes!));
    expect(good.headers.value('cache-control'), 'no-store');
    expect(
      good.headers.value('content-disposition'),
      matches(
        r'^attachment; filename="atode-backup-\d{8}T\d{6}Z-server\.zip"$',
      ),
    );

    final others = [
      await download(),
      await download(from: origin),
      await download(cookie: a.cookie),
      await download(cookie: a.cookie, from: 'https://evil.example'),
      await download(cookie: 'x' * 43, from: origin),
      await download(bearer: a.token, from: origin),
    ];
    expect(others.map((answer) => answer.status).toSet(), {401});
    expect(
      (await download(cookie: a.cookie, from: origin, method: 'GET')).status,
      405,
    );

    // B has none. The answer is the one of a server with no export at all.
    final withA = await download(cookie: b.cookie, from: origin);
    expect(
      (await (await browser(b.cookie)).account.exportStatus()).state,
      ('none'),
    );
    await AccountExports.current.whileBlocked(a.id, () async {});
    final withNone = await download(cookie: b.cookie, from: origin);
    expect(withA.status, 404);
    expect(withNone.status, 404);
    expect(withA.body, withNone.body);

    for (final call in [
      () => device(a.token).account.startExport(),
      () => device(a.token).account.exportStatus(),
    ]) {
      await expectLater(
        call(),
        throwsA(
          isA<ServerpodClientHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    }
  });

  test('GH106-AC3: the export is a complete backup', () async {
    final a = await person();
    final b = await person();
    final tokens = device(a.token);
    await tokens.link.save([
      link('live'),
      link('archived', archivedAt: DateTime.utc(2026, 12, 8)),
      link('gone', archivedAt: DateTime.utc(2026, 12, 8)),
    ]);
    await tokens.article.put([
      ArticleUpdate(
        normalizedUrl: 'https://example.test/live',
        markdown: '# Synthetic 日本\n',
        source: 'synthetic',
      ),
    ], false);
    await device(b.token).link.save([link('of-b')]);
    final client = await browser(a.cookie);
    await client.account.deleteArchivedLinks(['https://example.test/gone']);

    final folder = await export(a);
    // readBackup checks each file against the manifest, as a restore does.
    final backup = await readBackup(folder);
    final records = backup.records.cast<Map<String, Object?>>();
    expect(records.map((r) => r['url']), [
      'https://example.test/archived',
      'https://example.test/live',
    ]);
    expect(records.last['title'], 'Títle "live" 日本');
    expect(records.last['tags'], ['synthetic', 'a,b']);
    expect(records.last['favorite'], isTrue);
    expect(records.last['customAttributes'], {
      'atode': {'note': 'Note live'},
    });
    expect(records.first['archivedAt'], isNotNull);
    final article = backup.articles.single;
    expect(article.normalizedUrl, 'https://example.test/live');
    expect(article.source, 'synthetic');
    expect(await backup.readText(article), '# Synthetic 日本\n');

    final deleted = jsonDecode(
      File('${folder.path}/deleted-links.json').readAsStringSync(),
    ) as List;
    expect(deleted.single, containsPair('url', 'https://example.test/gone'));
    expect((deleted.single as Map)['deletedAt'], isNotNull);
    expect(
      folder
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.readAsStringSync()),
      everyElement(isNot(contains('of-b'))),
    );
  });

  test('an empty account exports', () async {
    final a = await person();
    final backup = await readBackup(await export(a));
    expect(backup.records, isEmpty);
    expect(backup.articles, isEmpty);
  });

  test('GH106-AC4: the export is one snapshot', () async {
    final a = await person();
    final tokens = device(a.token);
    await tokens.link.save([
      link('one', archivedAt: DateTime.utc(2026, 12, 8)),
      link('two'),
    ]);
    final client = await browser(a.cookie);
    var changed = false;
    AccountExports.current.afterPage = () async {
      if (changed) return;
      changed = true;
      await tokens.link.save([link('three')]);
      await client.account.deleteArchivedLinks(['https://example.test/one']);
    };
    final backup = await readBackup(await export(a));
    expect(changed, isTrue);
    expect(backup.records.map((r) => (r! as Map)['url']), [
      'https://example.test/one',
      'https://example.test/two',
    ]);
  });

  test('GH106-AC5: no secret is in the export', () async {
    final a = await person();
    final now = DateTime.now().toUtc();
    final secrets = {
      'credential-id-1',
      'public-key-1',
      'user-handle-1',
      for (final text in ['recovery', 'verify', 'challenge', 'invite'])
        hashToken(text),
      hashToken(a.token),
      hashToken(a.cookie),
      a.token,
      a.cookie,
    };
    await db((session) async {
      final row = (await server.AccountRow.db.findById(session, a.id))!;
      await server.AccountRow.db.updateRow(
        session,
        row.copyWith(email: 'ada@example.test', userHandle: 'user-handle-1'),
      );
      await server.PasskeyRow.db.insertRow(
        session,
        server.PasskeyRow(
          accountId: a.id,
          credentialId: 'credential-id-1',
          publicKey: 'public-key-1',
          algorithm: -7,
          signCount: 0,
          backupEligible: false,
          backupState: false,
          label: 'Ada key',
          createdAt: now,
        ),
      );
      await server.RecoveryCodeRow.db.insertRow(
        session,
        server.RecoveryCodeRow(
          accountId: a.id,
          codeHash: hashToken('recovery'),
          createdAt: now,
        ),
      );
      await server.EmailVerificationRow.db.insertRow(
        session,
        server.EmailVerificationRow(
          accountId: a.id,
          email: 'new@example.test',
          codeHash: hashToken('verify'),
          createdAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
        ),
      );
      await server.AuthChallengeRow.db.insertRow(
        session,
        server.AuthChallengeRow(
          challengeHash: hashToken('challenge'),
          purpose: 'register',
          accountId: a.id,
          createdAt: now,
        ),
      );
      await server.InviteRow.db.insertRow(
        session,
        server.InviteRow(
          codeHash: hashToken('invite'),
          note: 'For Grace',
          createdBy: a.id,
          createdAt: now,
          expiresAt: now.add(const Duration(days: 1)),
        ),
      );
    });
    final folder = await export(a);
    final text = [
      for (final file in folder.listSync(recursive: true).whereType<File>())
        file.readAsStringSync(),
    ].join('\n');
    for (final secret in secrets) {
      expect(text.contains(secret), isFalse);
    }
    final account = jsonDecode(
      File('${folder.path}/account.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(account['account'], containsPair('email', 'ada@example.test'));
    expect('${account['devices']}', contains('Laptop'));
    expect('${account['passkeys']}', contains('Ada key'));
    expect('${account['invitesYouMade']}', contains('For Grace'));
    expect(
      '${account['emailsThatWaitForACheck']}',
      contains('new@example.test'),
    );
  });

  test('GH106-AC6: the file goes after 24 hours', () async {
    final a = await person();
    final client = await browser(a.cookie);
    await client.account.startExport();
    final ready = await settled(client);
    final file = AccountExports.current.find(a.id)!.file;
    final now = DateTime.now();
    expect(ready.expiresAt!.difference(now).inHours, inInclusiveRange(23, 24));

    AccountExports.current.clock = () =>
        now.add(exportLifetime - const Duration(minutes: 1));
    expect((await download(cookie: a.cookie, from: origin)).status, 200);
    AccountExports.current.clock = () =>
        now.add(exportLifetime + const Duration(minutes: 1));
    expect((await download(cookie: a.cookie, from: origin)).status, 404);
    expect(file.existsSync(), isFalse);
    expect((await client.account.exportStatus()).state, 'none');
  });

  test('GH106-AC7: one job for each account, two for the server', () async {
    final people = [await person(), await person(), await person()];
    final gate = Completer<void>();
    AccountExports.current.afterPage = () => gate.future;
    final clients = [for (final p in people) await browser(p.cookie)];
    expect((await clients[0].account.startExport()).state, 'running');
    expect((await clients[0].account.startExport()).state, 'running');
    // The second call started no job, so there is room for one more.
    expect((await clients[1].account.startExport()).state, 'running');
    await expectLater(
      clients[2].account.startExport(),
      throwsA(isA<InvalidClientRequest>()),
    );
    gate.complete();
    expect((await settled(clients[0])).state, 'ready');
    expect((await settled(clients[1])).state, 'ready');
  });

  test('GH105-AC12: a deletion stops a job and deletes a file', () async {
    final a = await person();
    final client = await browser(a.cookie);
    await client.account.startExport();
    await settled(client);
    final ready = AccountExports.current.find(a.id)!.file;
    expect(ready.existsSync(), isTrue);
    // The files of the other tests stay for their 24 hours.
    final others = ready.parent.listSync().length - 1;

    // A second job runs while the deletion comes.
    final gate = Completer<void>();
    final entered = Completer<void>();
    AccountExports.current.afterPage = () {
      if (!entered.isCompleted) entered.complete();
      return gate.future;
    };
    await client.account.startExport();
    await entered.future;
    final name = (await client.account.me()).githubLogin;
    final deletion = client.account.deleteAccount(name);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // No new export starts while the deletion runs.
    expect(AccountExports.current.start(a.id).state, 'none');
    gate.complete();
    await deletion;

    expect(AccountExports.current.status(a.id).state, 'none');
    expect(ready.existsSync(), isFalse);
    expect(ready.parent.listSync(), hasLength(others));
    expect((await download(cookie: a.cookie, from: origin)).status, 401);

    // A start that passed its sign-in check before the deletion.
    AccountExports.current.start(a.id);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(AccountExports.current.find(a.id), isNull);
    expect(ready.existsSync(), isFalse);
    expect(ready.parent.listSync(), hasLength(others));
  });
}
