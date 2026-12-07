/// M8-AC22: a browser signs in with GitHub through the local server and a
/// stub GitHub. Real GitHub sign-in cannot be automated; the deployed check
/// of the real flow is one manual sign-in by the owner.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:puppeteer/protocol/network.dart' show CookieSameSite;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

/// A deployed server cannot use the stub GitHub.
final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

void main() {
  group(
    'M8 sign-in',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late Browser browser;

      setUpAll(() async {
        github = await StubGitHub.start();
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            // The owner (id 1) only. Id 2 is not invited.
            'ATODE_ALLOWED_GITHUB_IDS': '1',
          },
        );
        await server.setUp();
        await server.start();
        browser = await puppeteer.launch(
          executablePath: ExtensionHarness.chromePath(),
          headless: true,
        );
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
      });

      /// Opens sign-in in a fresh incognito context and returns the page where
      /// the redirects end.
      Future<Page> signIn() async {
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        await page.goto(
          '${server.url}auth/github/start',
          wait: Until.domContentLoaded,
        );
        return page;
      }

      /// Calls an account endpoint method from the page, as the web app will.
      Future<(int, String)> callAccount(Page page, String method) async {
        final reply = await page.evaluate<Map<dynamic, dynamic>>(
          '''async (method) => {
        const r = await fetch('/account', {
          method: 'POST',
          headers: {'Content-Type': 'application/json'},
          body: JSON.stringify({method}),
        });
        return {status: r.status, body: await r.text()};
      }''',
          args: [method],
        );
        return (reply['status'] as int, reply['body'] as String);
      }

      test('M8-AC22: a user who is not invited gets "not invited"', () async {
        github
          ..userId = 2
          ..login = 'atode-e2e-stranger';
        final page = await signIn();
        expect(page.url, '${server.url}?signin=not-invited');
        final cookies = await page.cookies();
        expect([
          for (final c in cookies) c.name,
        ], isNot(contains('atode_session')));
        final (status, _) = await callAccount(page, 'me');
        expect(status, HttpStatus.unauthorized);
      });

      test('M8-AC22: the owner signs in and gets the session cookie', () async {
        github
          ..userId = 1
          ..login = 'atode-e2e-owner';
        final page = await signIn();
        expect(page.url, server.url);

        final session = (await page.cookies()).where(
          (c) => c.name == 'atode_session',
        );
        expect(session, hasLength(1));
        // Check the attributes only. Never print the value.
        expect(session.single.httpOnly, isTrue);
        expect(session.single.secure, isTrue);
        expect(session.single.sameSite, CookieSameSite.strict);

        final (meStatus, me) = await callAccount(page, 'me');
        expect(meStatus, HttpStatus.ok);
        expect(jsonDecode(me), containsPair('githubLogin', 'atode-e2e-owner'));

        // The owner's account holds the client that the M7 token became.
        final (listStatus, clients) = await callAccount(page, 'listClients');
        expect(listStatus, HttpStatus.ok);
        expect([
          for (final c in jsonDecode(clients) as List) c['label'],
        ], contains('Migrated client'));
      });
    },
  );
}
