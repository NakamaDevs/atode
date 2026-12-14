import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_import.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_pager.dart';
import 'package:atode_cli/src/import/goodlinks/import_checkpoint.dart';
import 'package:atode_cli/src/import/goodlinks/import_sender.dart';
import 'package:atode_cli/src/import/goodlinks/import_sink.dart';
import 'package:atode_client/atode_client.dart' show AttributesResult;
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
  }) {
    final cli = GoodLinksCli(run ?? library.run, tries: 2, delay: (_) async {});
    return GoodLinksImport(
      pager: GoodLinksPager(cli),
      cli: cli,
      files: ImportFiles(temp),
      server: serverUrl,
      credential: mark,
      sender: dryRun
          ? null
          : ImportSender(sink, burst: 1 << 30, delay: (_) async {}),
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
    expect(library.requests.first, [
      'link',
      'search',
      '--sort',
      'oldest-saved',
      '--added-after',
      goodLinksTime(
        library.links[747].addedAt.subtract(const Duration(seconds: 1)),
      ),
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
      for (final request in library.requests)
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
      expect(library.requests, hasLength(1));
      expect(library.requests.single, contains('--added-after'));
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

      // The dry run stops in its third request.
      var requests = 0;
      final stopped = await importer(
        library,
        dryRun: true,
        run: (arguments, timeout) async {
          requests++;
          return requests >= 3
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
        pager: GoodLinksPager(cli),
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
}
