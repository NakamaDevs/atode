import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_highlights.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_import.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_mapper.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_pager.dart';
import 'package:atode_cli/src/import/goodlinks/import_checkpoint.dart';
import 'package:atode_cli/src/import/goodlinks/import_sender.dart';
import 'package:atode_cli/src/import/goodlinks/import_sink.dart';
import 'package:atode_client/atode_client.dart'
    show ArticleResult, AttributesResult;
import 'package:atode_core/atode_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'synthetic_library.dart';

/// A sink that keeps links as the server does: the first link of a
/// normalized URL is stored, and a later one is not.
final class MemorySink implements ImportSink {
  final stored = <String, Link>{};
  var calls = 0;

  /// The call, counted from 1, that fails, and with what.
  int? failAtCall;
  SinkException failure = const SinkUnauthorized();

  @override
  Future<List<bool>> saveBatch(List<Link> links) async {
    calls++;
    if (calls == failAtCall) {
      failAtCall = null;
      throw failure;
    }
    return [
      for (final link in links)
        () {
          if (stored.containsKey(link.normalizedUrl)) return false;
          stored[link.normalizedUrl] = link;
          return true;
        }(),
    ];
  }

  /// The namespace values of each stored link, as the server keeps them.
  final attributes = <String, Map<String, Map<String, Object?>>>{};
  var attributeCalls = 0;

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) async {
    attributeCalls++;
    return [
      for (final write in writes)
        () {
          if (!stored.containsKey(write.normalizedUrl)) {
            return AttributesResult.notFound;
          }
          final of = attributes[write.normalizedUrl] ??= {};
          if (jsonEncode(of[namespace]) == jsonEncode(write.value)) {
            return AttributesResult.unchanged;
          }
          of[namespace] = write.value;
          return AttributesResult.updated;
        }(),
    ];
  }

  /// The article text of each stored link, as the server keeps it.
  final articles = <String, ({String source, String markdown})>{};

  /// How many times each article was stored.
  final articleStores = <String, int>{};
  var articleCalls = 0;

  /// A batch with one of these keys fails once. The token is refused, so
  /// the run stops and does not retry.
  Set<String> failArticlesFor = {};

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) async {
    articleCalls++;
    expect(writes.length, lessThanOrEqualTo(50));
    expect(
      writes.fold<int>(0, (n, w) => n + utf8.encode(w.markdown).length),
      lessThanOrEqualTo(1024 * 1024),
    );
    if (writes.any((w) => failArticlesFor.contains(w.normalizedUrl))) {
      failArticlesFor = {};
      throw const SinkUnauthorized();
    }
    return [
      for (final write in writes)
        () {
          if (!stored.containsKey(write.normalizedUrl)) {
            return ArticleResult.notFound;
          }
          final old = articles[write.normalizedUrl];
          if (old != null &&
              old.markdown == write.markdown &&
              old.source == source) {
            return ArticleResult.unchanged;
          }
          articles[write.normalizedUrl] = (
            source: source,
            markdown: write.markdown,
          );
          articleStores.update(
            write.normalizedUrl,
            (n) => n + 1,
            ifAbsent: () => 1,
          );
          return ArticleResult.stored;
        }(),
    ];
  }
}

const server = 'https://atode.example/';
const credential = '0a1b2c3d';

