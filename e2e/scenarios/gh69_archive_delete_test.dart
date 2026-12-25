/// GH69-AC15, with GH69-AC6, AC7, and AC8: archive first, then delete, in
/// the web app and in the CLI, against the local server and a stub GitHub.
///
/// Client A is the web app in Chrome. Client B is the compiled `atode`
/// binary, with the token in `ATODE_TOKEN`, so no vault is used. Every link
/// is synthetic (`https://atode-e2e.example/gh69/...`). The check never runs
/// against a deployed server.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:atode_e2e/atode_server_harness.dart';
import 'package:atode_e2e/extension_harness.dart';
import 'package:atode_e2e/stub_github.dart';
import 'package:path/path.dart' as p;
import 'package:atode_e2e/web_navigation.dart';
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

final root = p.normalize(p.join(Directory.current.path, '..'));

final deployedRun =
    (Platform.environment['ATODE_E2E_SERVER_URL'] ?? '').isNotEmpty;

/// Where the screenshots go, for the release evidence.
final evidence = p.join(root, 'build', 'evidence');

const base = 'https://atode-e2e.example/gh69';

/// The archived links that the web app deletes: 1 alone, then 1,000.
const webDeletes = 1001;

void main() {
  group(
    'GH-69 archive and delete',
    skip: deployedRun ? 'needs the local stub GitHub' : false,
    () {
      late StubGitHub github;
      late AtodeServerHarness server;
      late Browser browser;
      late Directory temp;
      late String binary;

      setUpAll(() async {
        final web = p.join(root, 'build', 'web');
        if (!File(p.join(web, 'main.dart.js')).existsSync()) {
          fail('Run `mise run web:build` first: $web has no main.dart.js.');
        }
        temp = Directory.systemTemp.createTempSync('atode-gh69-e2e-');
        final given = Platform.environment['ATODE_E2E_CLI_BINARY'] ?? '';
        if (given.isNotEmpty) {
          binary = given;
        } else {
          binary = p.join(temp.path, 'atode');
          final compiled = await Process.run(Platform.resolvedExecutable, [
            'compile',
            'exe',
            '--output',
            binary,
            p.join(root, 'packages', 'atode_cli', 'bin', 'atode.dart'),
          ]);
          expect(compiled.exitCode, 0, reason: '${compiled.stderr}');
        }
        github = await StubGitHub.start()
          ..userId = 1
          ..login = 'atode-e2e-owner';
        server = AtodeServerHarness(
          root,
          serverEnvironment: {
            ...github.serverEnvironment,
            'ATODE_ALLOWED_GITHUB_IDS': '1',
            'ATODE_WEB_DIR': web,
          },
        );
        await server.setUp();
        await server.start();
        browser = await puppeteer.launch(
          executablePath: ExtensionHarness.chromePath(),
          headless: true,
          defaultViewport: const DeviceViewport(width: 1000, height: 800),
        );
        Directory(evidence).createSync(recursive: true);
      });

      tearDownAll(() async {
        await browser.close();
        await server.tearDown();
        await github.close();
        temp.deleteSync(recursive: true);
      });

      /// Runs the CLI as client B. Fails when its output holds the token.
      Future<({int code, String out, String err})> atode(
        List<String> arguments,
      ) async {
        final result = await Process.run(
          binary,
          arguments,
          environment: {
            for (final entry in Platform.environment.entries)
              if (!entry.key.startsWith('ATODE_')) entry.key: entry.value,
            'ATODE_HOME': p.join(temp.path, 'home'),
            'ATODE_PROFILE': 'gh69',
            'ATODE_TOKEN': server.token,
          },
          includeParentEnvironment: false,
        );
        final out = '${result.stdout}';
        final err = '${result.stderr}';
        expect(out, isNot(contains(server.token)));
        expect(err, isNot(contains(server.token)));
        return (code: result.exitCode, out: out, err: err);
      }

      /// The URLs of every link that client B has, archived ones included.
      Future<Set<String>> clientBUrls() async {
        final synced = await atode(['sync']);
        expect(synced.code, 0, reason: synced.err);
        final listed = await atode(['list', '--all', '--limit', '0', '--json']);
        expect(listed.code, 0, reason: listed.err);
        final document = jsonDecode(listed.out) as Map<String, Object?>;
        return {
          for (final link in document['links']! as List<Object?>)
            (link! as Map<String, Object?>)['url']! as String,
        };
      }

      LinkData synthetic(String path, int minute, {bool archived = true}) {
        final savedAt = DateTime.utc(
          2026,
          12,
          1,
        ).add(Duration(minutes: minute));
        return LinkData(
          url: '$base/$path',
          normalizedUrl: '$base/$path',
          title: 'GH69 $path',
          savedAt: savedAt,
          tags: const [],
          favorite: false,
          archivedAt: archived ? savedAt.add(const Duration(hours: 1)) : null,
          source: 'chromeExtension',
        );
      }

      Future<void> screenshot(Page page, String name) async {
        // The archive holds 1,000 rows: keep the top of the page only.
        await page.evaluate<void>('() => window.scrollTo(0, 0)');
        final bytes = await page.screenshot(
          clip: const Rectangle(0, 0, 1000, 800),
        );
        File(p.join(evidence, name)).writeAsBytesSync(bytes);
      }

      Future<int> count(Page page, String selector) async =>
          (await page.$$(selector)).length;

      Future<String> text(Page page, String selector) async =>
          (await page.$eval<String>(selector, 'e => e.textContent')) ?? '';

      test('GH69-AC15: the web app and the CLI delete archived links, and '
          'the other client drops them', () async {
        // Another client archived the links: 1,001 for the web app, 2 for
        // the CLI. One link stays live.
        final links = [
          for (var i = 0; i < webDeletes; i++) synthetic('web/$i', i),
          synthetic('cli/a', 2000),
          synthetic('cli/b', 2001),
          synthetic('live', 2002, archived: false),
        ];
        final seeding = server.client();
        try {
          for (var start = 0; start < links.length; start += 100) {
            final end = start + 100 < links.length ? start + 100 : links.length;
            await seeding.link.save(links.sublist(start, end));
          }
        } finally {
          seeding.close();
        }

        // Client B gets every link.
        final login = await atode(['login', '--token', '--server', server.url]);
        expect(login.code, 0, reason: login.err);
        expect(await clientBUrls(), hasLength(links.length));
        print('client B before: ${links.length} links');

        // GH69-AC8: the CLI refuses the live link, then deletes 2 archived.
        final refused = await atode(['delete', '$base/live']);
        expect(refused.code, 1);
        expect(refused.err, contains('is not archived. Archive it first'));
        final deleted = await atode(['delete', '$base/cli/a', '$base/cli/b']);
        expect(deleted.code, 0, reason: deleted.err);
        expect(deleted.out, contains('Deleted 2 archived links. Synced.'));
        print('cli: ${deleted.out.trim().split('\n').last}');

        // Client A: sign in to the web app and open the archive view.
        final context = await browser.createIncognitoBrowserContext();
        addTearDown(context.close);
        final page = await context.newPage();
        final deleteCalls = <String>[];
        page.onRequest.listen((request) {
          final body = request.postData ?? '';
          if (request.url.contains('deleteArchivedLinks') ||
              body.contains('deleteArchivedLinks')) {
            deleteCalls.add(request.url);
          }
        });
        await page.goto(server.url, wait: Until.networkIdle);
        await Future.wait([
          page.waitForNavigation(wait: Until.networkIdle),
          page.click('[data-action="sign-in"]'),
        ]);
        await page.waitForSelector('[data-action="open-archive"]');
        await page.click('[data-action="open-archive"]');
        await page.waitForSelector('[data-test="archived-link"]');
        // GH69-AC18: the view reads one page of 500, and more on request.
        expect(await count(page, '[data-test="archived-link"]'), 500);
        await screenshot(page, 'gh69-archive-view.png');
        // 1,001 links are 3 pages: "Show more" two times.
        for (final shown in [1000, webDeletes]) {
          await page.waitForSelector(
            '[data-action="more-archived"]:not([disabled])',
          );
          await page.click('[data-action="more-archived"]');
          await page.waitForFunction(
            '(n) => document.querySelectorAll(\'[data-test="archived-link"]\')'
            '.length === n',
            args: [shown],
          );
        }
        expect(await count(page, '[data-action="more-archived"]'), 0);

        // GH69-AC6: delete one link. Cancel first: nothing changes.
        const first = '[data-test="archived-link"] [data-action="delete-one"]';
        await page.click(first);
        await page.waitForSelector('[data-test="delete-question"]');
        expect(
          await text(page, '[data-test="delete-question"]'),
          allOf(
            contains('Delete 1 archived link?'),
            contains('This cannot be undone.'),
          ),
        );
        await expectWebFocus(page, '[data-action="cancel-delete"]');
        await screenshot(page, 'gh69-delete-one-question.png');
        await page.click('[data-action="cancel-delete"]');
        await page.waitForSelector(
          '[data-test="delete-question"]',
          hidden: true,
        );
        expect(deleteCalls, isEmpty);
        await expectWebFocus(page, first);
        await page.click(first);
        await page.click('[data-action="confirm-delete"]');
        await page.waitForFunction(
          '(n) => document.querySelectorAll(\'[data-test="archived-link"]\')'
          '.length === n',
          args: [webDeletes - 1],
        );
        expect(deleteCalls, hasLength(1));

        // GH69-AC7: select all, then delete 1,000 links.
        // The page is busy until the links reload. Wait for the box.
        await page.waitForSelector(
          '[data-action="select-all"]:not([disabled])',
        );
        await page.click('[data-action="select-all"]');
        await page.waitForFunction(
          '() => document.querySelector(\'[data-action="delete-selected"]\')'
          '.textContent !== "Delete selected (0)"',
        );
        expect(
          await text(page, '[data-action="delete-selected"]'),
          'Delete selected (1,000)',
        );
        await page.click('[data-action="delete-selected"]');
        await page.waitForSelector('[data-test="delete-question"]');
        expect(
          await text(page, '[data-test="delete-question"]'),
          contains('Delete 1,000 archived links?'),
        );
        await screenshot(page, 'gh69-delete-all-question.png');
        await page.click('[data-action="confirm-delete"]');
        await page.waitForSelector(
          '[data-test="no-archived"]',
          timeout: const Duration(minutes: 2),
        );
        expect(deleteCalls, hasLength(11));
        await screenshot(page, 'gh69-archive-empty.png');
        print('web: ${deleteCalls.length} deleteArchivedLinks calls');

        // GH69-AC15: client B drops the deleted links at its next sync.
        expect(await clientBUrls(), {'$base/live'});
        print('client B after: 1 link');

        // The server keeps each row as a tombstone.
        final reader = server.client();
        try {
          final tombstones = <String>{};
          String? cursor;
          var more = true;
          while (more) {
            final page = await reader.link.changes(
              cursor,
              500,
              build: 'e2e/1.0.0',
            );
            for (final state in page.states) {
              if (state.deletedAt != null) tombstones.add(state.link.url);
            }
            cursor = page.cursor;
            more = page.hasMore;
          }
          expect(tombstones, hasLength(webDeletes + 2));
          print('server: ${tombstones.length} tombstones, rows kept');
        } finally {
          reader.close();
        }
      });
    },
  );
}
