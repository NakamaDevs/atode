import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show ArticleResult, AttributesResult, LinkToData, ServerpodSyncBackend;
import 'package:atode_core/atode_core.dart';

import 'goodlinks_cli.dart' show ImportInterrupted;
import 'import_sink.dart';

/// One link to import, the value of the namespace of the import for it,
/// or null for none (GH-41), and its article text, or null for none
/// (GH-41 step 3).
final class ImportItem {
  const ImportItem(this.link, [this.attributes, this.article]);

  final Link link;
  final Map<String, Object?>? attributes;
  final String? article;
}

/// What the server did with the links of one page.
final class SendResult {
  const SendResult({
    required this.created,
    required this.alreadyStored,
    required this.refused,
    this.attributesUpdated = 0,
    this.attributesUnchanged = 0,
    this.attributesNotFound = 0,
    this.attributesRefused = const [],
    this.articlesStored = 0,
    this.articlesUnchanged = 0,
    this.articlesNotFound = 0,
    this.articlesRefused = const [],
  });

  /// Articles that the server stored (GH-41 step 3).
  final int articlesStored;

  /// Articles that the server already had with the same text.
  final int articlesUnchanged;

  /// Articles of links that the account does not hold live.
  final int articlesNotFound;

  /// The positions of the items whose article the server refused.
  final List<int> articlesRefused;

  static const none = SendResult(created: 0, alreadyStored: 0, refused: []);

  /// Links whose namespace changed (GH41-AC22).
  final int attributesUpdated;

  /// Links whose namespace already had the value.
  final int attributesUnchanged;

  /// Links that the account does not hold live: the person deleted them
  /// in Atode. The import does not bring them back.
  final int attributesNotFound;

  /// The positions of the items whose value the server refused.
  final List<int> attributesRefused;

  /// Links that the server stored as new.
  final int created;

  /// Links whose normalized URL the account already holds.
  final int alreadyStored;

  /// The positions, in the list that was sent, of the links that the
  /// server refused (GH39-AC22).
  final List<int> refused;
}

/// The import stopped because the server did not take a batch. The
/// checkpoint is correct, and the same command resumes.
final class ImportSendException implements Exception {
  const ImportSendException(this.cause, {this.tries = 1});

  final SinkException cause;
  final int tries;

  @override
  String toString() => 'ImportSendException';
}

