@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/accounts.dart';
import 'package:atode_server/src/links/client_versions.dart';
import 'package:serverpod/serverpod.dart' show Serverpod;
import 'package:test/test.dart';

import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

Link link(String path) => Link.capture(
  url: 'https://example.com/$path',
  title: path,
  savedAt: DateTime.utc(2026, 12, 15),
  source: LinkSource.chromeExtension,
);

void main() {
  late Serverpod pod;
  late Client client;
  late ClientVersions before;

  setUpAll(() async {
    before = ClientVersions.current;
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        minClientVersionsVariable: 'mobile=0.10.0',
      },
    );
    await resetAccounts(pod);
    final session = await pod.createSession();
    late String token;
    try {
      final accounts = Accounts(session);
      final account = await accounts.findOrCreate(
        githubUserId: 7700,
        githubLogin: 'user7700',
      );
      token = (await accounts.createClient(account.id!, 'GH-77 test')).token;
    } finally {
      await session.close();
    }
    client = Client(serverUri(pod).toString())
      ..authKeyProvider = ApiTokenAuth(token);
    await client.link.save([link('one').toData()]);
  });

  tearDownAll(() async {
    client.close();
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
    ClientVersions.current = before;
  });

  final refused = throwsA(
    isA<ClientUpdateRequired>().having(
      (e) => e.message,
      'message',
      contains('Update Atode'),
    ),
  );

  test('GH77-AC10: link.changes and link.list refuse a call with no build, '
      'as an old client sends it', () async {
    await expectLater(client.link.changes(null, 500), refused);
    await expectLater(client.link.list(null, 1), refused);
  });

  test('GH77-AC11: link.changes and link.list refuse a build below the '
      'minimum and name the minimum', () async {
    final old = throwsA(
      isA<ClientUpdateRequired>().having(
        (e) => e.minimumVersion,
        'minimumVersion',
        '0.10.0',
      ),
    );
    await expectLater(
      client.link.changes(null, 500, build: 'mobile/0.9.0'),
      old,
    );
    await expectLater(client.link.list(null, 1, build: 'mobile/0.9.0'), old);
  });

  test('GH77-AC11: a build at the minimum reads the feed', () async {
    final page = await client.link.changes(null, 500, build: 'mobile/0.10.0');
    expect(page.states, hasLength(1));
    final list = await client.link.list(null, 500, build: 'mobile/0.10.0');
    expect(list.links, hasLength(1));
  });

  test('GH77-AC12: a build with another name reads the feed', () async {
    final page = await client.link.list(null, 500, build: 'smoke/1.0.0');
    expect(page.links, hasLength(1));
  });

  test('GH77-AC13: a refused client can still save a link', () async {
    final outcomes = await client.link.save([link('two').toData()]);
    expect(outcomes.single.created, isTrue);
  });
}
