import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart'
    show DeviceCredential, ServerpodClientUnknownHttpException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'harness.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());

  Link remote(int i, {String? title, String? url}) => Link.capture(
    url: url ?? 'https://example.com/$i',
    title: title ?? 'Link $i',
    savedAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: i)),
    source: LinkSource.chromeExtension,
  );

  /// Puts [links] on the server and syncs them down.
  Future<void> seed(Iterable<Link> links) async {
    for (final link in links) {
      h.server.put(LinkState.created(link));
    }
    await h.signIn();
    expect(await h.run(['sync']), 0, reason: '${h.err}');
  }

  group('sign-in', () {
    test('GH34-AC5: login --token checks the pasted token, stores it in '
        'the vault, and stores the server URL', () async {
      final code = await h.run([
        'login',
        '--token',
        '--server',
        'https://atode.example',
      ]);
      expect(code, 0, reason: '${h.err}');
      expect(await h.vault.read('default'), token);
      expect(
        await ProfileSettings(h.area()).serverUrl(),
        'https://atode.example/',
      );
      expect(h.opens, ['https://atode.example/']);
      expect(
        '${h.out}',
        'Signed in on https://atode.example/. The token is in memory.\n',
      );
      // Nothing in the profile store holds the token.
      expect(h.area().values.values.join(), isNot(contains(token)));
    });

    test('GH34-AC5: the default server is the production server', () async {
      await h.signIn();
      expect(h.opens, ['https://atode.nakamadevs.com/']);
    });

    test(
      'GH34-AC5: a token that the server refuses is not stored, exit 2',
      () async {
        h.pasted = 'atode_wrong-token-wrong-token-wrong-token';
        expect(await h.run(['login', '--token']), 2);
        expect(await h.vault.read('default'), isNull);
        expect(await ProfileSettings(h.area()).serverUrl(), isNull);
        expect('${h.err}', contains('The server refused the token'));
        expect('${h.err}', isNot(contains('wrong-token')));
      },
    );

    test('GH34-AC5: no token on standard input is exit 2', () async {
      for (final pasted in [null, '', '   ', 'two words']) {
        h.pasted = pasted;
        expect(await h.run(['login', '--token']), 2, reason: '$pasted');
        expect(await h.vault.read('default'), isNull);
      }
    });

    test('GH34-AC5: a token is never a command-line argument', () async {
      expect(await h.run(['login', '--token=$tokenLike']), 1);
      expect(await h.run(['login', '--token', tokenLike]), 1);
      expect(await h.vault.read('default'), isNull);
      expect('${h.err}', isNot(contains(tokenLike)));
    });

    test(
      'GH34-AC5: a server URL must be https, or http on this computer',
      () async {
        expect(
          await h.run(['login', '--token', '--server', 'http://atode.example']),
          1,
        );
        expect(await h.run(['login', '--server', 'ftp://x']), 1);
        expect(await h.run(['login', '--server', 'not a url']), 1);
        expect(await h.vault.read('default'), isNull);
        expect(h.opened, isEmpty);
        expect(
          await h.run([
            'login',
            '--token',
            '--server',
            'http://127.0.0.1:8080',
          ]),
          0,
          reason: '${h.err}',
        );
        expect(
          await h.run([
            'login',
            '--token',
            '--server',
            'http://localhost:8080/',
          ]),
          0,
        );
      },
    );

    test(
      'GH34-AC17: login with no network is exit 3 and stores nothing',
      () async {
        h.reachable = false;
        expect(await h.run(['login', '--token']), 3);
        expect(await h.vault.read('default'), isNull);
        expect('${h.err}', contains('could not reach the server'));
      },
    );

    test('GH34-AC7: with ATODE_TOKEN set, login checks it, stores the '
        'server URL, and stores no token', () async {
      h.environment['ATODE_TOKEN'] = token;
      h.pasted = null;
      expect(await h.run(['login']), 0, reason: '${h.err}');
      expect(await h.vault.read('default'), isNull);
      expect(
        await ProfileSettings(h.area()).serverUrl(),
        'https://atode.nakamadevs.com/',
      );
      expect('${h.out}', contains('ATODE_TOKEN'));
      expect(await h.run(['whoami']), 0);
      expect('${h.out}', contains('The server accepts the token'));
    });

    test('GH34-AC7: when the vault cannot store, the error names '
        'ATODE_TOKEN, exit 2', () async {
      final code = await runAtode(
        ['login', '--token'],
        io: CliIo(
          out: h.out,
          err: h.err,
          readSecret: (_) async => token,
          environment: const {},
        ),
        services: (profile) => AtodeService(
          profile: profile,
          area: h.area(),
          vault: _BrokenVault(),
          open: h.service(profile).open,
        ),
      );
      expect(code, 2);
      expect('${h.err}', contains('ATODE_TOKEN'));
      expect('${h.err}', isNot(contains(token)));
    });

    test('GH34-AC3: login with no --token signs in in the browser, and '
        'stores the device session in the vault', () async {
      expect(
        await h.run(['login', '--server', 'https://atode.example']),
        0,
        reason: '${h.err}',
      );
      final authorize = Uri.parse(h.opened.single);
      expect(authorize.origin, 'https://atode.example');
      expect(authorize.path, '/oauth/authorize');
      expect(authorize.queryParameters['client_id'], 'atode-cli');
      expect(
        authorize.queryParameters['redirect_uri'],
        'http://127.0.0.1:49152/callback',
      );
      expect(authorize.queryParameters['label'], 'atode on test-host');
      expect(authorize.queryParameters['code_challenge_method'], 'S256');
      final (path, form) = h.posts.single;
      expect(path, '/oauth/token');
      expect(form['code'], 'synthetic-code');
      final stored = DeviceCredential.decode(await h.vault.read('default'))!;
      expect(stored.token, Harness.handoffRefresh);
      expect(stored.rotates, isTrue);
      expect(
        await ProfileSettings(h.area()).serverUrl(),
        'https://atode.example/',
      );
      expect(
        '${h.out}',
        'Signed in on https://atode.example/. The sign-in is in memory.\n',
      );
      expect('${h.err}', contains('Opening the browser'));
      // No output holds the code, the verifier, or a token.
      for (final text in ['${h.out}', '${h.err}']) {
        expect(text, isNot(contains(form['code_verifier']!)));
        expect(text, isNot(contains('synthetic-code')));
        expect(text, isNot(contains('atode_at_')));
      }
      // The profile store holds no token.
      expect(
        h.area().values.values.join(),
        isNot(contains(Harness.handoffRefresh)),
      );
      expect(await h.run(['whoami']), 0, reason: '${h.err}');
    });

    test('GH53-AC27: a second login sends the same installation '
        'ID', () async {
      await h.run(['login']);
      await h.run(['login']);
      final ids = [
        for (final url in h.opened)
          Uri.parse(url).queryParameters['installation_id'],
      ];
      expect(ids, hasLength(2));
      expect(ids.first, isNotNull);
      expect(ids.first, ids.last);
    });

    test('GH34-AC4: a denied sign-in and a wrong issuer store nothing, '
        'exit 2', () async {
      h.browser = (authorize) => Uri(
        path: '/callback',
        queryParameters: {
          'error': 'access_denied',
          'state': authorize.queryParameters['state']!,
          'iss': authorize.origin,
        },
      ).toString();
      expect(await h.run(['login']), 2);
      expect('${h.err}', contains('denied'));
      // A wrong state does not end the wait: see browser_sign_in_test.
      h.browser = (authorize) => Uri(
        path: '/callback',
        queryParameters: {
          'code': 'c',
          'state': authorize.queryParameters['state']!,
          'iss': 'https://other.example',
        },
      ).toString();
      expect(await h.run(['login']), 2);
      expect(await h.vault.read('default'), isNull);
      expect(h.posts, isEmpty);
    });

    test('GH34-AC17: a browser login with no network is exit 3', () async {
      h.reachable = false;
      expect(await h.run(['login']), 3);
      expect(await h.vault.read('default'), isNull);
    });

    test('login --json prints one document, and no note', () async {
      expect(await h.run(['login', '--json']), 0, reason: '${h.err}');
      expect(h.json['schema'], 'atode.cli.v1');
      expect('${h.err}', isEmpty);
    });

    test('login --no-browser prints the address and opens nothing', () async {
      final run = h.run(['login', '--no-browser']);
      await pumpEventQueue();
      expect(h.opened, isEmpty);
      final address = Uri.parse('${h.err}'.trim().split('\n').last);
      expect(address.path, '/oauth/authorize');
      h.answerLogin(address);
      expect(await run, 0, reason: '${h.err}');
      expect(await h.vault.read('default'), isNotNull);
    });

    test('login --no-browser does not go with --token or --json', () async {
      expect(await h.run(['login', '--no-browser', '--token']), 1);
      expect(await h.run(['login', '--no-browser', '--json']), 1);
      expect(h.opened, isEmpty);
    });

    test('GH53-AC28: logout ends a device session on the server', () async {
      await h.run(['login']);
      h.posts.clear();
      expect(await h.run(['logout']), 0);
      expect(h.posts.single.$1, '/oauth/revoke');
      expect(h.posts.single.$2, {'token': Harness.handoffRefresh});
      expect('${h.out}', contains('the server ended the sign-in'));
      expect('${h.out}', isNot(contains('still works')));
      expect(await h.vault.read('default'), isNull);
    });

    test('GH53-AC28: logout deletes the sign-in when the server does not '
        'answer, and says that it still works', () async {
      await h.run(['login']);
      h.postStatus = 503;
      expect(await h.run(['logout']), 0);
      expect(await h.vault.read('default'), isNull);
      expect('${h.out}', contains('still works'));
    });

    test('GH34-AC8: logout deletes the token, keeps the links, and says '
        'that the token still works', () async {
      await h.signIn();
      await h.run(['save', 'https://example.com/a']);
      expect(await h.run(['logout']), 0);
      expect(await h.vault.read('default'), isNull);
      expect('${h.out}', contains('still works'));
      expect('${h.out}', contains('web app'));
      expect(await h.run(['list']), 0);
      expect('${h.out}', contains('https://example.com/a'));
      expect(await h.run(['logout']), 0);
      expect('${h.out}', contains('No token'));
    });

    test('GH34-AC17: whoami with no token is exit 2, with a refused '
        'token exit 2, and with no network exit 3', () async {
      expect(await h.run(['whoami']), 2);
      expect('${h.err}', contains('atode login'));
      await h.signIn();
      expect(await h.run(['whoami']), 0);
      expect(
        '${h.out}',
        'Signed in on https://atode.nakamadevs.com/ (profile "default", '
            'token in memory). The server accepts the token.\n',
      );
      h.reachable = false;
      expect(await h.run(['whoami']), 3);
      h.reachable = true;
      await h.vault.write('default', 'atode_revoked-token-revoked-token-0000');
      expect(await h.run(['whoami']), 2);
      expect('${h.err}', contains('The server refused the token'));
    });

    test(
      'GH34-AC9: each profile has its own token and its own links',
      () async {
        await h.signIn();
        await h.run(['save', 'https://example.com/a']);
        expect(await h.run(['--profile', 'alfred', 'list']), 0);
        expect('${h.out}', isEmpty);
        expect(await h.run(['whoami', '--profile', 'alfred']), 2);
        h.environment['ATODE_PROFILE'] = 'alfred';
        expect(await h.run(['whoami']), 2);
        expect(await h.run(['whoami', '--profile', 'default']), 0);
        expect(await h.run(['list', '--profile', '../x']), 1);
      },
    );
  });

  group('save', () {
    test('GH34-AC10: with no network, save stores the link, queues it, and '
        'exits 0', () async {
      await h.signIn();
      h.reachable = false;
      expect(await h.run(['save', 'https://example.com/a']), 0);
      expect(
        '${h.out}',
        'Saved 2dce0a4c; will sync later (could not reach the server).\n',
      );
      expect(h.server.states, isEmpty);
      h.reachable = true;
      expect(await h.run(['sync']), 0);
      expect('${h.out}', 'Synced: 1 sent, 1 received.\n');
      expect(h.server.states.keys, ['https://example.com/a']);
    });

    test('GH34-AC10: save syncs at once when the server answers', () async {
      await h.signIn();
      expect(
        await h.run(['save', 'https://Example.com/a#top', '--title', 'A']),
        0,
      );
      expect('${h.out}', 'Saved 2dce0a4c and synced.\n');
      final state = h.server.states['https://example.com/a']!;
      expect(state.link.title, 'A');
      expect(state.link.url, 'https://Example.com/a#top');
      expect(state.link.source, LinkSource.manual);
      expect(state.link.savedAt, h.now);
    });

    test('GH34-AC10: a saved time has milliseconds and no microseconds, '
        'as the times of the other clients', () async {
      h.now = DateTime.utc(2026, 12, 9, 12, 0, 0, 123, 456);
      await h.run(['save', 'https://example.com/a', '--json']);
      expect((h.json['link'] as Map)['savedAt'], '2026-12-09T12:00:00.123Z');
    });

    test('GH34-AC10: save before a sign-in keeps the link for later', () async {
      expect(await h.run(['save', 'https://example.com/a']), 0);
      expect('${h.out}', contains('will sync after "atode login"'));
      await h.signIn();
      await h.run(['sync']);
      expect(h.server.states, hasLength(1));
    });

    test('GH34-AC10: a second save of the same URL says so', () async {
      await h.signIn();
      await h.run(['save', 'https://example.com/a']);
      expect(await h.run(['save', 'https://example.com/a?utm_source=x']), 0);
      expect('${h.out}', startsWith('Already saved as 2dce0a4c'));
    });

    test('GH34-AC17: a URL that is not http or https is exit 1', () async {
      for (final url in ['ftp://example.com/a', 'example', '']) {
        expect(await h.run(['save', url]), 1, reason: url);
      }
      expect(await h.run(['save']), 1);
      expect(await h.run(['save', 'https://a.example', 'extra']), 1);
    });

    test('GH34-AC12: a 429 on save stores the time of the next try with '
        'one call and no wait, exit 0', () async {
      await h.signIn();
      h.server.failures.add(
        ServerpodClientUnknownHttpException('Too Many', 429),
      );
      expect(await h.run(['save', 'https://example.com/a']), 0);
      expect('${h.out}', contains('will sync later (too many requests'));
      expect(h.server.pushes, hasLength(1));
      expect(h.waits, isEmpty);
    });
  });

  group('sync', () {
    test('GH34-AC12: after three 429 answers, sync exits 3 and prints the '
        'time of the next try', () async {
      await h.signIn();
      await h.run(['save', 'https://example.com/a']);
      await h.run(['save', 'https://example.com/b']);
      h.now = h.now.add(const Duration(minutes: 10));
      // The archive command gets the first 429, and sync the next three.
      h.server.failures.addAll([
        for (var i = 0; i < 4; i++)
          ServerpodClientUnknownHttpException('Too Many', 429),
      ]);
      await h.run(['archive', 'https://example.com/a']);
      h.now = h.now.add(const Duration(minutes: 10));
      final pushes = h.server.pushes.length;
      expect(await h.run(['sync']), 3);
      expect(h.server.pushes.length - pushes, 3);
      expect(h.waits, hasLength(2));
      expect(
        '${h.err}',
        matches(
          RegExp(
            r'^Sync waits: too many requests\. Next try at \d\d:\d\d:\d\d\.\n$',
          ),
        ),
      );
      // The next command makes no call before that time.
      final calls = h.server.calls;
      expect(await h.run(['sync']), 3);
      expect(h.server.calls, calls);
    });

    test('GH34-AC17: sync with no token is exit 2, with a refused token '
        'exit 2, and with no network exit 3', () async {
      expect(await h.run(['sync']), 2);
      expect('${h.err}', contains('atode login'));
      await h.signIn();
      h.reachable = false;
      expect(await h.run(['sync']), 3);
      expect('${h.err}', 'Sync failed: could not reach the server.\n');
      h.reachable = true;
      await h.vault.write('default', 'atode_revoked-token-revoked-token-0000');
      expect(await h.run(['sync']), 2);
      expect('${h.err}', contains('the server refused the token'));
    });

    test('GH34-AC11: every command closes its connection', () async {
      await h.signIn();
      await h.run(['save', 'https://example.com/a']);
      await h.run(['sync']);
      expect(h.closed, h.opens.length);
    });
  });

  group('list and search', () {
    test('GH34-AC13: list --unread --limit prints the newest unread '
        'links, one a line, as ref, title, and URL', () async {
      await seed([
        remote(1, url: 'https://example.com/a', title: 'Alpha'),
        remote(2, url: 'https://example.com/b', title: ''),
        remote(3, url: 'https://dart.dev/guides', title: 'Dart  guides'),
        remote(4).markRead(DateTime.utc(2026, 12, 2)),
        remote(5).archive(DateTime.utc(2026, 12, 2)),
      ]);
      expect(await h.run(['list', '--unread', '--limit', '20']), 0);
      expect(
        '${h.out}',
        'fa3aa848  Dart  guides  https://dart.dev/guides\n'
            'd7fe568b  (no title)  https://example.com/b\n'
            '2dce0a4c  Alpha  https://example.com/a\n',
      );
      expect(await h.run(['list', '--unread', '--limit', '2']), 0);
      expect('${h.out}'.trim().split('\n'), hasLength(2));
      expect(await h.run(['list']), 0);
      expect('${h.out}'.trim().split('\n'), hasLength(4));
      expect(await h.run(['list', '--all']), 0);
      expect('${h.out}'.trim().split('\n'), hasLength(5));
    });

    test('GH34-AC13: list prints 50 links by default, and --limit 0 '
        'prints all', () async {
      await seed([for (var i = 0; i < 60; i++) remote(i)]);
      await h.run(['list']);
      expect('${h.out}'.trim().split('\n'), hasLength(50));
      await h.run(['list', '--limit', '0']);
      expect('${h.out}'.trim().split('\n'), hasLength(60));
      expect(await h.run(['list', '--limit', '-1']), 1);
      expect(await h.run(['list', '--limit', 'ten']), 1);
    });

    test('GH34-AC13: a title cannot write control characters to the '
        'terminal', () async {
      await seed([remote(1, title: 'Bad\x1b[31m\ttitle\nline\u0007\u009b')]);
      await h.run(['list']);
      expect(
        '${h.out}',
        endsWith(
          '  Bad [31m title line    '
                  'https://example.com/1\n'
              .replaceAll('    ', '  '),
        ),
      );
      expect('${h.out}'.codeUnits.where((c) => c < 0x20 && c != 0x0a), isEmpty);
    });

    test('GH34-AC14: search matches every word, with any case, in the '
        'title or the URL, newest first, with no call to the server', () async {
      await seed([
        remote(1, url: 'https://dart.dev/guides', title: 'Dart guides'),
        remote(2, url: 'https://example.com/flutter', title: 'Dart and UI'),
        remote(3, url: 'https://example.com/go', title: 'Go guides'),
        remote(
          4,
          url: 'https://example.com/old',
          title: 'Dart old',
        ).archive(DateTime.utc(2026, 12, 2)),
      ]);
      final calls = h.server.calls;
      h.reachable = false;

      expect(await h.run(['search', 'DART']), 0);
      expect('${h.out}'.trim().split('\n'), [
        endsWith('https://example.com/flutter'),
        endsWith('https://dart.dev/guides'),
      ]);
      expect(await h.run(['search', 'dart', 'GUIDES']), 0);
      expect('${h.out}', 'fa3aa848  Dart guides  https://dart.dev/guides\n');
      expect(await h.run(['search', 'guides dart.dev']), 0);
      expect('${h.out}'.trim().split('\n'), hasLength(1));
      expect(await h.run(['search', 'dart', '--all', '--limit', '1']), 0);
      expect('${h.out}', contains('https://example.com/old'));
      expect(await h.run(['search', 'nothing-has-this']), 0);
      expect('${h.out}', isEmpty);
      expect(await h.run(['search']), 1);
      expect(await h.run(['search', '  ']), 1);
      expect(h.server.calls, calls);
    });

    test('GH34-AC14: search of 10,000 links answers in under 2 seconds in '
        'this test (the compiled binary is measured in the E2E)', () async {
      await seed([
        for (var i = 0; i < 10000; i++)
          remote(i, title: 'Title number $i about ${i.isEven ? 'dart' : 'go'}'),
      ]);
      final watch = Stopwatch()..start();
      expect(await h.run(['search', 'dart', 'number', '--limit', '20']), 0);
      watch.stop();
      expect('${h.out}'.trim().split('\n'), hasLength(20));
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });
  });

  group('one link', () {
    test('GH34-AC15: read, unread, and archive change the link by ref or '
        'by URL and send the change', () async {
      await seed([remote(1, url: 'https://example.com/a', title: 'Alpha')]);
      h.now = DateTime.utc(2026, 12, 9, 13);

      expect(await h.run(['read', '2dce0a4c']), 0, reason: '${h.err}');
      expect('${h.out}', 'Marked read: 2dce0a4c  Alpha. Synced.\n');
      expect(h.server.states['https://example.com/a']!.link.readAt, h.now);

      // A later change wins; at the same instant the merge keeps "read".
      h.now = h.now.add(const Duration(seconds: 1));
      expect(await h.run(['unread', '2dce']), 0);
      expect(h.server.states['https://example.com/a']!.link.readAt, isNull);

      expect(await h.run(['archive', 'https://EXAMPLE.com/a#x']), 0);
      expect('${h.out}', startsWith('Archived: 2dce0a4c  Alpha.'));
      expect(h.server.states['https://example.com/a']!.link.archivedAt, h.now);
      // An archived link still has its ref.
      expect(await h.run(['read', '2DCE0A4C']), 0);
    });

    test('GH69-AC8: delete removes archived links and sends the '
        'tombstones', () async {
      final archivedAt = DateTime.utc(2026, 12, 2);
      final a = remote(1, url: 'https://example.com/a', title: 'Alpha');
      final b = remote(2, url: 'https://example.com/b', title: 'Beta');
      await seed([a.archive(archivedAt), b.archive(archivedAt)]);
      h.now = DateTime.utc(2026, 12, 9, 13);

      expect(
        await h.run(['delete', linkRef(a), 'https://example.com/b']),
        0,
        reason: '${h.err}',
      );
      expect(
        '${h.out}',
        'Deleted: ${linkRef(a)}  Alpha.\n'
            'Deleted: ${linkRef(b)}  Beta.\n'
            'Deleted 2 archived links. Synced.\n',
      );
      expect(h.server.states['https://example.com/a']!.deletedAt, h.now);
      expect(h.server.states['https://example.com/b']!.deletedAt, h.now);
      expect(await h.run(['list', '--all']), 0);
      expect('${h.out}', isNot(contains('Alpha')));
    });

    test('GH69-AC8: delete refuses a live link and changes nothing', () async {
      final archivedAt = DateTime.utc(2026, 12, 2);
      final a = remote(1, url: 'https://example.com/a', title: 'Alpha');
      final live = remote(2, url: 'https://example.com/live', title: 'Live');
      await seed([a.archive(archivedAt), live]);

      expect(await h.run(['delete', linkRef(a), linkRef(live)]), 1);
      expect(
        '${h.err}',
        contains(
          '${linkRef(live)} is not archived. Archive it first: '
          'atode archive ${linkRef(live)}',
        ),
      );
      expect(h.server.states['https://example.com/a']!.deletedAt, isNull);
      expect(await h.run(['list', '--all']), 0);
      expect('${h.out}', allOf(contains('Alpha'), contains('Live')));
      expect(await h.run(['delete']), 1);
    });

    test('GH34-AC15: a change with no network is queued, exit 0', () async {
      await seed([remote(1, url: 'https://example.com/a', title: 'Alpha')]);
      h.reachable = false;
      expect(await h.run(['read', '2dce0a4c']), 0);
      expect(
        '${h.out}',
        'Marked read: 2dce0a4c  Alpha. '
            'Will sync later (could not reach the server).\n',
      );
      h.reachable = true;
      await h.run(['sync']);
      expect(h.server.states['https://example.com/a']!.link.isRead, isTrue);
    });

    test('GH34-AC15: open starts the browser with the saved URL', () async {
      await seed([remote(1, url: 'https://example.com/a?x=1#frag')]);
      expect(
        await h.run([
          'open',
          linkRef(remote(1, url: 'https://example.com/a?x=1')),
        ]),
        0,
      );
      expect(h.opened, ['https://example.com/a?x=1#frag']);
    });

    test('GH34-AC15: a ref that matches no link is exit 4', () async {
      await seed([remote(1)]);
      for (final ref in ['ffffffff', 'abc', 'zzzz', 'https://example.com/no']) {
        expect(await h.run(['read', ref]), 4, reason: ref);
      }
      expect('${h.err}', contains('No link matches'));
      expect(await h.run(['read']), 1);
    });

    test('GH34-AC15: a ref that matches two links is exit 4 and lists '
        'them', () async {
      // Find two URLs whose refs share their first 4 characters.
      final byPrefix = <String, Link>{};
      late Link first;
      late Link second;
      for (var i = 0; ; i++) {
        final link = remote(i);
        final prefix = linkRef(link).substring(0, 4);
        final other = byPrefix[prefix];
        if (other != null) {
          first = other;
          second = link;
          break;
        }
        byPrefix[prefix] = link;
      }
      await seed([first, second]);
      final prefix = linkRef(first).substring(0, 4);

      expect(await h.run(['read', prefix]), 4);
      expect('${h.err}', contains('2 links match "$prefix"'));
      expect('${h.err}', contains(linkRef(first)));
      expect('${h.err}', contains(linkRef(second)));
      expect(h.server.states[first.normalizedUrl]!.link.isRead, isFalse);

      expect(await h.run(['read', prefix, '--json']), 4);
      expect(h.errorJson['code'], 'not_unique');
      expect(h.errorJson['matches'], hasLength(2));
    });
  });

  group('review fixes', () {
    test('a save is a success when the token store fails after the local '
        'write', () async {
      await h.signIn();
      h.vaultFails = true;
      expect(await h.run(['save', 'https://example.com/a']), 0);
      expect(
        '${h.out}',
        'Saved 2dce0a4c; will sync later (the token store did not '
            'answer).\n',
      );
      h.vaultFails = false;
      expect(await h.run(['sync']), 0);
      expect(h.server.states.keys, ['https://example.com/a']);
    });

    test(
      'a local file that is not JSON is exit 70, not a usage error',
      () async {
        await h.area().set('atode.links.v1', 'not a map');
        expect(await h.run(['save', 'https://example.com/a']), 70);
        expect(await h.run(['list']), 70);
      },
    );

    test(
      '--json escapes the control characters that jsonEncode keeps',
      () async {
        await h.signIn();
        expect(
          await h.run([
            'save',
            'https://example.com/a',
            '--title',
            'a\u009b31mb\u202ec\u007fd',
          ]),
          0,
        );
        expect(await h.run(['list', '--json']), 0);
        expect('${h.out}', contains(r'a\u009b31mb\u202ec\u007fd'));
        expect(
          '${h.out}'.runes.every((r) => r == 10 || (r >= 32 && r < 127)),
          isTrue,
        );
        final link = (h.json['links']! as List).single as Map;
        expect(link['title'], 'a\u009b31mb\u202ec\u007fd');
        expect(await h.run(['list']), 0);
        expect('${h.out}', contains('a 31mb c d'));
      },
    );

    test(
      'an argument that is not a command or a ref is not repeated',
      () async {
        const pasted = 'atode_pasted-by-mistake-pasted-by-mistake-00000';
        expect(await h.run([pasted]), 1);
        expect('${h.err}', isNot(contains('pasted')));
        expect(await h.run(['read', pasted]), 4);
        expect('${h.err}', isNot(contains('pasted')));
      },
    );

    test('login forgets the cursor, so the links of the account come '
        'again', () async {
      await h.signIn();
      expect(await h.run(['sync']), 0);
      final before = h.server.pulls.length;
      await h.signIn();
      expect(await h.run(['sync']), 0);
      expect(h.server.pulls.sublist(before).first, isNull);
    });
  });

  test('GH41-AC17: list --json prints customAttributes unchanged', () async {
    const attributes = {
      'goodlinks': {
        'fields': {'id': 'g1', 'author': 'Synthetic Author', 'wordCount': 7},
        'source': 'goodlinks',
      },
    };
    await seed([remote(1).copyWith(customAttributes: attributes)]);
    expect(await h.run(['list', '--json']), 0, reason: '${h.err}');
    final links = (h.json['links']! as List).cast<Map<String, Object?>>();
    expect(links.single['customAttributes'], attributes);
  });

  group('GH34-AC16: --json', () {
    test('every command writes one document with the schema', () async {
      expect(await h.run(['login', '--token', '--json']), 0);
      expect(h.json, {
        'schema': 'atode.cli.v1',
        'command': 'login',
        'serverUrl': 'https://atode.nakamadevs.com/',
        'profile': 'default',
        'vault': 'memory',
      });

      expect(await h.run(['--json', 'save', 'https://example.com/a']), 0);
      expect(h.json, {
        'schema': 'atode.cli.v1',
        'command': 'save',
        'created': true,
        'link': {
          'ref': '2dce0a4c',
          'url': 'https://example.com/a',
          'normalizedUrl': 'https://example.com/a',
          'title': '',
          'savedAt': '2026-12-09T12:00:00.000Z',
          'readAt': null,
          'archivedAt': null,
          'favorite': false,
          'tags': <String>[],
          'source': 'manual',
          'customAttributes': <String, Object?>{},
        },
        'sync': {
          'status': 'synced',
          'sent': 1,
          'received': 1,
          'retryAt': null,
          'error': null,
        },
      });

      for (final command in [
        ['whoami'],
        ['list'],
        ['search', 'example'],
        ['read', '2dce0a4c'],
        ['unread', '2dce0a4c'],
        ['archive', '2dce0a4c'],
        ['open', '2dce0a4c'],
        ['sync'],
        ['logout'],
        ['--version'],
      ]) {
        expect(await h.run([...command, '--json']), 0, reason: '$command');
        expect(h.json['schema'], 'atode.cli.v1', reason: '$command');
        expect('${h.out}'.trim().split('\n'), hasLength(1));
        expect('${h.err}', isEmpty, reason: '$command');
      }
    });

    test('list and search give the links', () async {
      await seed([remote(1, url: 'https://example.com/a', title: 'Alpha')]);
      await h.run(['search', 'alpha', '--json']);
      expect(h.json['command'], 'search');
      final links = h.json['links'] as List;
      expect((links.single as Map)['ref'], '2dce0a4c');
      expect((links.single as Map)['source'], 'chromeExtension');
    });

    test('an error goes to standard error as JSON with a code and a '
        'message', () async {
      expect(await h.run(['whoami', '--json']), 2);
      expect('${h.out}', isEmpty);
      expect(h.errorJson, {
        'schema': 'atode.cli.v1',
        'code': 'not_signed_in',
        'message': 'Not signed in. Run "atode login".',
      });
      expect(await h.run(['read', 'ffffffff', '--json']), 4);
      expect(h.errorJson['code'], 'not_found');
      expect(await h.run(['save', 'ftp://x', '--json']), 1);
      expect(h.errorJson['code'], 'usage');
      expect(await h.run(['nothing', '--json']), 1);
      expect(h.errorJson['code'], 'usage');
      h.reachable = false;
      await h.vault.write('default', token);
      await ProfileSettings(h.area()).setServerUrl('https://atode.example/');
      expect(await h.run(['sync', '--json']), 3);
      expect(h.errorJson['code'], 'sync_failed');
    });
  });

  group('GH34-AC17: usage', () {
    test('--version prints the version of the package', () async {
      expect(await h.run(['--version']), 0);
      expect('${h.out}', 'atode $atodeVersion\n');
    });

    test('--help prints the commands, exit 0', () async {
      expect(await h.run(['--help']), 0);
      for (final command in [
        'login',
        'logout',
        'whoami',
        'save',
        'list',
        'search',
        'open',
        'read',
        'unread',
        'archive',
        'sync',
      ]) {
        expect('${h.out}', contains('  $command'), reason: command);
      }
      expect(await h.run(['save', '--help']), 0);
      expect('${h.out}', contains('--title'));
    });

    test(
      'a folder that the system cannot give is an error with a reason',
      () async {
        Future<int> run(Object error) => runAtode(
          ['list'],
          io: CliIo(
            out: h.out,
            err: h.err = StringBuffer(),
            readSecret: (_) async => null,
            environment: const {},
          ),
          services: (_) => throw error,
        );
        expect(
          await run(
            const FormatException('ATODE_HOME must be an absolute path.'),
          ),
          1,
        );
        expect('${h.err}', 'atode: ATODE_HOME must be an absolute path.\n');
        expect(await run(StateError('HOME is not set.')), 70);
        expect('${h.err}', 'HOME is not set.\n');
      },
    );

    test(
      'no command, an unknown command, or an unknown option is exit 1',
      () async {
        expect(await h.run([]), 1);
        expect('${h.err}', contains('Usage: atode'));
        expect(await h.run(['frobnicate']), 1);
        expect(await h.run(['list', '--frob']), 1);
        expect('${h.out}', isEmpty);
      },
    );
  });
}

/// Looks like a token, for the checks that no argument takes one.
const tokenLike = 'atode_argument-token-argument-token-0000';

final class _BrokenVault implements TokenVault {
  @override
  String get description => 'the Secret Service';

  @override
  Future<String?> read(String profile) async => null;

  @override
  Future<void> write(String profile, String token) =>
      throw const VaultException(
        'Cannot store the token: the Secret Service did not answer. '
        'Set ATODE_TOKEN to the token instead.',
      );

  @override
  Future<bool> delete(String profile) async => false;
}