/// Sends the links of a page in batches, and waits and tries again as the
/// server asks (GH39-AC17 to GH39-AC24).
final class ImportSender {
  ImportSender(
    this._sink, {
    this.namespace,
    this.batchSize = ServerpodSyncBackend.maxSaveBatch,
    this.maxBatchBytes = 256 * 1024,
    this.rateLimitTries = 10,
    this.unavailableTries = 5,
    this.burst = 10,
    this.gap = const Duration(seconds: 1),
    DateTime Function()? clock,
    Random? random,
    Future<void> Function(Duration wait)? delay,
    bool Function()? stopped,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random(),
       _delay = delay ?? Future<void>.delayed,
       _stopped = stopped ?? _never {
    RangeError.checkValueInInterval(
      batchSize,
      1,
      ServerpodSyncBackend.maxSaveBatch,
      'batchSize',
    );
  }

  final ImportSink _sink;

  /// The namespace of the source in `customAttributes`, or null to send
  /// no attributes (GH-41).
  final String? namespace;

  /// The most links in one call.
  final int batchSize;

  /// The most bytes of encoded links in one call.
  final int maxBatchBytes;

  /// How many times in a row a call can get a `429`.
  final int rateLimitTries;

  /// How many times in a row a call can fail on the network or a `5xx`.
  final int unavailableTries;

  /// How many calls go before the import spaces them.
  final int burst;

  /// The least time from the start of one call to the start of the next,
  /// after [burst] calls. The exe.dev proxy passes about one POST each
  /// second after a first burst (GH39-AC21).
  final Duration gap;

  final DateTime Function() _clock;
  final Random _random;
  final Future<void> Function(Duration wait) _delay;
  final bool Function() _stopped;

  static bool _never() => false;

  /// How many calls reached the sink, with those that failed.
  int get calls => _calls;
  var _calls = 0;

  /// How many calls were sent again after a `429` or a failure.
  int get retries => _retries;
  var _retries = 0;

  /// How many links the server stored as new through this sender, with
  /// those of a page that did not finish.
  int get created => _created;
  var _created = 0;

  DateTime? _lastCall;

  /// The longest wait before a new try.
  static const maxWait = Duration(minutes: 5);

  /// The wait before try [n], counted from 0: a random time from 0 to
  /// `min(300 s, 2 s × 2^n)` (GH39-AC19).
  static Duration backoff(int n, Random random) {
    final cap = n >= 8
        ? maxWait
        : Duration(seconds: min(maxWait.inSeconds, 2 << n));
    return Duration(milliseconds: random.nextInt(cap.inMilliseconds + 1));
  }

  /// Sends [links] in order, with no attributes. Throws
  /// [ImportSendException] when the import must stop, and
  /// [ImportInterrupted] in place of a new call after a stop.
  Future<SendResult> send(List<Link> links) =>
      sendItems([for (final link in links) ImportItem(link)]);

  /// Sends the links of [items] in order. After each batch, it sends the
  /// attributes of the batch's links that the server took, to the
  /// [namespace] (GH41-AC22). Throws like [send].
  Future<SendResult> sendItems(List<ImportItem> items) async {
    final links = [for (final item in items) item.link];
    var created = 0;
    var alreadyStored = 0;
    final refused = <int>[];
    var updated = 0;
    var unchanged = 0;
    var notFound = 0;
    final attributesRefused = <int>[];
    var stored = 0;
    var same = 0;
    var gone = 0;
    final articlesRefused = <int>[];
    for (final (start, end) in _batches(links, (link) => link.toData())) {
      final before = refused.length;
      final flags = await _sendOrSplit<bool>(
        start,
        end,
        refused,
        (from, to) => _sink.saveBatch(links.sublist(from, to)),
      );
      for (final flag in flags) {
        flag ? created++ : alreadyStored++;
      }
      _created += flags.where((flag) => flag).length;
      final ns = namespace;
      if (ns == null) continue;
      final skip = refused.sublist(before).toSet();
      final positions = [
        for (var i = start; i < end; i++)
          if (!skip.contains(i) && items[i].attributes != null) i,
      ];
      final writes = [
        for (final i in positions)
          (
            normalizedUrl: items[i].link.normalizedUrl,
            value: items[i].attributes!,
          ),
      ];
      for (final (from, to) in _batches(writes, (write) => write.value)) {
        final refusedHere = <int>[];
        final results = await _sendOrSplit<AttributesResult>(
          from,
          to,
          refusedHere,
          (a, b) => _sink.putAttributes(ns, writes.sublist(a, b)),
        );
        for (final result in results) {
          switch (result) {
            case AttributesResult.updated:
              updated++;
            case AttributesResult.unchanged:
              unchanged++;
            case AttributesResult.notFound:
              notFound++;
          }
        }
        attributesRefused.addAll([for (final k in refusedHere) positions[k]]);
      }
      final withText = [
        for (var i = start; i < end; i++)
          if (!skip.contains(i) && items[i].article != null) i,
      ];
      final articles = [
        for (final i in withText)
          (
            normalizedUrl: items[i].link.normalizedUrl,
            markdown: items[i].article!,
          ),
      ];
      for (final (from, to) in articleBatches(articles)) {
        final refusedHere = <int>[];
        final results = await _sendOrSplit<ArticleResult>(
          from,
          to,
          refusedHere,
          (a, b) => _sink.putArticles(ns, articles.sublist(a, b)),
        );
        for (final result in results) {
          switch (result) {
            case ArticleResult.stored:
              stored++;
            case ArticleResult.unchanged:
            case ArticleResult.kept:
              same++;
            case ArticleResult.notFound:
              gone++;
          }
        }
        articlesRefused.addAll([for (final k in refusedHere) withText[k]]);
      }
    }
    return SendResult(
      created: created,
      alreadyStored: alreadyStored,
      refused: refused,
      attributesUpdated: updated,
      attributesUnchanged: unchanged,
      attributesNotFound: notFound,
      attributesRefused: attributesRefused,
      articlesStored: stored,
      articlesUnchanged: same,
      articlesNotFound: gone,
      articlesRefused: articlesRefused,
    );
  }

  /// The most articles of one `article.put` call (GH-41 Decision 11).
  static const maxArticleBatch = 50;

  /// The most bytes of UTF-8 Markdown of one `article.put` call.
  static const maxArticleBytes = 1024 * 1024;

  /// The ranges of [articles] that fit in one `article.put` call each.
  static Iterable<(int, int)> articleBatches(
    List<ArticleWrite> articles,
  ) sync* {
    var start = 0;
    var bytes = 0;
    for (var i = 0; i < articles.length; i++) {
      final size = utf8.encode(articles[i].markdown).length;
      if (i > start &&
          (i - start == maxArticleBatch || bytes + size > maxArticleBytes)) {
        yield (start, i);
        start = i;
        bytes = 0;
      }
      bytes += size;
    }
    if (articles.length > start) yield (start, articles.length);
  }

  /// The ranges of [values] that fit in one call each, by count and by
  /// the bytes of [encode] as JSON.
  Iterable<(int, int)> _batches<T>(
    List<T> values,
    Object? Function(T value) encode,
  ) sync* {
    var start = 0;
    var bytes = 0;
    for (var i = 0; i < values.length; i++) {
      final size = utf8.encode(jsonEncode(encode(values[i]))).length + 1;
      if (i > start &&
          (i - start == batchSize || bytes + size > maxBatchBytes)) {
        yield (start, i);
        start = i;
        bytes = 0;
      }
      bytes += size;
    }
    if (values.length > start) yield (start, values.length);
  }

  /// Sends the range `[start, end)` with [call]. When the server refuses
  /// it, cuts it in two and sends each half, until each refused item is
  /// alone. It never reads an item number from the text of the error.
  Future<List<T>> _sendOrSplit<T>(
    int start,
    int end,
    List<int> refused,
    Future<List<T>> Function(int start, int end) call,
  ) async {
    try {
      return await _call(() => call(start, end), end - start);
    } on SinkRefusedBatch {
      if (end - start == 1) {
        refused.add(start);
        return const [];
      }
      final middle = start + (end - start) ~/ 2;
      return [
        ...await _sendOrSplit(start, middle, refused, call),
        ...await _sendOrSplit(middle, end, refused, call),
      ];
    }
  }

  /// One call of [length] items, with the waits and the tries.
  Future<List<T>> _call<T>(Future<List<T>> Function() call, int length) async {
    var limited = 0;
    var unavailable = 0;
    while (true) {
      if (_stopped()) throw const ImportInterrupted();
      await _pace();
      _calls++;
      try {
        final answers = await call();
        if (answers.length != length) {
          throw ImportSendException(
            SinkFailed(
              'the server answered for ${answers.length} items, and the call '
              'had $length',
            ),
          );
        }
        return answers;
      } on SinkRateLimited catch (error) {
        if (++limited >= rateLimitTries ||
            limited + unavailable >= rateLimitTries) {
          throw ImportSendException(error, tries: limited);
        }
        _retries++;
        await _delay(backoff(limited - 1, _random));
      } on SinkUnavailable catch (error) {
        if (++unavailable >= unavailableTries ||
            limited + unavailable >= rateLimitTries) {
          throw ImportSendException(error, tries: unavailable);
        }
        _retries++;
        await _delay(backoff(unavailable - 1, _random));
      } on SinkRefusedBatch {
        rethrow;
      } on SinkException catch (error) {
        // A refused token, the link limit, or an answer that is not
        // valid: a new try cannot help.
        throw ImportSendException(error);
      }
    }
  }

  Future<void> _pace() async {
    final last = _lastCall;
    if (last != null && _calls >= burst) {
      final since = _clock().difference(last);
      if (since < gap) await _delay(gap - since);
    }
    _lastCall = _clock();
  }
}
