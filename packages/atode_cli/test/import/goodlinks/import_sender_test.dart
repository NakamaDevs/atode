import 'dart:math';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart'
    show ImportInterrupted;
import 'package:atode_cli/src/import/goodlinks/import_sender.dart';
import 'package:atode_cli/src/import/goodlinks/import_sink.dart';
import 'package:atode_client/atode_client.dart'
    show ArticleResult, AttributesResult;
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

Link link(int i, {String title = ''}) => Link.capture(
  url: 'https://example.com/sender/$i',
  title: title,
  savedAt: DateTime.utc(2012).add(Duration(minutes: i)),
  source: LinkSource.goodLinks,
);

/// A sink that counts calls, and follows a script of failures.
final class CountingSink implements ImportSink {
  final batches = <List<Link>>[];
  final failures = <SinkException>[];
  final stored = <String>{};

  /// A batch with one of these URLs is refused.
  final bad = <String>{};

  /// When set, the answer has this many outcomes.
  int? answerLength;
  void Function()? onCall;

  @override
  Future<List<bool>> saveBatch(List<Link> links) async {
    batches.add(links);
    onCall?.call();
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (links.any((link) => bad.contains(link.url))) {
      throw const SinkRefusedBatch();
    }
    final flags = [for (final link in links) stored.add(link.normalizedUrl)];
    return answerLength == null ? flags : List.filled(answerLength!, true);
  }

  /// Each putAttributes call, as its namespace and keys.
  final attributeCalls = <(String, List<String>)>[];

  /// A value with this key in it is refused.
  final badValueKey = 'refuse-me';

  /// Each putArticles call, as its source and keys (GH-41 step 3).
  final articleCalls = <(String, List<String>)>[];

  @override
  Future<List<ArticleResult>> putArticles(
    String source,
    List<ArticleWrite> writes,
  ) async {
    articleCalls.add((source, [for (final w in writes) w.normalizedUrl]));
    return List.filled(writes.length, ArticleResult.stored);
  }

  @override
  Future<List<AttributesResult>> putAttributes(
    String namespace,
    List<AttributesWrite> writes,
  ) async {
    attributeCalls.add((namespace, [for (final w in writes) w.normalizedUrl]));
    onCall?.call();
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (writes.any((write) => write.value.containsKey(badValueKey))) {
      throw const SinkRefusedBatch();
    }
    return [
      for (final write in writes)
        stored.contains(write.normalizedUrl)
            ? AttributesResult.updated
            : AttributesResult.notFound,
    ];
  }
}

