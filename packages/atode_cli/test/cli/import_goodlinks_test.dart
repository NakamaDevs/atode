import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart'
    show ServerpodClientUnknownHttpException;
import 'package:test/test.dart';

import '../import/goodlinks/synthetic_library.dart';
import 'harness.dart';

void main() {
  late Harness h;
  late SyntheticLibrary library;
  late List<String> executables;

  void use(SyntheticLibrary next) {
    library = next;
    h.program = (executable, arguments, timeout) async {
      executables.add(executable);
      return library.answer(arguments);
    };
  }

  setUp(() async {
    h = Harness();
    executables = [];
    h.files.add(goodLinksAppCli);
    use(
      SyntheticLibrary.generate(
        count: 1000,
        sameSecond: [300],
        notHttp: 5,
        read: 10,
        starred: 10,
        tagged: 20,
        articles: 40,
        marker: 'marker39',
      ),
    );
    await h.signIn();
  });

  // Pages of 250 keep the paging steps of these tests; the default is
  // 1,000 (GH39-AC7).
  Future<int> import([List<String> options = const ['--yes']]) => h.run([
    'import',
    'goodlinks',
    if (!options.contains('--page-size')) ...['--page-size', '250'],
    ...options,
  ]);

  String allFiles() => [
    for (final file in h.home.listSync(recursive: true).whereType<File>())
      file.readAsStringSync(),
  ].join('\n');

  group('where goodlinks is', () {
    test('GH39-AC2: uses the CLI in the GoodLinks app, and GH39-AC1, '
        'GH41-AC23: only for "link search", "highlight search", and '
        '"link content" with --auto-download false', () async {
      expect(await import(), 0, reason: '${h.err}');
      expect(executables.toSet(), {goodLinksAppCli});
      expect(library.requests, isNotEmpty);
      for (final request in library.requests) {
        if (request.take(2).join(' ') == 'link content') {
          expect(request.sublist(3), [
            '--format',
            'markdown',
            '--auto-download',
            'false',
          ]);
          continue;
        }
        expect(
          request.take(2).toList(),
          anyOf(equals(['link', 'search']), equals(['highlight', 'search'])),
        );
      }
      expect(library.requests.where((r) => r.first == 'highlight'), isNotEmpty);
      expect(library.contentRequests, isNotEmpty);
    });

    test('GH39-AC2: with no goodlinks, or on a system that is not macOS, '
        'it exits with 1 and names GoodLinks 4.1 and Settings → API', () async {
      h.files.clear();
      expect(await import(), 1);
      expect('${h.err}', contains('GoodLinks for macOS 4.1'));
      expect('${h.err}', contains('Settings → API'));

      h.files.add(goodLinksAppCli);
      h.operatingSystem = 'linux';
      expect(await import(), 1);
      expect('${h.err}', contains('GoodLinks for macOS 4.1'));
      expect(library.requests, isEmpty);
      expect(h.saveCalls, isEmpty);
    });

    test('GH39-AC2: --goodlinks-bin gives another path', () async {
      h.files.add('/tmp/fake/goodlinks');
      expect(
        await import(['--yes', '--goodlinks-bin', '/tmp/fake/goodlinks']),
        0,
      );
      expect(executables.toSet(), {'/tmp/fake/goodlinks'});
      expect(await import(['--yes', '--goodlinks-bin', '/tmp/none']), 1);
    });
  });

  test('GH39-AC41: with no token it exits with 2 before it starts '
      'goodlinks', () async {
    await h.run(['logout']);
    expect(await import(), 2);
    expect('${h.err}', contains('Run "atode login"'));
    expect('${h.err}', contains('"atode login"'));
    expect(library.requests, isEmpty);
  });

  test('a refused token stops a real import before goodlinks starts', () async {
    await h.vault.write('default', 'atode_revoked-token-revoked-token-0000');
    expect(await import(), 2);
    expect(library.requests, isEmpty);
  });

  group('options', () {
    test('GH39-AC18: --batch-size takes 1 to 100', () async {
      for (final bad in ['0', '101', 'x', '-1']) {
        expect(await import(['--yes', '--batch-size', bad]), 1, reason: bad);
        expect('${h.err}', contains('--batch-size'));
      }
      expect(library.requests, isEmpty);
      expect(await import(['--yes', '--batch-size', '7']), 0);
      expect(h.saveCalls.reduce((a, b) => a > b ? a : b), 7);
    });

    test('--page-size, --goodlinks-retries, and --goodlinks-pause take '
        'numbers in their ranges', () async {
      for (final bad in [
        ['--page-size', '0'],
        ['--page-size', '1001'],
        ['--goodlinks-retries', '0'],
        ['--goodlinks-pause', '-1'],
      ]) {
        expect(await import(['--yes', ...bad]), 1, reason: '$bad');
      }
      expect(await import(['--yes', '--page-size', '50']), 0);
      // Request 1 reads the highlights (GH41-AC21).
      expect(
        library.requests.firstWhere((r) => r.first == 'link'),
        contains('50'),
      );
    });

    test('"atode import" with no source, or another source, is a usage '
        'error', () async {
      expect(await h.run(['import']), 1);
      expect(await h.run(['import', 'pocket']), 1);
      expect('${h.err}', contains('goodlinks'));
      expect('${h.err}', isNot(contains('pocket')));
    });
  });

  group('the question before the first write', () {
    test('shows the server and the profile, and starts on "yes"', () async {
      h.answers.add('yes');
      expect(await import([]), 0, reason: '${h.err}');
      expect(h.questions, ['Type "yes" to start: ']);
      expect(
        '${h.err}',
        contains(
          'This import writes to https://atode.nakamadevs.com/ with the '
          'token of profile "default".',
        ),
      );
      expect('${h.err}', contains('No finished dry run is on record'));
      expect(h.server.states, hasLength(995));
    });

    test('any other answer, or no answer, sends nothing', () async {
      for (final answer in ['no', 'y', '']) {
        h.answers.add(answer);
        expect(await import([]), 1, reason: answer);
        expect('${h.err}', contains('The import did not start'));
      }
      expect(await import([]), 1);
      expect(h.saveCalls, isEmpty);
      expect(library.requests, isEmpty);
    });

    test('--restart with the answer "no" keeps the checkpoint', () async {
      expect(await import(), 0);
      final checkpoint = File('${h.home.path}/default/import/goodlinks.json');
      final before = checkpoint.readAsStringSync();
      h.answers.add('no');
      expect(await import(['--restart']), 1);
      expect(checkpoint.readAsStringSync(), before);
      expect(await import(['--restart', '--json']), 1);
      expect(checkpoint.readAsStringSync(), before);
    });

    test('shows the count of the last dry run', () async {
      expect(await import(['--dry-run']), 0);
      h.answers.add('yes');
      expect(await import([]), 0);
      expect(
        '${h.err}',
        contains('The last dry run (2026-12-09) found 995 links to send.'),
      );
    });

    test('--json needs --yes, and a dry run asks nothing', () async {
      expect(await import(['--json']), 1);
      expect(h.errorJson['code'], 'usage');
      expect(await import(['--dry-run']), 0);
      expect(h.questions, isEmpty);
    });
  });

  group('output', () {
    test('GH41-AC40: --no-articles reads no article, and the JSON summary '
        'has no articles counts', () async {
      expect(await import(['--yes', '--quiet', '--json', '--no-articles']), 0);
      expect(library.contentRequests, isEmpty);
      final json = jsonDecode('${h.out}') as Map<String, Object?>;
      expect(json.containsKey('articles'), isFalse);
      expect(h.articles, isEmpty);
    });

    test('a server with no article endpoint stops the import with advice '
        'to use --no-articles, and --no-articles then works', () async {
      h.articlesMissing = true;
      expect(await import(['--yes', '--quiet']), isNot(0));
      expect('${h.err}', contains('--no-articles'));
      expect('${h.err}', contains('no article store'));
      expect(await import(['--yes', '--quiet', '--json']), isNot(0));
      final error = jsonDecode('${h.err}'.trim()) as Map<String, Object?>;
      expect(error['code'], 'articles_unsupported');
      expect(await import(['--yes', '--quiet', '--no-articles']), 0);
      expect(h.server.states, hasLength(995));
    });

    test('GH41-AC37: the JSON summary has the article counts', () async {
      expect(await import(['--yes', '--quiet', '--json']), 0);
      final json = jsonDecode('${h.out}') as Map<String, Object?>;
      final articles = json['articles']! as Map<String, Object?>;
      expect(articles['found'], 40);
      expect(articles['stored'], 40);
      // 5 of the 1,000 links are not http and are skipped.
      expect(articles['none'], 955);
      expect(articles['tooLarge'], 0);
      expect(h.articles, hasLength(40));
    });

    test('GH41-AC52: --articles-for-new-links reads the article of the new '
        'links only', () async {
      expect(await import(['--yes', '--quiet', '--no-articles']), 0);
      expect(h.server.states, hasLength(995));
      // The server loses 100 links, so the next run creates them again.
      final gone = h.server.states.keys.take(100).toList();
      gone.forEach(h.server.states.remove);
      final before = library.contentRequests.length;
      expect(
        await import([
          '--yes',
          '--quiet',
          '--json',
          '--restart',
          '--articles-for-new-links',
        ]),
        0,
      );
      expect(library.contentRequests.length - before, 100);
      final json = jsonDecode('${h.out}') as Map<String, Object?>;
      expect(json['new'], 100);
      expect(json['alreadyStored'], 895);
      final articles = json['articles']! as Map<String, Object?>;
      expect(articles['skippedKnown'], 895);
      expect(articles['found'], h.articles.length);
      expect(h.articles.keys.every(gone.contains), isTrue);
    });

    test('GH41-AC52: the option is off by default, and the summary then has '
        'no skippedKnown count', () async {
      expect(await import(['--yes', '--quiet']), 0);
      final before = library.contentRequests.length;
      expect(await import(['--yes', '--quiet', '--json', '--restart']), 0);
      expect(library.contentRequests.length - before, 995);
      final json = jsonDecode('${h.out}') as Map<String, Object?>;
      final articles = json['articles']! as Map<String, Object?>;
      expect(articles.containsKey('skippedKnown'), isFalse);
      expect(articles['unchanged'], 40);
    });

    test('GH41-AC52: --articles-for-new-links needs a real import with '
        'articles', () async {
      for (final options in [
        ['--dry-run', '--articles-for-new-links'],
        ['--yes', '--no-articles', '--articles-for-new-links'],
      ]) {
        expect(await import(options), 1, reason: '$options');
        expect('${h.err}', contains('--articles-for-new-links'));
      }
      expect(library.requests, isEmpty);
    });

    test('GH41-AC42: no article text is in any output or in a file of the '
        'profile', () async {
      final outputs = StringBuffer();
      for (final options in [
        ['--dry-run'],
        ['--dry-run', '--json'],
        ['--yes'],
        ['--yes', '--json', '--restart'],
        ['--yes', '--quiet', '--restart'],
      ]) {
        await import(options);
        outputs
          ..writeln(h.out)
          ..writeln(h.err);
      }
      expect(h.articles, isNotEmpty);
      expect('$outputs', isNot(contains('Synthetic-article-text')));
      expect(allFiles(), isNot(contains('Synthetic-article-text')));
    });

    test('GH39-AC37: the summary of a real import, as text', () async {
      expect(await import(['--yes', '--quiet']), 0);
      expect('${h.err}', isEmpty);
      expect(
        '${h.out}',
        'GoodLinks import finished.\n'
            '  read:           1000\n'
            '  new:            995\n'
            '  already stored: 0\n'
            '  skipped:        5 (not-http 5, invalid 0, refused 0)\n'
            '  suspect dates:  0\n'
            '  highlights:     0\n'
            '  GoodLinks size: 394.1 KiB\n'
            '  GoodLinks data: 995 updated, 0 unchanged, 0 not found '
            '(deleted in Atode), 0 skipped\n'
            '  articles:       40 stored, 0 unchanged, 0 not found, 955 with '
            'no cached text, 0 too large, 0 with no answer from GoodLinks (3.9 KiB)\n',
      );
      // A second run adds no link, and changes no GoodLinks data.
      expect(await import(['--yes', '--quiet', '--restart']), 0);
      expect(
        '${h.out}',
        contains('GoodLinks data: 0 updated, 995 unchanged, 0 not found'),
      );
      expect('${h.out}', contains('  new:            0\n'));
      expect('${h.out}', contains('  already stored: 995\n'));
      expect(h.server.states, hasLength(995));
    });

    test('GH39-AC37: the summary as one atode.cli.v1 document', () async {
      expect(await import(['--yes', '--json']), 0);
      expect('${h.err}', isEmpty);
      final json = h.json;
      expect(json['schema'], 'atode.cli.v1');
      expect(json['command'], 'import');
      expect(json['source'], 'goodlinks');
      expect(json['dryRun'], isFalse);
      expect(json['end'], 'finished');
      expect(json['read'], 1000);
      expect(json['new'], 995);
      expect(json['alreadyStored'], 0);
      expect(json['skipped'], {'notHttp': 5, 'invalid': 0, 'refused': 0});
      final skipped = json['skipped']! as Map;
      expect(
        json['read'],
        (json['new']! as int) +
            (json['alreadyStored']! as int) +
            skipped.values.cast<int>().reduce((a, b) => a + b),
      );
      expect(json.containsKey('skippedIds'), isFalse);
      expect('${h.out}'.trim().split('\n'), hasLength(1));
    });

    test('GH39-AC35: the summary of a dry run', () async {
      use(
        SyntheticLibrary.generate(
          count: 1000,
          sameSecond: [300],
          notHttp: 5,
          duplicates: 4,
        ),
      );
      expect(await import(['--dry-run', '--quiet']), 0);
      expect(
        '${h.out}',
        'GoodLinks import, dry run, finished. Nothing was sent.\n'
            '  read:           1000\n'
            '  to send:        995\n'
            '  skipped:        5 (not-http 5, invalid 0)\n'
            '  suspect dates:  0\n'
            '  highlights:     0\n'
            '  GoodLinks size: 394.9 KiB\n'
            '  articles:       0 to send (0.0 KiB), 995 with no cached text, '
            '0 too large, 0 with no answer from GoodLinks\n'
            '  URLs that another link of the library already has: 4\n',
      );
      expect('${h.out}', isNot(contains('new:')));
      expect('${h.out}', isNot(contains('already stored')));
      expect(await import(['--dry-run', '--json']), 0);
      expect(h.json['dryRun'], isTrue);
      expect(h.json['toSend'], 995);
      expect(h.json['duplicateUrls'], 4);
      expect(h.json.containsKey('new'), isFalse);
      expect(h.json.containsKey('alreadyStored'), isFalse);
    });

    test('GH39-AC34: a dry run makes no save call', () async {
      h.saveFailures.add(StateError('a dry run must not save'));
      expect(await import(['--dry-run']), 0);
      expect(h.saveCalls, isEmpty);
      expect(h.server.states, isEmpty);
    });

    test('GH39-AC38: progress goes to standard error, one line a page, '
        'after one line with the server', () async {
      expect(await import(), 0);
      final lines = '${h.err}'.trim().split('\n');
      expect(
        lines.first,
        'Importing to https://atode.nakamadevs.com/ with the token of '
        'profile "default".',
      );
      expect(lines[1], 'page 1: 250 read, 248 sent, reached 2012-01-01');
      expect(
        lines.last,
        startsWith('page ${lines.length - 1}: 1000 read, 995 sent'),
      );
      expect(lines.skip(1).every((line) => line.startsWith('page ')), isTrue);
      expect('${h.out}', startsWith('GoodLinks import finished.'));

      expect(await import(['--yes', '--quiet', '--restart']), 0);
      expect('${h.err}', isEmpty);
      expect(await import(['--yes', '--json', '--restart']), 0);
      expect('${h.err}', isEmpty);
    });

    test('--show-skipped prints the GoodLinks ID and the reason of each '
        'skipped link, and nothing else of it', () async {
      expect(await import(['--yes', '--quiet', '--show-skipped']), 0);
      final skipped = '${h.out}'
          .split('\n')
          .where((line) => line.startsWith('skipped '))
          .toList();
      expect(skipped, hasLength(5));
      for (final line in skipped) {
        expect(line, matches(RegExp(r'^skipped [0-9a-f]{32} not-http$')));
      }
      expect(
        await import(['--yes', '--json', '--show-skipped', '--restart']),
        0,
      );
      expect(h.json['skippedIds'], hasLength(5));
    });
  });

  group('failures', () {
    test('GH39-AC11, GH39-AC12: when goodlinks never answers, exit 3 with '
        'its last error line, how to resume, and what to check', () async {
      library.failNext = 1000;
      expect(await import(['--yes', '--goodlinks-retries', '3']), 3);
      final err = '${h.err}';
      expect(err, contains('GoodLinks gave no answer in 3 tries'));
      expect(err, contains('Unable to reach the GoodLinks API'));
      expect(err, contains('Run the same command to go on'));
      expect(
        err,
        contains(
          'Check that GoodLinks for macOS runs and that Settings → API is on',
        ),
      );
      expect(
        h.waits.where((w) => w == const Duration(seconds: 15)),
        hasLength(2),
      );
      expect('${h.out}', startsWith('GoodLinks import failed before the end.'));
    });

    test(
      'GH39-AC12: a failure after the first answer has no such advice',
      () async {
        var requests = 0;
        h.program = (executable, arguments, timeout) async {
          // Request 1 reads the highlights, request 2 the first page.
          if (++requests > 2) library.failNext = 1;
          return library.answer(arguments);
        };
        expect(await import(['--yes', '--goodlinks-retries', '3']), 3);
        expect('${h.err}', isNot(contains('Check that GoodLinks')));
        expect('${h.out}', contains('  read:           250\n'));
      },
    );

    test('GH39-AC19: a 429 from the server waits and sends again', () async {
      h.saveFailures.addAll([
        ServerpodClientUnknownHttpException('Too Many Requests', 429),
        ServerpodClientUnknownHttpException('Too Many Requests', 429),
      ]);
      expect(await import(['--yes', '--json']), 0);
      expect(h.json['retries'], {'goodlinks': 0, 'server': 2});
      expect(h.server.states, hasLength(995));
    });

    test('GH39-AC20: a 401 in the import stops it with exit 2', () async {
      h.saveFailures.add(
        ServerpodClientUnknownHttpException('Unauthorized', 401),
      );
      expect(await import(['--yes', '--json']), 2);
      expect(h.errorJson['code'], 'token_refused');
      expect(h.saveCalls, hasLength(1));
      expect('${h.out}', isEmpty);
    });

    test('GH39-AC20: a server that fails 5 times in a row stops it with '
        'exit 3', () async {
      h.saveFailures.addAll(
        List.filled(5, ServerpodClientUnknownHttpException('Bad Gateway', 502)),
      );
      expect(await import(['--yes']), 3);
      expect('${h.err}', contains('The server took no batch in 5 tries'));
      expect(h.saveCalls, hasLength(5));
    });

    test('GH39-AC22: a link that the server refuses is counted, and the '
        'rest of its batch is stored', () async {
      final refused = library.links
          .firstWhere((link) => link.url.startsWith('https://'))
          .url;
      h.refusedUrls.add(refused);
      expect(await import(['--yes', '--json']), 0);
      expect(h.json['skipped'], {'notHttp': 5, 'invalid': 0, 'refused': 1});
      expect(h.json['new'], 994);
      expect(h.server.states, hasLength(994));
    });

    test('GH39-AC24: the link limit stops the import with exit 3 and the '
        'code link_quota_exceeded; GH39-AC25: it resumes after the limit '
        'is raised', () async {
      h.linkLimit = 150;
      expect(await import(['--yes', '--json']), 3);
      final error = h.errorJson;
      expect(error['code'], 'link_quota_exceeded');
      expect(error['message'], contains('limit of 150 links'));
      expect(error['message'], contains('it held 100 before the last call'));
      expect(error['message'], contains('This run stored 100 new links'));
      expect(error['message'], contains('run the same command'));
      expect(error['message'], isNot(contains('must not read')));
      expect((error['summary']! as Map)['end'], 'failed');
      // One call passed and one was refused: no retry and no halving.
      expect(h.saveCalls, [100, 100]);
      expect(h.server.states, hasLength(100));
      expect(h.waits, isEmpty);

      h.linkLimit = 2000;
      expect(await import(['--yes', '--json']), 0);
      expect(h.json['resumed'], isFalse, reason: 'no page was complete');
      expect(h.json['new'], 895);
      expect(h.json['alreadyStored'], 100);
      expect(h.server.states, hasLength(995));
    });

    test('GH39-AC33: Ctrl-C ends a wait for the server at once', () async {
      h.saveFailures.addAll(
        List.filled(3, ServerpodClientUnknownHttpException('Too Many', 429)),
      );
      final real = CliIo(
        out: h.out = StringBuffer(),
        err: h.err = StringBuffer(),
        readSecret: (_) async => null,
        environment: const {},
        runProgram: (executable, arguments, timeout) async =>
            library.answer(arguments),
        fileExists: h.files.contains,
        operatingSystem: 'macos',
        // A wait that never ends by itself: only the stop can end it.
        delay: (wait) {
          h.interrupts.add(null);
          return Completer<void>().future;
        },
        watchInterrupts: () => h.interrupts.stream,
      );
      final code = await runAtode(
        ['import', 'goodlinks', '--yes'],
        io: real,
        services: h.service,
      ).timeout(const Duration(seconds: 20));
      expect(code, 130);
      expect(h.saveCalls, hasLength(1));
    });

    test('GH39-AC30: a checkpoint of another server stops the command and '
        'names --restart', () async {
      expect(await import(), 0);
      await h.run(['login', '--token', '--server', 'https://other.example/']);
      expect(await import(), 1);
      expect('${h.err}', contains('another server'));
      expect('${h.err}', contains('--restart'));
      expect(await import(['--yes', '--restart', '--quiet']), 0);
    });

    test('GH39-AC33: after Ctrl-C it starts no new request, keeps the '
        'checkpoint, prints the summary, and exits with 130', () async {
      var requests = 0;
      var all = 0;
      var atStop = -1;
      h.program = (executable, arguments, timeout) async {
        all++;
        // Request 1 reads the highlights (GH41-AC21). The article reads
        // (GH-41 step 3) come between the searches and are not counted.
        if (arguments[1] != 'content' && ++requests == 4) {
          h.interrupts.add(null);
          atStop = all;
        }
        return library.answer(arguments);
      };
      expect(await import(), 130);
      expect(requests, 4);
      // No request of any kind starts after the signal.
      expect(all, atStop);
      expect(
        '${h.out}',
        startsWith('GoodLinks import stopped before the end.'),
      );
      expect('${h.out}', contains('  read:           499\n'));
      expect('${h.err}', contains('The import stopped on a signal'));
      final checkpoint = File('${h.home.path}/default/import/goodlinks.json');
      expect(
        ((jsonDecode(checkpoint.readAsStringSync()) as Map)['counts']
            as Map)['read'],
        499,
      );
      // The same command goes on.
      use(library);
      expect(await import(['--yes', '--json']), 0);
      expect(h.json['resumed'], isTrue);
      expect(h.json['read'], 1000);
      expect(h.server.states, hasLength(995));
    });
  });

  test('GH39-AC39: no URL, title, tag, or token is in any output or in a '
      'file that stays, on any path', () async {
    final outputs = StringBuffer();
    Future<void> run(List<String> options) async {
      await import(options);
      outputs
        ..writeln(h.out)
        ..writeln(h.err);
    }

    // A link that the server refuses, a duplicate, and skipped links.
    use(
      SyntheticLibrary.generate(
        count: 1000,
        sameSecond: [300],
        notHttp: 5,
        tagged: 50,
        duplicates: 5,
        marker: 'marker39',
      ),
    );
    h.refusedUrls.add(
      library.links.firstWhere((link) => link.url.startsWith('https://')).url,
    );
    await run(['--dry-run', '--show-skipped']);
    await run(['--dry-run', '--json', '--show-skipped']);
    h.linkLimit = 300;
    await run(['--yes', '--show-skipped']);
    h.linkLimit = null;
    h.saveFailures.add(
      ServerpodClientUnknownHttpException('marker39 in a text', 500),
    );
    h.saveFailures.addAll(
      List.filled(5, ServerpodClientUnknownHttpException('marker39', 503)),
    );
    await run(['--yes', '--json', '--show-skipped']);
    h.saveFailures.add(StateError('marker39 socket'));
    await run(['--yes', '--show-skipped']);
    library.failNext = 1000;
    await run(['--yes', '--restart', '--goodlinks-retries', '2']);
    h.program = (executable, arguments, timeout) async => GoodLinksOutput(
      1,
      '',
      'Error: bad link https://example.com/marker39/000001',
    );
    await run(['--yes', '--restart', '--goodlinks-retries', '2']);
    h.program = (executable, arguments, timeout) async => const GoodLinksOutput(
      0,
      '{"data":[{"id":"marker39"}],"hasMore":true}',
      '',
    );
    await run(['--yes', '--restart', '--json', '--goodlinks-retries', '2']);
    use(library);
    await run(['--yes', '--restart', '--json', '--show-skipped']);

    final text = '$outputs';
    expect(text, contains('limit of 300 links'), reason: 'the paths ran');
    expect(text, contains('skipped '), reason: 'the paths ran');
    for (final secret in ['marker39', 'example.', 'Synthetic', token]) {
      expect(text, isNot(contains(secret)), reason: secret);
      expect(allFiles(), isNot(contains(secret)), reason: 'files: $secret');
    }
    expect(
      h.home.listSync(recursive: true).where((e) => e.path.endsWith('.tmp')),
      isEmpty,
    );
  });
}
