import 'dart:async';
import 'dart:io';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:test/test.dart';

import 'synthetic_library.dart';

void main() {
  group('GH39-AC1', () {
    test('GH39-AC1: every request is "link search", as a list', () {
      final arguments = GoodLinksQuery(
        limit: 250,
        addedAfter: DateTime.utc(2024, 3, 1, 10),
        addedBefore: DateTime.utc(2024, 3, 1, 10, 0, 2),
        offset: 500,
      ).arguments;
      expect(arguments, [
        'link',
        'search',
        '--sort',
        'oldest-saved',
        '--added-after',
        '2024-03-01T10:00:00Z',
        '--added-before',
        '2024-03-01T10:00:02Z',
        '--limit',
        '250',
        '--offset',
        '500',
      ]);
    });

    test('GH39-AC1: the fake refuses every other subcommand', () {
      final library = SyntheticLibrary.generate(count: 3);
      for (final command in [
        ['link', 'add'],
        ['link', 'edit'],
        ['link', 'delete'],
        ['link', 'content'],
        ['highlight', 'edit'],
        ['mcp-server'],
      ]) {
        expect(library.answer(command).exitCode, isNot(0), reason: '$command');
      }
    });
  });

  group('GH39-AC2', () {
    test('GH39-AC2: the CLI of the app, then PATH, then none', () {
      String? find(Set<String> files, {String? override}) => findGoodLinks(
        environment: {'PATH': '/usr/bin::/opt/bin'},
        exists: files.contains,
        override: override,
      );
      expect(find({goodLinksAppCli, '/opt/bin/goodlinks'}), goodLinksAppCli);
      expect(find({'/opt/bin/goodlinks'}), '/opt/bin/goodlinks');
      expect(find({}), isNull);
      expect(find({'/x/fake'}, override: '/x/fake'), '/x/fake');
      expect(find({goodLinksAppCli}, override: '/x/none'), isNull);
    });
  });

  group('GH39-AC6', () {
    test('GH39-AC6: reads a link that has only the keys of every link', () {
      final page = parseGoodLinksPage(
        '{"data":[{"id":"a1","url":"https://example.com/a",'
        '"deeplink":"goodlinks://x","starred":false,"highlighted":false,'
        '"addedAt":"2024-03-01T10:00:00Z","modifiedAt":"2024-03-01T10:00:00Z"}],'
        '"hasMore":true}',
      );
      final link = page.links.single;
      expect(page.hasMore, isTrue);
      expect(link.id, 'a1');
      expect(link.addedAt, DateTime.utc(2024, 3, 1, 10));
      expect(link.title, isNull);
      expect(link.tags, isNull);
      expect(link.readAt, isNull);
      expect(link.starred, isFalse);
    });

    test('GH39-AC6: reads every field that the import uses', () {
      final link = parseGoodLinksPage(
        '{"data":[{"id":"a1","url":"https://example.com/a","title":"T",'
        '"summary":"S","tags":["x","a/b"],"wordCount":9,"starred":true,'
        '"highlighted":false,"addedAt":"2024-03-01T10:00:00Z",'
        '"modifiedAt":"2024-03-02T09:00:00Z","readAt":"2024-03-02T09:00:00Z"}],'
        '"hasMore":false}',
      ).links.single;
      expect(link.title, 'T');
      expect(link.tags, ['x', 'a/b']);
      expect(link.starred, isTrue);
      expect(link.readAt, DateTime.utc(2024, 3, 2, 9));
    });

    test('GH39-AC6: refuses output that is not a page, with no value of '
        'the library in the message', () {
      for (final bad in [
        'Error: marker-not-json',
        '[]',
        '{"data":[]}',
        '{"data":[{"url":"https://marker.example/","addedAt":"2024-03-01T10:00:00Z"}],"hasMore":false}',
        '{"data":[{"id":"marker","addedAt":"2024-03-01T10:00:00Z"}],"hasMore":false}',
        '{"data":[{"id":"a","url":"https://marker.example/"}],"hasMore":false}',
        '{"data":[{"id":"a","url":"https://marker.example/","addedAt":"marker"}],"hasMore":false}',
      ]) {
        expect(
          () => parseGoodLinksPage(bad),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              isNot(contains('marker')),
            ),
          ),
          reason: bad,
        );
      }
    });
  });

  group('retries', () {
    late List<Duration> waits;
    late List<Object> script;
    late int calls;

    GoodLinksCli cli({int tries = 10, bool Function()? stopped}) =>
        GoodLinksCli(
          (arguments, timeout) async {
            calls++;
            expect(timeout, const Duration(seconds: 120));
            final next = script.isEmpty ? _ok : script.removeAt(0);
            if (next is Exception) throw next;
            return next as GoodLinksOutput;
          },
          tries: tries,
          delay: (wait) async => waits.add(wait),
          stopped: stopped,
        );

    setUp(() {
      waits = [];
      script = [];
      calls = 0;
    });

    const query = GoodLinksQuery(limit: 250);
    const unreachable = GoodLinksOutput(
      1,
      '',
      'Error: Unable to reach the GoodLinks API.\n',
    );

    test(
      'GH39-AC10: a failed request is sent again after 15 seconds: an '
      'error exit, output that is not valid, and no answer in time',
      () async {
        script = [
          unreachable,
          const GoodLinksOutput(0, 'not json', ''),
          TimeoutException('slow'),
          const ProcessException('goodlinks', []),
        ];
        final client = cli();
        final page = await client.search(query);
        expect(page.links, isEmpty);
        expect(calls, 5);
        expect(waits, List.filled(4, const Duration(seconds: 15)));
        expect(client.retried, 4);
      },
    );

    test('GH39-AC10: the numbers can change', () async {
      script = List.filled(5, unreachable, growable: true);
      final client = GoodLinksCli(
        (arguments, timeout) async {
          calls++;
          expect(timeout, const Duration(seconds: 120));
          return script.removeAt(0) as GoodLinksOutput;
        },
        tries: 3,
        pause: const Duration(seconds: 2),
        delay: (wait) async => waits.add(wait),
      );
      await expectLater(
        client.search(query),
        throwsA(isA<GoodLinksException>()),
      );
      expect(calls, 3);
      expect(waits, List.filled(2, const Duration(seconds: 2)));
    });

    test('GH39-AC11: 10 failed tries stop the import, with the last line '
        'of the error output', () async {
      script = List.filled(10, unreachable, growable: true);
      await expectLater(
        cli().search(query),
        throwsA(
          isA<GoodLinksException>()
              .having((e) => e.tries, 'tries', 10)
              .having(
                (e) => e.reason,
                'reason',
                'Error: Unable to reach the GoodLinks API.',
              ),
        ),
      );
      expect(calls, 10);
    });

    test(
      'GH39-AC11: an error line with an address in it is not shown',
      () async {
        script = List.filled(
          2,
          const GoodLinksOutput(7, '', 'bad link https://marker.example/x'),
          growable: true,
        );
        await expectLater(
          cli(tries: 2).search(query),
          throwsA(
            isA<GoodLinksException>().having(
              (e) => e.reason,
              'reason',
              'goodlinks ended with exit code 7',
            ),
          ),
        );
      },
    );

    test(
      'GH39-AC12: the exception says whether any request got an answer',
      () async {
        final client = cli(tries: 3);
        script = List.filled(3, unreachable, growable: true);
        await expectLater(
          client.search(query),
          throwsA(
            isA<GoodLinksException>().having(
              (e) => e.firstRequest,
              'first',
              isTrue,
            ),
          ),
        );
        script = [_ok, unreachable, unreachable, unreachable];
        await client.search(query);
        await expectLater(
          client.search(query),
          throwsA(
            isA<GoodLinksException>().having(
              (e) => e.firstRequest,
              'first',
              isFalse,
            ),
          ),
        );
      },
    );

    test('GH39-AC33: a request that a stop ended is a stop, not a failure '
        'of GoodLinks, also on the last try', () async {
      var stop = false;
      final client = GoodLinksCli(
        (arguments, timeout) async {
          calls++;
          // Ctrl-C at a terminal also ends the goodlinks process.
          stop = true;
          return const GoodLinksOutput(-2, '', '');
        },
        tries: 1,
        delay: (wait) async => waits.add(wait),
        stopped: () => stop,
      );
      await expectLater(
        client.search(query),
        throwsA(isA<ImportInterrupted>()),
      );
      expect(calls, 1);
      expect(waits, isEmpty);
    });

    test('GH39-AC33: after a stop, no new request starts', () async {
      var stop = false;
      script = [unreachable, unreachable];
      final client = GoodLinksCli(
        (arguments, timeout) async {
          calls++;
          stop = true;
          return script.removeAt(0) as GoodLinksOutput;
        },
        delay: (wait) async {},
        stopped: () => stop,
      );
      await expectLater(
        client.search(query),
        throwsA(isA<ImportInterrupted>()),
      );
      expect(calls, 1);
    });
  });
}

const _ok = GoodLinksOutput(0, '{"data":[],"hasMore":false}', '');
