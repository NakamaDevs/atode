import 'dart:convert';
import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show LinkToData, ServerpodSyncBackend;
import 'package:atode_core/atode_core.dart';

import 'goodlinks_cli.dart' show ImportInterrupted;
import 'import_sink.dart';

/// What the server did with the links of one page.
final class SendResult {
  const SendResult({
    required this.created,
    required this.alreadyStored,
    required this.refused,
  });

  static const none = SendResult(created: 0, alreadyStored: 0, refused: []);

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

  /// Sends [links] in order. Throws [ImportSendException] when the import
  /// must stop, and [ImportInterrupted] in place of a new call after a
  /// stop.
  Future<SendResult> send(List<Link> links) async {
    var created = 0;
    var alreadyStored = 0;
    final refused = <int>[];
    for (final (start, end) in _batches(links)) {
      final flags = await _sendOrSplit(links, start, end, refused);
      for (final flag in flags) {
        flag ? created++ : alreadyStored++;
      }
    }
    return SendResult(
      created: created,
      alreadyStored: alreadyStored,
      refused: refused,
    );
  }

  /// The ranges of [links] that fit in one call each.
  Iterable<(int, int)> _batches(List<Link> links) sync* {
    var start = 0;
    var bytes = 0;
    for (var i = 0; i < links.length; i++) {
      final size = utf8.encode(jsonEncode(links[i].toData())).length + 1;
      if (i > start &&
          (i - start == batchSize || bytes + size > maxBatchBytes)) {
        yield (start, i);
        start = i;
        bytes = 0;
      }
      bytes += size;
    }
    if (links.length > start) yield (start, links.length);
  }

  /// Sends `links[start..end)`. When the server refuses the batch, cuts it
  /// in two and sends each half, until each refused link is alone. It
  /// never reads a link number from the text of the error.
  Future<List<bool>> _sendOrSplit(
    List<Link> links,
    int start,
    int end,
    List<int> refused,
  ) async {
    try {
      return await _call(links.sublist(start, end));
    } on SinkRefusedBatch {
      if (end - start == 1) {
        refused.add(start);
        return const [];
      }
      final middle = start + (end - start) ~/ 2;
      return [
        ...await _sendOrSplit(links, start, middle, refused),
        ...await _sendOrSplit(links, middle, end, refused),
      ];
    }
  }

  /// One batch, with the waits and the tries.
  Future<List<bool>> _call(List<Link> batch) async {
    var limited = 0;
    var unavailable = 0;
    while (true) {
      if (_stopped()) throw const ImportInterrupted();
      await _pace();
      _calls++;
      try {
        final flags = await _sink.saveBatch(batch);
        if (flags.length != batch.length) {
          throw ImportSendException(
            SinkFailed(
              'the server answered for ${flags.length} links, and the call '
              'had ${batch.length}',
            ),
          );
        }
        _created += flags.where((flag) => flag).length;
        return flags;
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