void main() {
  late Directory temp;
  late MemorySink sink;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('atode-import-test-');
    sink = MemorySink();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  GoodLinksImport importer(
    SyntheticLibrary library, {
    bool dryRun = false,
    String serverUrl = server,
    String mark = credential,
    RunGoodLinks? run,
    bool articles = false,
    Future<Set<String>> Function()? knownLinks,
  }) {
    final cli = GoodLinksCli(run ?? library.run, tries: 2, delay: (_) async {});
    return GoodLinksImport(
      pager: GoodLinksPager(cli, pageSize: 250),
      cli: cli,
      files: ImportFiles(temp),
      server: serverUrl,
      credential: mark,
      sender: dryRun
          ? null
          : ImportSender(
              sink,
              namespace: goodLinksNamespace,
              burst: 1 << 30,
              delay: (_) async {},
            ),
      highlights: () => readGoodLinksHighlights(cli),
      articles: articles,
      knownLinks: knownLinks,
      clock: () => DateTime.utc(2026, 12, 10, 12),
    );
  }

  Map<String, Object?> checkpointFile([String name = 'goodlinks.json']) =>
      jsonDecode(File(p.join(temp.path, 'import', name)).readAsStringSync())
          as Map<String, Object?>;

  List<String> importFiles() => [
    for (final entity in Directory(p.join(temp.path, 'import')).listSync())
      p.basename(entity.path),
  ]..sort();

  test('GH39-AC8: 2,000 links with 600 in one second and 300 in another '
      'are stored one time each', () async {
    final library = SyntheticLibrary.generate(
      count: 2000,
      sameSecond: [600, 300],
    );
    final summary = await importer(library).run();
    expect(summary.end, ImportEnd.finished);
    expect(sink.stored, hasLength(2000));
    expect(summary.counts.read, 2000);
    expect(summary.counts.created, 2000);
    expect(summary.counts.alreadyStored, 0);
    expect(summary.warnings, isEmpty);
  });

  test('GH39-AC16: two links with one normalized URL: the older one is '
      'stored, and the other counts as already stored', () async {
    final library = SyntheticLibrary.generate(count: 500, duplicates: 10);
    final summary = await importer(library).run();
    expect(summary.counts.read, 500);
    expect(summary.counts.created, 490);
    expect(summary.counts.alreadyStored, 10);
    // The stored link is the older one of each pair.
    final duplicate = library.links.firstWhere((l) => l.url.endsWith('#again'));
    final older = library.links[library.links.indexOf(duplicate) - 1];
    expect(sink.stored[normalizeUrl(duplicate.url)]!.savedAt, older.addedAt);
  });

  test('GH39-AC26: the checkpoint has mode 0600 and holds no URL, title, '
      'or tag', () async {
    final library = SyntheticLibrary.generate(
      count: 600,
      tagged: 50,
      marker: 'marker39',
    );
    await importer(library).run();
    final file = File(p.join(temp.path, 'import', 'goodlinks.json'));
    final text = file.readAsStringSync();
    expect(text, isNot(contains('marker39')));
    expect(text, isNot(contains('example.')));
    expect(text, isNot(contains('Synthetic')));
    final json = checkpointFile();
    expect(json.keys.toSet(), {
      'schema',
      'server',
      'credential',
      'cursor',
      'counts',
      'startedAt',
      'updatedAt',
      'finishedAt',
    });
    expect(json['schema'], ImportCheckpoint.schema);
    expect(json['server'], server);
    expect((json['cursor']! as Map).keys.toSet(), {'at', 'ids', 'exclusive'});
    expect(
      (json['cursor']! as Map)['at'],
      goodLinksTime(library.links.last.addedAt),
    );
    expect((json['cursor']! as Map)['ids'], [library.links.last.id]);
    expect(json['finishedAt'], isNotNull);
    expect(file.statSync().mode & 0x1ff, 0x180);
    expect(
      Directory(p.join(temp.path, 'import')).statSync().mode & 0x1ff,
      0x1c0,
    );
  });

  test('GH39-AC27: a run that stopped in page 4 goes on from the '
      'checkpoint, and each link is stored one time', () async {
    final library = SyntheticLibrary.generate(count: 2000);
    // 3 calls a page: call 10 is the first call of page 4.
    sink.failAtCall = 10;
    final first = await importer(library).run();
    expect(first.end, ImportEnd.failed);
    expect(first.failure, isA<ImportSendException>());
    // Each page after the first reads its border link again and drops it.
    expect(first.counts.read, 748);
    expect(first.counts.pages, 3);
    final at = (checkpointFile()['cursor']! as Map)['at']! as String;
    expect(at, goodLinksTime(library.links[747].addedAt));
    expect(checkpointFile()['finishedAt'], isNull);

    library.requests.clear();
    final second = await importer(library).run();
    expect(second.end, ImportEnd.finished);
    expect(second.resumed, isTrue);
    expect(library.linkRequests.first, [
      'link',
      'search',
      '--sort',
      'oldest-saved',
      '--added-after',
      goodLinksTime(
        library.links[747].addedAt.subtract(const Duration(seconds: 1)),
      ),
      '--added-before',
      '2100-01-01T00:00:00Z',
      '--limit',
      '250',
    ]);
    // The counts go on from the checkpoint.
    expect(second.counts.read, 2000);
    expect(second.counts.created, 2000);
    expect(second.counts.alreadyStored, 0);
    expect(sink.stored, hasLength(2000));
  });

  test('GH39-AC28: a stop between two batches of a page repeats that '
      'page, and the server takes each link one time', () async {
    final library = SyntheticLibrary.generate(count: 1000);
    // Call 5 is the second call of page 2: 100 of its links are stored.
    sink.failAtCall = 5;
    sink.failure = const SinkFailed('stopped');
    final first = await importer(library).run();
    expect(first.end, ImportEnd.failed);
    expect(sink.stored, hasLength(350));
    expect(first.counts.created, 250, reason: 'the checkpoint has page 1');

    final second = await importer(library).run();
    expect(second.end, ImportEnd.finished);
    expect(sink.stored, hasLength(1000));
    expect(second.counts.read, 1000);
    expect(second.counts.alreadyStored, 100);
    expect(second.counts.created + second.counts.alreadyStored, 1000);
  });

  test('GH39-AC29: a stop inside a same-second read leaves the checkpoint '
      'from before that second', () async {
    final library = SyntheticLibrary([
      for (var i = 0; i < 250; i++)
        GoodLinksLink(
          id: 'a$i',
          url: 'https://example.com/a/$i',
          addedAt: DateTime.utc(2012).add(Duration(minutes: i)),
        ),
      for (var i = 0; i < 600; i++)
        GoodLinksLink(
          id: 's$i',
          url: 'https://example.com/s/$i',
          addedAt: DateTime.utc(2013),
        ),
    ]);
    // Page 1 is 3 calls. Call 6 is in the second request of the second.
    sink.failAtCall = 6;
    final first = await importer(library).run();
    expect(first.end, ImportEnd.failed);
    final cursor = checkpointFile()['cursor']! as Map;
    expect(cursor['at'], goodLinksTime(library.links[249].addedAt));
    expect(cursor['exclusive'], isFalse);

    library.requests.clear();
    final second = await importer(library).run();
    expect(second.end, ImportEnd.finished);
    final offsets = [
      for (final request in library.linkRequests)
        if (request.contains('--offset')) request.last,
    ];
    expect(offsets, ['0', '250', '500']);
    expect(sink.stored, hasLength(850));
    expect(second.counts.read, 850);
  });

  test('GH39-AC30: a checkpoint of another server or other credentials '
      'stops the run, and --restart deletes it', () async {
    final library = SyntheticLibrary.generate(count: 300);
    await importer(library).run();
    await expectLater(
      importer(library, serverUrl: 'https://other.example/').run(),
      throwsA(
        isA<CheckpointMismatchException>().having(
          (e) => e.server,
          'server',
          isTrue,
        ),
      ),
    );
    await expectLater(
      importer(library, mark: 'ffffffff').run(),
      throwsA(
        isA<CheckpointMismatchException>().having(
          (e) => e.server,
          'server',
          isFalse,
        ),
      ),
    );
    final other = importer(library, mark: 'ffffffff');
    await other.restart();
    expect(
      File(p.join(temp.path, 'import', 'goodlinks.json')).existsSync(),
      isFalse,
    );
    library.requests.clear();
    final summary = await other.run();
    expect(library.requests.first, isNot(contains('--added-after')));
    expect(summary.counts.alreadyStored, 300);
  });

  test('GH39-AC30: a checkpoint with an unknown schema number stops the '
      'run', () async {
    Directory(p.join(temp.path, 'import')).createSync();
    File(p.join(temp.path, 'import', 'goodlinks.json'))
        .writeAsStringSync('{"schema": 99}');
    await expectLater(
      importer(SyntheticLibrary.generate(count: 3)).run(),
      throwsA(isA<CheckpointSchemaException>()),
    );
    File(p.join(temp.path, 'import', 'goodlinks.json'))
        .writeAsStringSync('not json');
    await expectLater(
      importer(SyntheticLibrary.generate(count: 3)).run(),
      throwsFormatException,
    );
  });

  test(
    'GH39-AC31: a run after a full import reads only from the last '
    'saved time; with a restart it reads all and stores nothing new',
    () async {
      final library = SyntheticLibrary.generate(count: 600);
      await importer(library).run();
      library.requests.clear();

      final again = await importer(library).run();
      expect(again.end, ImportEnd.finished);
      expect(again.resumed, isFalse);
      expect(library.linkRequests, hasLength(1));
      expect(library.linkRequests.single, contains('--added-after'));
      expect(again.counts.read, 0);
      expect(again.counts.created, 0);

      // A link that GoodLinks got later is read by the next run.
      library.links.add(
        GoodLinksLink(
          id: 'late',
          url: 'https://example.com/late',
          addedAt: library.links.last.addedAt.add(const Duration(hours: 1)),
        ),
      );
      final later = await importer(library).run();
      expect(later.counts.read, 1);
      expect(later.counts.created, 1);

      final full = importer(library);
      await full.restart();
      final all = await full.run();
      expect(all.counts.read, 601);
      expect(all.counts.created, 0);
      expect(all.counts.alreadyStored, 601);
    },
  );

  test('GH39-AC32: a second import of the profile does not start while one '
      'runs, and the lock of a dead process does not block', () async {
    final library = SyntheticLibrary.generate(count: 10);
    final files = ImportFiles(temp);
    await files.locked(() async {});
    final script = File(p.join(temp.path, 'holder.dart'))
      ..writeAsStringSync('''
import 'dart:io';
Future<void> main(List<String> a) async {
  final f = File(a[0]).openSync(mode: FileMode.append);
  f.lockSync(FileLock.blockingExclusive);
  stdout.writeln('locked');
  await stdin.first;
}
''');
    final holder = await Process.start(Platform.resolvedExecutable, [
      'run',
      script.path,
      p.join(temp.path, 'import', 'goodlinks.lock'),
    ]);
    await holder.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(minutes: 1));
    await expectLater(
      importer(library).run(),
      throwsA(isA<ImportRunningException>()),
    );
    expect(sink.calls, 0);
    // The holder dies with the lock in its hands.
    holder.kill(ProcessSignal.sigkill);
    await holder.exitCode;
    final summary = await importer(library).run();
    expect(summary.end, ImportEnd.finished);
    expect(summary.counts.created, 10);
  });

  group('dry run', () {
    test('GH39-AC34: reads and maps the library, and has no sender', () async {
      final library = SyntheticLibrary.generate(count: 700, notHttp: 5);
      final run = importer(library, dryRun: true);
      expect(run.sender, isNull);
      final summary = await run.run();
      expect(summary.dryRun, isTrue);
      expect(summary.serverCalls, 0);
      expect(sink.calls, 0);
      expect(summary.counts.read, 700);
    });

    test('GH39-AC35: counts the links to send, the skipped links, the '
        'suspect dates, and the URLs that another link has', () async {
      final library = SyntheticLibrary.generate(
        count: 1000,
        notHttp: 5,
        duplicates: 8,
        sameSecond: [300],
      );
      library.links.add(
        GoodLinksLink(
          id: 'old',
          url: 'https://example.com/old',
          addedAt: library.links.last.addedAt.add(const Duration(days: 1)),
        ),
      );
      library.links.insert(
        0,
        GoodLinksLink(
          id: 'epoch',
          url: 'https://example.com/epoch',
          addedAt: DateTime.utc(1970),
        ),
      );
      final summary = await importer(library, dryRun: true).run();
      final counts = summary.counts;
      expect(counts.read, 1002);
      expect(counts.notHttp, 5);
      expect(counts.invalid, 0);
      expect(counts.toSend, 997);
      expect(counts.suspectDates, 1);
      expect(counts.duplicateUrls, 8);
      expect(counts.created, 0);
      expect(counts.alreadyStored, 0);
      expect(counts.read, counts.toSend + counts.skipped);
      expect(summary.skippedIds, hasLength(5));
    });

    test('GH39-AC36: a dry run has its own checkpoint, resumes from it, '
        'and deletes it at the end', () async {
      final library = SyntheticLibrary.generate(
        count: 1000,
        marker: 'marker39',
      );
      // A real import first: its checkpoint must not change.
      sink.failAtCall = 4;
      await importer(library).run();
      final real = File(p.join(temp.path, 'import', 'goodlinks.json'))
          .readAsStringSync();

      // The dry run stops in its third page. Request 1 reads highlights.
      var requests = 0;
      final stopped = await importer(
        library,
        dryRun: true,
        run: (arguments, timeout) async {
          requests++;
          return requests >= 4
              ? const GoodLinksOutput(
                  1,
                  '',
                  'Error: Unable to reach the GoodLinks API.',
                )
              : library.answer(arguments);
        },
      ).run();
      expect(stopped.end, ImportEnd.failed);
      expect(stopped.failure, isA<GoodLinksException>());
      expect(stopped.counts.read, 499);
      expect(importFiles(), [
        'goodlinks.dry-run.json',
        'goodlinks.json',
        'goodlinks.lock',
      ]);

      final done = await importer(library, dryRun: true).run();
      expect(done.end, ImportEnd.finished);
      expect(done.resumed, isTrue);
      expect(done.counts.read, 1000);
      expect(done.warnings.single, contains('went on from a checkpoint'));
      expect(importFiles(), [
        'goodlinks.dry-run-result.json',
        'goodlinks.json',
        'goodlinks.lock',
      ]);
      expect(
        File(p.join(temp.path, 'import', 'goodlinks.json')).readAsStringSync(),
        real,
      );
      final result = File(
        p.join(temp.path, 'import', 'goodlinks.dry-run-result.json'),
      );
      expect(result.readAsStringSync(), isNot(contains('marker39')));
      expect(result.statSync().mode & 0x1ff, 0x180);
      expect(
        ((jsonDecode(result.readAsStringSync()) as Map)['counts']
            as Map)['toSend'],
        1000,
      );
    });
  });

  test(
    'GH39-AC40: no temporary file stays after a success or a failure',
    () async {
      final library = SyntheticLibrary.generate(count: 600);
      sink.failAtCall = 4;
      await importer(library).run();
      expect(importFiles(), ['goodlinks.json', 'goodlinks.lock']);
      await importer(library).run();
      expect(importFiles(), ['goodlinks.json', 'goodlinks.lock']);
      expect(
        temp.listSync(recursive: true).where((e) => e.path.endsWith('.tmp')),
        isEmpty,
      );
    },
  );

  test(
    'GH39-AC43: 150,000 links with 2,100 in one second finish, each link '
    'is sent one time, and the import adds less than 300 MB of memory',
    () async {
      final library = SyntheticLibrary.generate(
        count: 150000,
        sameSecond: [2100, 400, 300],
        notHttp: 55,
        read: 20000,
        tagged: 9000,
      );
      final sent = <String>{};
      var twice = 0;
      final counting = _CountingOnlySink((links) {
        for (final link in links) {
          if (!sent.add(link.normalizedUrl)) twice++;
        }
      });
      final cli = GoodLinksCli(library.run, delay: (_) async {});
      final before = ProcessInfo.currentRss;
      final watch = Stopwatch()..start();
      final summary = await GoodLinksImport(
        pager: GoodLinksPager(cli, pageSize: 250),
        cli: cli,
        files: ImportFiles(temp),
        server: server,
        credential: credential,
        sender: ImportSender(counting, burst: 1 << 30, delay: (_) async {}),
      ).run();
      final grown = (ProcessInfo.maxRss - before) / (1024 * 1024);
      // ignore: avoid_print
      print(
        'read ${summary.counts.read}, new ${summary.counts.created}, '
        'skipped ${summary.counts.skipped}, pages ${summary.counts.pages}, '
        'server calls ${summary.serverCalls}, '
        '${watch.elapsed.inSeconds} s, '
        'max RSS ${(ProcessInfo.maxRss / (1024 * 1024)).round()} MB '
        '(grew ${grown.round()} MB; the synthetic library is in this '
        'process too)',
      );
      expect(summary.end, ImportEnd.finished);
      expect(summary.counts.read, 150000);
      expect(summary.counts.notHttp, 55);
      expect(sent, hasLength(150000 - 55));
      expect(twice, 0);
      // The test process also holds the Dart test runner and the synthetic
      // library, so the measure is what the import adds.
      expect(grown, lessThan(300));
    },
    tags: 'slow',
    timeout: const Timeout(Duration(minutes: 30)),
  );

  group('GH-41', () {
    test('GH41-AC21: the goodlinks namespace keeps every field and every '
        'highlight, sorted by id', () async {
      final library = SyntheticLibrary.generate(count: 12, highlights: 9);
      final summary = await importer(library).run();
      expect(summary.end, ImportEnd.finished);
      expect(summary.counts.highlights, 9);
      expect(sink.attributes, hasLength(12));
      // The size of the sent values, as a dry run shows it before a write.
      expect(
        summary.counts.attributesBytes,
        [
          for (final of in sink.attributes.values)
            utf8
                .encode(
                  encodeCustomAttributes({
                    goodLinksNamespace: of[goodLinksNamespace]!,
                  }),
                )
                .length,
        ].reduce((a, b) => a + b),
      );
      final raw = jsonDecode(
        library.answer(const [
          'link',
          'search',
          '--sort',
          'oldest-saved',
          '--limit',
          '1000',
        ]).stdout,
      ) as Map<String, Object?>;
      for (final object
          in (raw['data']! as List).cast<Map<String, Object?>>()) {
        final link = sink.stored.values.singleWhere(
          (link) => link.url == object['url'],
        );
        final value = sink.attributes[link.normalizedUrl]![goodLinksNamespace]!;
        // Every key as the CLI gave it, also one that Atode does not know.
        expect(value['fields'], object);
        final highlights = (value['highlights']! as List)
            .cast<Map<String, Object?>>();
        expect(
          highlights,
          library.highlights.where((h) => h['linkID'] == object['id']),
        );
        final ids = [for (final h in highlights) h['id']! as String];
        expect(ids, [...ids]..sort());
      }
      expect(
        sink.attributes.values.any(
          (of) => (of[goodLinksNamespace]!['fields']! as Map).containsKey(
            'futureField',
          ),
        ),
        isTrue,
      );
    });

    test('GH41-AC22: a stored link keeps its fields; a second run changes no '
        'namespace', () async {
      final library = SyntheticLibrary.generate(count: 20, highlights: 4);
      final first = library.links.first;
      // The account already holds the first URL, read and with its own title.
      final held = Link.capture(
        url: first.url,
        title: 'Kept title',
        savedAt: DateTime.utc(2020),
        source: LinkSource.manual,
      ).markRead(DateTime.utc(2021));
      sink.stored[held.normalizedUrl] = held;

      var summary = await importer(library).run();
      expect(summary.counts.created, 19);
      expect(summary.counts.alreadyStored, 1);
      expect(summary.counts.attributesUpdated, 20);
      expect(sink.stored[held.normalizedUrl], same(held));
      expect(sink.attributes[held.normalizedUrl], contains(goodLinksNamespace));

      summary = await importer(library).run(restart: true);
      expect(summary.counts.attributesUpdated, 0);
      expect(summary.counts.attributesUnchanged, 20);
    });

    test('GH41-AC22: a namespace over the limit stores the link with no '
        'namespace, and counts it', () async {
      final library = SyntheticLibrary.generate(count: 3);
      final big = SyntheticLibrary(
        library.links,
        highlights: [
          {
            'id': 'h1',
            'linkID': library.links[1].id,
            'content': 'x' * 70000,
            'createdAt': goodLinksTime(DateTime.utc(2026)),
          },
        ],
      );
      final summary = await importer(big).run();
      expect(summary.end, ImportEnd.finished);
      expect(summary.counts.created, 3);
      expect(summary.counts.attributesUpdated, 2);
      expect(summary.counts.attributesSkipped, 1);
      expect(summary.counts.highlights, 0);
      expect(summary.skippedIds.single.reason, SkipReason.attributesTooLarge);
      expect(summary.skippedIds.single.id, library.links[1].id);
    });

    test('GH41-AC20: a second source uses the same sender and keeps the '
        'goodlinks namespace', () async {
      final library = SyntheticLibrary.generate(count: 5);
      await importer(library).run();
      final other = ImportSender(
        sink,
        namespace: 'test-source',
        burst: 1 << 30,
        delay: (_) async {},
      );
      final result = await other.sendItems([
        for (final link in sink.stored.values.toList())
          ImportItem(link, {'rank': 1}),
      ]);
      expect(result.attributesUpdated, 5);
      for (final of in sink.attributes.values) {
        expect(of.keys, unorderedEquals([goodLinksNamespace, 'test-source']));
      }
    });

    test('GH41-AC24: a checkpoint of schema 1 starts from the beginning, '
        'with a note', () async {
      final library = SyntheticLibrary.generate(count: 8);
      await importer(library).run();
      final file = File(p.join(temp.path, 'import', 'goodlinks.json'));
      final old = checkpointFile()..['schema'] = 1;
      (old['counts']! as Map)
        ..remove('attributesUpdated')
        ..remove('highlights');
      file.writeAsStringSync(jsonEncode(old));
      sink.attributes.clear();

      final summary = await importer(library).run();
      expect(summary.end, ImportEnd.finished);
      expect(summary.resumed, isFalse);
      expect(summary.counts.read, 8);
      expect(summary.counts.attributesUpdated, 8);
      expect(summary.warnings.join(), contains('from the start'));
      expect(checkpointFile()['schema'], ImportCheckpoint.schema);
    });
  });

  group('GH-41 step 3: article text', () {
    const mib = 1024 * 1024;
    List<String> page(SyntheticLibrary library, int from, int to) => [
      for (final link in library.links.sublist(from, to)) link.id,
    ];

    test('GH41-AC37: the import stores the cached article text, counts '
        'none and too large, and retries a failed read', () async {
      final library = SyntheticLibrary.generate(
        count: 995,
        articles: 600,
        largeArticles: 1,
      )..articleFailNext = 1;
      final summary = await importer(library, articles: true).run();
      expect(summary.end, ImportEnd.finished);
      expect(summary.counts.articlesFound, 599);
      expect(summary.counts.articlesStored, 599);
      expect(summary.counts.articlesUnchanged, 0);
      expect(summary.counts.articlesNone, 395);
      expect(summary.counts.articlesTooLarge, 1);
      expect(summary.counts.articlesNotFound, 0);
      expect(summary.goodLinksRetries, 1);
      expect(sink.articles, hasLength(599));
      final small = library.articles.values.where((t) => t.length <= mib);
      expect(
        summary.counts.articleBytes,
        small.fold<int>(0, (n, t) => n + utf8.encode(t).length),
      );
      for (final link in library.links) {
        final text = library.articles[link.id];
        final key = normalizeUrl(link.url);
        if (text == null || text.length > mib) {
          expect(sink.articles[key], isNull);
        } else {
          expect(sink.articles[key], (source: 'goodlinks', markdown: text));
        }
      }
      // One read for each link, and one more for the failed try.
      expect(library.contentRequests, hasLength(996));
      for (final request in library.contentRequests) {
        expect(request, [
          'link',
          'content',
          request[2],
          '--format',
          'markdown',
          '--auto-download',
          'false',
        ]);
      }
      expect(
        summary.skippedIds.where((s) => s.reason == SkipReason.articleTooLarge),
        hasLength(1),
      );
    });

    test('GH41-AC49: a link whose article read always fails keeps its link '
        'and its data, has no article, and the import goes on', () async {
      final library = SyntheticLibrary.generate(count: 995, articles: 600);
      final stuck = library.articles.keys.elementAt(10);
      library.stuckArticles.add(stuck);
      final summary = await importer(library, articles: true).run();
      expect(summary.end, ImportEnd.finished);
      expect(summary.counts.articlesUnavailable, 1);
      expect(summary.counts.articlesFound, 599);
      expect(summary.counts.articlesStored, 599);
      final link = library.links.firstWhere((l) => l.id == stuck);
      final key = normalizeUrl(link.url);
      expect(sink.stored, contains(key));
      expect(sink.attributes[key], contains(goodLinksNamespace));
      expect(sink.articles[key], isNull);
      expect(
        summary.skippedIds.where(
          (s) => s.reason == SkipReason.articleUnavailable,
        ),
        [(id: stuck, reason: SkipReason.articleUnavailable)],
      );
      // The tries of the import (2 in this test) for the stuck link only.
      expect(library.contentRequests.where((r) => r[2] == stuck), hasLength(2));
    });

    test('GH41-AC49: three links in a row with no article answer stop the '
        'import, as GoodLinks is down', () async {
      final library = SyntheticLibrary.generate(count: 300);
      library.stuckArticles.addAll(library.links.take(3).map((l) => l.id));
      final summary = await importer(library, articles: true).run();
      expect(summary.end, ImportEnd.failed);
      expect(summary.failure, isA<GoodLinksException>());
      expect(sink.stored, isEmpty);
    });

    group('GH41-AC52: articles of new links only', () {
      // The first 300 links are on the server before the run.
      late SyntheticLibrary library;
      setUp(() {
        library = SyntheticLibrary.generate(count: 600, articles: 600);
        for (final source in library.links.take(300)) {
          final link = (mapGoodLinksLink(source) as Mapped).link;
          sink.stored[link.normalizedUrl] = link;
        }
      });
      Future<Set<String>> known() async => {...sink.stored.keys};
      String keyOf(GoodLinksLink source) => normalizeUrl(source.url);

      test('reads the article of each new link and of no known link', () async {
        final summary = await importer(
          library,
          articles: true,
          knownLinks: known,
        ).run();
        expect(summary.end, ImportEnd.finished);
        expect(summary.counts.created, 300);
        expect(summary.counts.articlesSkippedKnown, 300);
        expect(library.contentRequests.map((r) => r[2]).toSet(), {
          for (final source in library.links.skip(300)) source.id,
        });
        expect(sink.articles.keys.toSet(), {
          for (final source in library.links.skip(300))
            if (library.articles.containsKey(source.id)) keyOf(source),
        });
        expect(importFiles(), isNot(contains('goodlinks-known.json')));
      });

      test('a run that stopped after it saved links with no article reads '
          'their articles when it goes on', () async {
        // The first batch of page 2 saves links 250-349; its articles fail.
        sink.failArticlesFor = {keyOf(library.links[320])};
        final first = await importer(
          library,
          articles: true,
          knownLinks: known,
        ).run();
        expect(first.end, ImportEnd.failed);
        expect(sink.stored.containsKey(keyOf(library.links[320])), isTrue);
        expect(sink.articles.containsKey(keyOf(library.links[320])), isFalse);
        expect(importFiles(), contains('goodlinks-known.json'));
        expect(
          File(p.join(temp.path, 'import', 'goodlinks-known.json'))
              .readAsStringSync(),
          isNot(contains('example')),
        );
        final second = await importer(
          library,
          articles: true,
          knownLinks: known,
        ).run();
        expect(second.end, ImportEnd.finished);
        expect(second.resumed, isTrue);
        expect(sink.articles.keys.toSet(), {
          for (final source in library.links.skip(300))
            if (library.articles.containsKey(source.id)) keyOf(source),
        });
        expect(importFiles(), isNot(contains('goodlinks-known.json')));
      });
    });

    test('GH41-AC38: a second import changes no article', () async {
      final library = SyntheticLibrary.generate(count: 300, articles: 120);
      await importer(library, articles: true).run();
      final stores = {...sink.articleStores};
      final summary = await importer(
        library,
        articles: true,
      ).run(restart: true);
      expect(summary.counts.articlesStored, 0);
      expect(summary.counts.articlesUnchanged, 120);
      expect(sink.articleStores, stores);
    });

    test('GH41-AC39: a stop before the articles of page 2 reads them again, '
        'and each article is stored once', () async {
      final library = SyntheticLibrary.generate(count: 700, articles: 400);
      final second = page(library, 250, 500).toSet();
      sink.failArticlesFor = {
        for (final link in library.links)
          if (second.contains(link.id)) normalizeUrl(link.url),
      };
      final stopped = await importer(library, articles: true).run();
      expect(stopped.end, isNot(ImportEnd.finished));
      final firstReads = library.contentRequests.length;

      final summary = await importer(library, articles: true).run();
      expect(summary.end, ImportEnd.finished);
      final again = library.contentRequests
          .skip(firstReads)
          .map((r) => r[2])
          .toSet();
      expect(again.containsAll(second), isTrue);
      expect(sink.articles, hasLength(400));
      expect(sink.articleStores.values.every((n) => n == 1), isTrue);
    });

    test(
      'GH41-AC40: with articles off, no request uses link content',
      () async {
        final library = SyntheticLibrary.generate(count: 300, articles: 120);
        final summary = await importer(library).run();
        expect(summary.end, ImportEnd.finished);
        expect(library.contentRequests, isEmpty);
        expect(sink.articleCalls, 0);
        expect(summary.articles, isFalse);
      },
    );

    test(
      'GH41-AC41: the dry run counts the articles and sends nothing',
      () async {
        final library = SyntheticLibrary.generate(
          count: 300,
          articles: 120,
          largeArticles: 2,
        );
        final summary = await importer(
          library,
          dryRun: true,
          articles: true,
        ).run();
        expect(summary.end, ImportEnd.finished);
        expect(summary.articles, isTrue);
        expect(summary.counts.articlesFound, 118);
        expect(summary.counts.articlesTooLarge, 2);
        expect(summary.counts.articlesNone, 180);
        expect(summary.counts.articleBytes, greaterThan(0));
        expect(sink.calls, 0);
        expect(sink.articleCalls, 0);
      },
    );
  });
}

final class _CountingOnlySink implements ImportSink {
  _CountingOnlySink(this._onBatch);

  final void Function(List<Link> links) _onBatch;

  @override
  Future<List<bool>> saveBatch(List<Link> links) async {
    _onBatch(links);
    return List.filled(links.length, true);
  }

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) async => List.filled(writes.length, AttributesResult.updated);

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) async => List.filled(writes.length, ArticleResult.stored);
}