void main() {
  late CountingSink sink;
  late DateTime now;
  late List<Duration> waits;

  ImportSender sender({int batchSize = 100}) => ImportSender(
    sink,
    batchSize: batchSize,
    clock: () => now,
    random: Random(39),
    delay: (wait) async {
      waits.add(wait);
      now = now.add(wait);
    },
  );

  setUp(() {
    sink = CountingSink();
    now = DateTime.utc(2026, 12, 10, 12);
    waits = [];
  });

  test('GH39-AC17: a page of 250 goes in calls of 100, 100, and 50', () async {
    final result = await sender().send([for (var i = 0; i < 250; i++) link(i)]);
    expect(sink.batches.map((batch) => batch.length), [100, 100, 50]);
    expect(result.created, 250);
    expect(result.alreadyStored, 0);
    expect(result.refused, isEmpty);
  });

  test('GH39-AC17: no call has more than 256 KiB of links', () async {
    final big = 'x' * (60 * 1024);
    await sender().send([for (var i = 0; i < 20; i++) link(i, title: big)]);
    expect(sink.batches.map((batch) => batch.length), [4, 4, 4, 4, 4]);
  });

  test('GH39-AC18: --batch-size N puts at most N links in a call', () async {
    await sender(batchSize: 7).send([for (var i = 0; i < 30; i++) link(i)]);
    expect(sink.batches.map((batch) => batch.length), [7, 7, 7, 7, 2]);
    expect(() => sender(batchSize: 0), throwsRangeError);
    expect(() => sender(batchSize: 101), throwsRangeError);
  });

  test('GH39-AC19: a 429 keeps the batch, waits a random time under the '
      'cap, and sends again', () async {
    sink.failures.addAll(const [SinkRateLimited(), SinkRateLimited()]);
    final s = sender();
    final result = await s.send([link(1), link(2)]);
    expect(result.created, 2);
    expect(sink.batches, hasLength(3));
    expect(sink.batches.every((batch) => batch.length == 2), isTrue);
    expect(waits, hasLength(2));
    expect(waits[0], lessThanOrEqualTo(const Duration(seconds: 2)));
    expect(waits[1], lessThanOrEqualTo(const Duration(seconds: 4)));
    expect(s.retries, 2);

    // A success sets the count back: the next 429 waits under 2 s again.
    waits.clear();
    sink.failures.add(const SinkRateLimited());
    await s.send([link(3)]);
    expect(waits.single, lessThanOrEqualTo(const Duration(seconds: 2)));
  });

  test('GH39-AC19: the wait has a cap of 300 seconds', () {
    final random = Random(1);
    for (var n = 0; n < 40; n++) {
      final cap = n >= 8 ? 300 : min(300, 2 << n);
      for (var i = 0; i < 50; i++) {
        expect(
          ImportSender.backoff(n, random),
          lessThanOrEqualTo(Duration(seconds: cap)),
        );
      }
    }
    expect(
      ImportSender.backoff(0, random),
      lessThanOrEqualTo(const Duration(seconds: 2)),
    );
  });

  test('GH39-AC19: 10 times 429 in a row stops the import', () async {
    sink.failures.addAll(List.filled(10, const SinkRateLimited()));
    await expectLater(
      sender().send([link(1)]),
      throwsA(
        isA<ImportSendException>()
            .having((e) => e.cause, 'cause', isA<SinkRateLimited>())
            .having((e) => e.tries, 'tries', 10),
      ),
    );
    expect(sink.batches, hasLength(10));
    expect(sink.stored, isEmpty);
  });

  test('GH39-AC20: a network error or a 5xx has at most 5 tries', () async {
    sink.failures.addAll(List.filled(5, const SinkUnavailable('status 503')));
    await expectLater(
      sender().send([link(1)]),
      throwsA(
        isA<ImportSendException>()
            .having((e) => e.cause, 'cause', isA<SinkUnavailable>())
            .having((e) => e.tries, 'tries', 5),
      ),
    );
    expect(sink.batches, hasLength(5));

    sink.batches.clear();
    sink.failures.addAll(List.filled(4, const SinkUnavailable('no answer')));
    expect((await sender().send([link(1)])).created, 1);
    expect(sink.batches, hasLength(5));
  });

  test('GH39-AC19, GH39-AC20: a mix of 429 and failures has at most 10 '
      'tries', () async {
    for (var i = 0; i < 10; i++) {
      sink.failures.add(
        i.isEven ? const SinkRateLimited() : const SinkUnavailable('503'),
      );
    }
    await expectLater(
      sender().send([link(1)]),
      throwsA(isA<ImportSendException>()),
    );
    expect(sink.batches, hasLength(10));
  });

  test('GH39-AC20: a 401 stops at once, with no retry', () async {
    sink.failures.add(const SinkUnauthorized());
    await expectLater(
      sender().send([link(1)]),
      throwsA(
        isA<ImportSendException>().having(
          (e) => e.cause,
          'cause',
          isA<SinkUnauthorized>(),
        ),
      ),
    );
    expect(sink.batches, hasLength(1));
    expect(waits, isEmpty);
  });

  test('GH39-AC21: from call 11 on, a call starts 1 second or more after '
      'the start of the call before', () async {
    final starts = <DateTime>[];
    sink.onCall = () => starts.add(now);
    await sender(batchSize: 1).send([for (var i = 0; i < 25; i++) link(i)]);
    expect(starts, hasLength(25));
    // The first 10 calls go at once.
    expect(starts.take(10).toSet(), hasLength(1));
    for (var i = 10; i < 25; i++) {
      expect(
        starts[i].difference(starts[i - 1]),
        greaterThanOrEqualTo(const Duration(seconds: 1)),
        reason: 'call ${i + 1}',
      );
    }
    expect(waits, hasLength(15));
  });

  test('GH39-AC21: a call that took a second already needs no wait', () async {
    sink.onCall = () => now = now.add(const Duration(milliseconds: 1500));
    await sender(batchSize: 1).send([for (var i = 0; i < 15; i++) link(i)]);
    expect(waits, isEmpty);
  });

  test('GH39-AC22: a refused batch is cut in halves until the refused '
      'link is alone, and every other link is stored', () async {
    final links = [for (var i = 0; i < 100; i++) link(i)];
    sink.bad.addAll([links[37].url, links[90].url]);
    final result = await sender().send(links);
    expect(result.refused, [37, 90]);
    expect(result.created, 98);
    expect(sink.stored, hasLength(98));
    expect(sink.stored, isNot(contains(links[37].normalizedUrl)));
    // No link is stored two times, so no good link was sent again after
    // the server took it.
    final sentOk = sink.batches
        .where((batch) => !batch.any((l) => sink.bad.contains(l.url)))
        .expand((batch) => batch)
        .map((l) => l.url);
    expect(sentOk.toSet(), hasLength(sentOk.length));
  });

  test('GH39-AC23: an answer with another number of outcomes stops the '
      'import', () async {
    sink.answerLength = 3;
    await expectLater(
      sender().send([link(1), link(2)]),
      throwsA(
        isA<ImportSendException>().having(
          (e) => e.cause,
          'cause',
          isA<SinkFailed>(),
        ),
      ),
    );
  });

  test('GH39-AC24: the link limit stops at once, with no retry and no '
      'halving', () async {
    sink.failures.add(const SinkQuotaExceeded(limit: 150, liveLinks: 100));
    await expectLater(
      sender().send([for (var i = 0; i < 100; i++) link(i)]),
      throwsA(
        isA<ImportSendException>().having(
          (e) => e.cause,
          'cause',
          isA<SinkQuotaExceeded>()
              .having((q) => q.limit, 'limit', 150)
              .having((q) => q.liveLinks, 'liveLinks', 100),
        ),
      ),
    );
    expect(sink.batches, hasLength(1));
    expect(waits, isEmpty);
  });

  test('GH39-AC33: after a stop, no new call starts', () async {
    var stop = false;
    sink.onCall = () => stop = true;
    final s = ImportSender(sink, batchSize: 1, stopped: () => stop);
    await expectLater(
      s.send([link(1), link(2)]),
      throwsA(isA<ImportInterrupted>()),
    );
    expect(sink.batches, hasLength(1));
  });
}
