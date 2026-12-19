/// GH-54 end-to-end checks: sign in once on each device (GH54-AC43 to
/// AC45). The compiled `atode` binary, the built extension in Chrome, and a
/// real local Atode server.
///
/// Every token here is synthetic: the check makes it and gives the server
/// only its hash. The check moves time by changing the times of rows in
/// its own database. It runs against a local server only.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));
final server = AtodeServerHarness(root);
final chrome = ExtensionHarness(root);

final run = [
  for (var i = 0; i < 4; i++)
    Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

late Directory temp;
late String binary;

/// Everything the check printed or got from a program, to search for a
/// token at the end (GH54-AC45).
final seen = StringBuffer();

void note(String line) {
  seen.writeln(line);
  print(line);
}

String _random43() => base64Url
    .encode([for (var i = 0; i < 32; i++) Random.secure().nextInt(256)])
    .replaceAll('=', '');

String sha(String text) => sha256.convert(utf8.encode(text)).toString();

/// Makes a device of the owner's account with a new `atode_` token, as the
/// web app does, and returns the client id and the token. The database
/// gets only the hash.
Future<({String clientId, String token})> newDevice(String label) async {
  final token = 'atode_${_random43()}';
  final id = await server.sql(
    'WITH c AS (INSERT INTO client (id, "accountId", label, "createdAt") '
    "SELECT gen_random_uuid(), id, '$label', now() FROM account "
    'WHERE "githubUserId" = 1 RETURNING id), '
    't AS (INSERT INTO api_token ("tokenHash", "clientId", "createdAt") '
    "SELECT '${sha(token)}', id, now() FROM c) "
    'SELECT id FROM c',
  );
  expect(id, hasLength(36), reason: 'no client id: $id');
  return (clientId: id, token: token);
}

/// The device session row of [clientId]: its refresh hash, or null.
Future<String?> refreshHashOf(String clientId) async {
  final hash = await server.sql(
    'SELECT "refreshHash" FROM device_session '
    "WHERE \"clientId\" = '$clientId'",
  );
  return hash.isEmpty ? null : hash;
}

Future<int> count(String table, String clientId) async => int.parse(
  await server.sql(
    'SELECT count(*) FROM $table WHERE "clientId" = \'$clientId\'',
  ),
);

Future<bool> revoked(String clientId) async =>
    await server.sql(
      'SELECT "revokedAt" IS NOT NULL FROM client WHERE id = \'$clientId\'',
    ) ==
    't';

typedef Result = ({int code, String out, String err});

/// Runs the binary for [profile]. Its output goes to [seen].
Future<Result> atode(
  String profile,
  List<String> arguments, {
  String? input,
  String? environmentToken,
}) async {
  final process = await Process.start(
    binary,
    arguments,
    environment: {
      for (final entry in Platform.environment.entries)
        if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
      'ATODE_HOME': p.join(temp.path, 'home'),
      'ATODE_PROFILE': profile,
      'ATODE_TOKEN': ?environmentToken,
    },
    includeParentEnvironment: false,
  );
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  if (input != null) process.stdin.write(input);
  await process.stdin.close();
  final result = (code: await process.exitCode, out: await out, err: await err);
  seen
    ..writeln(result.out)
    ..writeln(result.err);
  return result;
}

Future<String?> textOf(Page page, String selector) => page.evaluate<String?>(
  '(s) => document.querySelector(s)?.textContent ?? null',
  args: [selector],
);

void main() {
  if ((Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty) {
    test(
      'GH54-AC43: device sessions',
      () {},
      skip: 'It changes row times in its own database: local server only.',
    );
    return;
  }

  final cliProfile = 'e2e-54-$run';
  final oldProfile = 'e2e-54-old-$run';
  final loggedIn = <String>{};

  setUpAll(() async {
    temp = Directory.systemTemp.createTempSync('atode-gh54-e2e-');
    binary = p.join(temp.path, 'atode');
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      '--output',
      binary,
      p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
    ]);
    expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
    await server.setUp();
    await server.start();
  });

  tearDownAll(() async {
    for (final profile in loggedIn) {
      await atode(profile, ['logout']);
    }
    await server.tearDown();
    temp.deleteSync(recursive: true);
  });

  group('the server alone', () {
    Client bare() {
      final client = Client(server.url);
      addTearDown(client.close);
      return client;
    }

    Future<int> statusOf(String token) async {
      final client = Client(server.url)..authKeyProvider = ApiTokenAuth(token);
      try {
        await client.link.list(null, 1, build: 'e2e/1.0.0');
        return 200;
      } on ServerpodClientHttpException catch (error) {
        return error.statusCode;
      } finally {
        client.close();
      }
    }

    Future<int> refreshStatus(String token) async {
      try {
        await bare().device.refresh(token);
        return 200;
      } on ServerpodClientHttpException catch (error) {
        return error.statusCode;
      }
    }

    test('GH54-AC43: rotation, and reuse detection signs the device '
        'out', () async {
      final device = await newDevice('E2E stolen laptop');
      final first = await bare().device.start(device.token);
      expect(await statusOf(device.token), 401, reason: 'traded one time');
      expect(await count('api_token', device.clientId), 0);
      final second = await bare().device.refresh(first.refreshToken);
      expect(await statusOf(first.accessToken), 401);
      expect(await statusOf(second.accessToken), 200);
      expect(await count('device_session', device.clientId), 1);
      note(
        'rotation: the old access token gets 401, the new one 200, and '
        'the device has 1 session row',
      );

      // A minute passes. Then somebody uses the first refresh token again.
      await server.sql(
        'UPDATE device_session SET "rotatedAt" = now() at time zone \'utc\' '
        "- interval '61 seconds' WHERE \"clientId\" = '${device.clientId}'",
      );
      expect(await refreshStatus(first.refreshToken), 401);
      expect(await count('device_session', device.clientId), 0);
      expect(await revoked(device.clientId), isTrue);
      expect(await statusOf(second.accessToken), 401);
      expect(await refreshStatus(second.refreshToken), 401);
      note(
        'reuse: the second use of a refresh token got 401, deleted the '
        'session row, and revoked the device; its newest tokens get 401',
      );
    });

    test('GH54-AC43: the own token of the server is not traded', () async {
      await expectLater(
        bare().device.start(server.token),
        throwsA(isA<TokenNotTraded>()),
      );
      expect(await statusOf(server.token), 200);
      note(
        'own token: device.start answers TokenNotTraded, and the token '
        'still works',
      );
    });
  });

  group('the CLI', () {
    final hasVault = Platform.isMacOS;

    test(
      'GH54-AC43: login trades the pasted token, a later command refreshes '
      'silently, and 30 idle days sign the profile out',
      skip: hasVault ? false : 'needs the macOS Keychain',
      () async {
        final device = await newDevice('E2E CLI');
        final login = await atode(cliProfile, [
          'login',
          '--token',
          '--server',
          server.url,
        ], input: '${device.token}\n');
        expect(login.code, 0, reason: login.err);
        loggedIn.add(cliProfile);
        expect(await count('api_token', device.clientId), 0);
        final first = await refreshHashOf(device.clientId);
        expect(first, isNotNull);
        note(
          'login: exit 0; the atode_ token row is gone and the device has '
          'a session row',
        );

        // The next commands use the stored access token: no rotation.
        expect((await atode(cliProfile, ['whoami'])).code, 0);
        expect((await atode(cliProfile, ['sync'])).code, 0);
        expect(await refreshHashOf(device.clientId), first);

        // Two hours pass on the server: the access token ran out.
        await server.sql(
          'UPDATE device_session SET "accessIssuedAt" = '
          "now() at time zone 'utc' - interval '2 hours' "
          "WHERE \"clientId\" = '${device.clientId}'",
        );
        final sync = await atode(cliProfile, ['sync']);
        expect(sync.code, 0, reason: sync.err);
        final second = await refreshHashOf(device.clientId);
        expect(second, isNot(first));
        expect(await count('device_session', device.clientId), 1);
        note(
          'silent refresh: after the access token ran out, "atode sync" '
          'exits 0, the refresh hash changed, and there is still 1 row',
        );

        // No file of the profile holds a token.
        final folder = Directory(p.join(temp.path, 'home', cliProfile));
        for (final file in folder.listSync(recursive: true).whereType<File>()) {
          expect(
            file.readAsStringSync(),
            isNot(contains('atode_')),
            reason: file.path,
          );
        }

        // Thirty days with no use.
        await server.sql(
          'UPDATE device_session SET "lastUsedAt" = '
          "now() at time zone 'utc' - interval '30 days' "
          "WHERE \"clientId\" = '${device.clientId}'",
        );
        final idle = await atode(cliProfile, ['whoami']);
        expect(idle.code, 2, reason: idle.out);
        expect(idle.err, contains('The server refused the token.'));
        expect(await revoked(device.clientId), isFalse);
        note(
          'idle: after 30 days with no use, "atode whoami" exits 2 with '
          '"${idle.err.trim()}"; the device is not revoked',
        );
      },
    );

    test(
      'GH54-AC43: with ATODE_TOKEN there is no trade, and a revoke in the '
      'web app ends a device session at once',
      skip: hasVault ? false : 'needs the macOS Keychain',
      () async {
        final script = await newDevice('E2E script');
        final setup = await atode(oldProfile, [
          'login',
          '--server',
          server.url,
        ], environmentToken: script.token);
        expect(setup.code, 0, reason: setup.err);
        final sync = await atode(oldProfile, [
          'sync',
        ], environmentToken: script.token);
        expect(sync.code, 0, reason: sync.err);
        expect(await count('api_token', script.clientId), 1);
        expect(await refreshHashOf(script.clientId), isNull);
        note(
          'ATODE_TOKEN: login and sync exit 0 and make no trade; the '
          'atode_ token row stays',
        );

        final device = await newDevice('E2E CLI to revoke');
        final login = await atode(oldProfile, [
          'login',
          '--token',
          '--server',
          server.url,
        ], input: '${device.token}\n');
        expect(login.code, 0, reason: login.err);
        loggedIn.add(oldProfile);
        expect(await refreshHashOf(device.clientId), isNotNull);

        // The person revokes the device in the web app: the account call
        // with the session cookie and the Origin of the web app.
        final cookie = _random43();
        await server.sql(
          'INSERT INTO web_session ("sessionHash", "accountId", "createdAt") '
          "SELECT '${sha(cookie)}', id, now() at time zone 'utc' "
          'FROM account WHERE "githubUserId" = 1',
        );
        final http = HttpClient();
        addTearDown(() => http.close(force: true));
        final request = await http.postUrl(Uri.parse('${server.url}account'));
        request.headers
          ..set('content-type', 'application/json')
          ..set('origin', server.url.substring(0, server.url.length - 1))
          ..set('cookie', 'atode_session=$cookie');
        request.write(
          jsonEncode({'method': 'revokeClient', 'clientId': device.clientId}),
        );
        final response = await request.close();
        await response.drain<void>();
        expect(response.statusCode, 200);
        expect(await count('device_session', device.clientId), 0);

        final after = await atode(oldProfile, ['whoami']);
        expect(after.code, 2, reason: after.out);
        expect(after.err, contains('The server refused the token.'));
        note(
          'revoke: the web app call answers 200 and deletes the session '
          'row; the next "atode whoami" exits 2 with '
          '"${after.err.trim()}"',
        );
      },
    );
  });

  group('the extension', () {
    setUpAll(chrome.setUp);
    tearDownAll(chrome.tearDown);

    Future<Page> openOptions() async {
      final options = await chrome.browser.newPage();
      await options.goto(chrome.extensionUrl('options.html'));
      await options.waitForSelector('[data-test="server-url"]');
      return options;
    }

    Future<void> waitForNotice(Page page, String text) async {
      await page.bringToFront();
      await ExtensionHarness.eventually(
        () async =>
            (await textOf(page, '[data-test="notice"]'))?.contains(text) ??
            false,
        reason: 'Expected the notice "$text".',
      );
    }

    test('GH54-AC44: an installed extension trades its stored token, a '
        'save trades a pasted token, the options page shows no token, and a '
        'sync after the access token ran out works', () async {
      // An extension from an earlier version: the settings hold the bare
      // atode_ token. Its next sync trades it (the one-time migration).
      final old = await newDevice('E2E Chrome, earlier version');
      await chrome.inWorker<bool>(
        "async (settings) => { await chrome.storage.local.set("
        "{'atode.settings.v1': settings}); return true; }",
        [
          {'serverUrl': server.url, 'token': old.token},
        ],
      );
      final first0 = await chrome.openPage('gh54-migration');
      expect(await chrome.saveThroughWorker(first0), '✓');
      await first0.close();
      final migrated = chrome.pageUrl('gh54-migration');
      await ExtensionHarness.eventually(
        () async =>
            await server.sql(
              'SELECT count(*) FROM link WHERE url = \'$migrated\'',
            ) ==
            '1',
        reason: 'The server never got $migrated.',
      );
      expect(await count('api_token', old.clientId), 0);
      expect(await refreshHashOf(old.clientId), isNotNull);
      note(
        'extension migration: an extension with a stored atode_ token '
        'synced a saved page; the atode_ token row is gone and the device '
        'has a session row',
      );

      final device = await newDevice('E2E Chrome');
      final options = await openOptions();
      await ExtensionHarness.openTokenSection(options);
      for (final (selector, value) in [
        ('[data-test="server-url"]', server.url),
        ('[data-test="token"]', device.token),
      ]) {
        await options.click(selector, clickCount: 3);
        await options.keyboard.press(Key.backspace);
        await options.type(selector, value);
      }
      await options.click('[data-action="save"]');
      await waitForNotice(options, 'Connected.');
      expect(await count('api_token', device.clientId), 0);
      final first = await refreshHashOf(device.clientId);
      expect(first, isNotNull);

      // Where the tokens are: the kind of each stored value, never the
      // value.
      final settings =
          await chrome.stored('atode.settings.v1') as Map<dynamic, dynamic>;
      expect('${settings['token']}', startsWith('atode_rt_'));
      expect(sha('${settings['token']}'), first);
      final kinds = await chrome.inWorker<Map<dynamic, dynamic>>(
        '''async () => {
        const local = JSON.stringify(await chrome.storage.local.get(null));
        const session = JSON.stringify(await chrome.storage.session.get(null));
        return {
          localAccess: local.includes('atode_at_'),
          sessionAccess: session.includes('atode_at_'),
          sessionRefresh: session.includes('atode_rt_'),
        };
      }''',
      );
      expect(kinds, {
        'localAccess': false,
        'sessionAccess': true,
        'sessionRefresh': false,
      });
      note(
        'extension save: "Connected."; the refresh token is in '
        'chrome.storage.local and the access token only in '
        'chrome.storage.session',
      );

      // The options page, opened again, has no token.
      await options.close();
      final again = await openOptions();
      await again.waitForSelector('[data-test="signed-in"]');
      final value = await again.evaluate<String>(
        '() => document.querySelector(\'[data-test="token"]\').value',
      );
      expect(value, '');
      expect(await again.content, isNot(contains('atode_')));
      // A save with the empty field keeps the sign-in.
      await ExtensionHarness.openTokenSection(again);
      await again.click('[data-action="save"]');
      await waitForNotice(again, 'Connected.');
      expect(await refreshHashOf(device.clientId), first);
      await again.close();
      note(
        'options page: the token field is empty, the page says that the '
        'browser is signed in, and a save with the empty field keeps the '
        'sign-in',
      );

      // Two hours pass on the server, then the person saves a page.
      await server.sql(
        'UPDATE device_session SET "accessIssuedAt" = '
        "now() at time zone 'utc' - interval '2 hours' "
        "WHERE \"clientId\" = '${device.clientId}'",
      );
      final page = await chrome.openPage('gh54-after-refresh');
      expect(await chrome.saveThroughWorker(page), '✓');
      await page.close();
      final url = chrome.pageUrl('gh54-after-refresh');
      await ExtensionHarness.eventually(
        () async =>
            await server.sql(
              'SELECT count(*) FROM link WHERE url = \'$url\'',
            ) ==
            '1',
        reason: 'The server never got $url.',
      );
      expect(await refreshHashOf(device.clientId), isNot(first));
      expect(await count('device_session', device.clientId), 1);
      note(
        'extension silent refresh: after the access token ran out, a '
        'saved page reached the server, and the refresh hash changed',
      );
    });
  });

  test('GH54-AC45: no output of this check holds a token', () {
    // Any of the three token kinds: the prefix and at least 20 more
    // characters of a token.
    final token = RegExp('atode_[A-Za-z0-9_-]{20,}');
    expect(token.hasMatch('$seen'), isFalse);
    expect(token.hasMatch(server.log), isFalse);
    expect(server.log, isNot(isEmpty));
    note(
      'no token: the outputs of the programs and the server log '
      '(${const LineSplitter().convert(server.log).length} lines) hold no '
      'token',
    );
  });
}
