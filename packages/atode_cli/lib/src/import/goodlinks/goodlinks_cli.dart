import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One link as the `goodlinks` CLI gives it. Only the fields that the
/// import uses are read; a field that GoodLinks leaves out is null.
final class GoodLinksLink {
  const GoodLinksLink({
    required this.id,
    required this.url,
    required this.addedAt,
    this.title,
    this.tags,
    this.starred = false,
    this.readAt,
  });

  final String id;
  final String url;

  /// The time of the save in GoodLinks, in UTC, with a resolution of one
  /// second.
  final DateTime addedAt;
  final String? title;
  final List<String>? tags;
  final bool starred;
  final DateTime? readAt;
}

/// One answer of `goodlinks link search`.
final class GoodLinksPage {
  const GoodLinksPage(this.links, {required this.hasMore});

  final List<GoodLinksLink> links;
  final bool hasMore;
}

/// One `goodlinks link search` request. The links come oldest first.
final class GoodLinksQuery {
  const GoodLinksQuery({
    required this.limit,
    this.addedAfter,
    this.addedBefore,
    this.offset,
  });

  final int limit;

  /// Only links added after this time. GoodLinks does not include the
  /// time itself.
  final DateTime? addedAfter;

  /// Only links added before this time. GoodLinks does not include the
  /// time itself.
  final DateTime? addedBefore;
  final int? offset;

  /// The arguments of the process. The subcommand is always `link search`:
  /// the import never starts a command that changes GoodLinks (GH39-AC1).
  List<String> get arguments => [
    'link',
    'search',
    '--sort',
    'oldest-saved',
    if (addedAfter != null) ...['--added-after', goodLinksTime(addedAfter!)],
    if (addedBefore != null) ...['--added-before', goodLinksTime(addedBefore!)],
    '--limit',
    '$limit',
    if (offset != null) ...['--offset', '$offset'],
  ];
}

/// [time] as GoodLinks takes it: ISO 8601 in UTC with seconds.
String goodLinksTime(DateTime time) {
  final utc = time.toUtc();
  String pad(int value, [int width = 2]) =>
      value.toString().padLeft(width, '0');
  return '${pad(utc.year, 4)}-${pad(utc.month)}-${pad(utc.day)}'
      'T${pad(utc.hour)}:${pad(utc.minute)}:${pad(utc.second)}Z';
}

/// What one `goodlinks` process gave.
final class GoodLinksOutput {
  const GoodLinksOutput(this.exitCode, this.stdout, this.stderr);

  final int exitCode;
  final String stdout;
  final String stderr;
}

/// Starts `goodlinks` with [arguments] as a list, with no shell, and
/// returns its output. It stops the process and throws [TimeoutException]
/// when the process does not end in [timeout]. Tests pass a fake.
typedef RunGoodLinks = Future<GoodLinksOutput> Function(
  List<String> arguments,
  Duration timeout,
);

/// Reads the JSON of one `goodlinks link search` answer (GH39-AC6).
///
/// Throws [FormatException] when [output] is not that JSON, or when a link
/// has no `id`, `url`, or `addedAt`. The message never holds a value from
/// the library.
GoodLinksPage parseGoodLinksPage(String output) {
  final Object? document;
  try {
    document = jsonDecode(output);
  } on FormatException {
    throw const FormatException('The output of goodlinks is not JSON.');
  }
  if (document is! Map<String, Object?>) {
    throw const FormatException('The output of goodlinks is not an object.');
  }
  final data = document['data'];
  final hasMore = document['hasMore'];
  if (data is! List<Object?> || hasMore is! bool) {
    throw const FormatException(
      'The output of goodlinks has no "data" list or no "hasMore" value.',
    );
  }
  DateTime? time(Object? value, String field, {required bool required}) {
    if (value == null && !required) return null;
    final parsed = value is String ? DateTime.tryParse(value) : null;
    if (parsed == null) {
      throw FormatException('A link of goodlinks has no valid "$field".');
    }
    return parsed.toUtc();
  }

  final links = <GoodLinksLink>[];
  for (final item in data) {
    if (item is! Map<String, Object?>) {
      throw const FormatException('A link of goodlinks is not an object.');
    }
    final id = item['id'];
    final url = item['url'];
    if (id is! String || id.isEmpty || url is! String) {
      throw const FormatException('A link of goodlinks has no "id" or "url".');
    }
    final title = item['title'];
    final tags = item['tags'];
    links.add(
      GoodLinksLink(
        id: id,
        url: url,
        addedAt: time(item['addedAt'], 'addedAt', required: true)!,
        title: title is String ? title : null,
        tags: tags is List<Object?> ? tags.whereType<String>().toList() : null,
        starred: item['starred'] == true,
        readAt: time(item['readAt'], 'readAt', required: false),
      ),
    );
  }
  return GoodLinksPage(links, hasMore: hasMore);
}

/// A `goodlinks` request failed on every try (GH39-AC11).
final class GoodLinksException implements Exception {
  const GoodLinksException(
    this.reason, {
    required this.tries,
    required this.firstRequest,
  });

  /// Why the last try failed. It holds no value from the library.
  final String reason;
  final int tries;

  /// Whether no request of this run got an answer before this one.
  final bool firstRequest;

  @override
  String toString() => 'GoodLinksException';
}

/// The import was told to stop (GH39-AC33).
final class ImportInterrupted implements Exception {
  const ImportInterrupted();

  @override
  String toString() => 'ImportInterrupted';
}

/// Asks the `goodlinks` CLI for pages of links, and tries a failed request
/// again after a pause (GH39-AC10).
final class GoodLinksCli {
  GoodLinksCli(
    this._run, {
    this.tries = 10,
    this.pause = const Duration(seconds: 15),
    this.timeout = const Duration(seconds: 120),
    Future<void> Function(Duration wait)? delay,
    bool Function()? stopped,
  }) : _delay = delay ?? Future<void>.delayed,
       _stopped = stopped ?? _never {
    RangeError.checkValueInInterval(tries, 1, 1000, 'tries');
  }

  final RunGoodLinks _run;

  /// How many times one request is sent before the import stops.
  final int tries;

  /// The wait between two tries of one request.
  final Duration pause;

  /// How long one request can take.
  final Duration timeout;

  final Future<void> Function(Duration wait) _delay;
  final bool Function() _stopped;

  /// How many requests got an answer.
  int get answered => _answered;
  var _answered = 0;

  /// How many tries failed and were sent again.
  int get retried => _retried;
  var _retried = 0;

  static bool _never() => false;

  /// Sends [query]. Throws [GoodLinksException] after [tries] failed
  /// tries, and [ImportInterrupted] in place of a new try after a stop.
  Future<GoodLinksPage> search(GoodLinksQuery query) async {
    final arguments = query.arguments;
    var reason = '';
    for (var attempt = 1; ; attempt++) {
      if (_stopped()) throw const ImportInterrupted();
      try {
        final output = await _run(arguments, timeout);
        if (output.exitCode == 0) {
          final page = parseGoodLinksPage(output.stdout);
          _answered++;
          return page;
        }
        reason = _lastLine(output.stderr, output.exitCode);
      } on TimeoutException {
        reason = 'goodlinks gave no answer in ${timeout.inSeconds} seconds';
      } on FormatException catch (error) {
        reason = error.message;
      } on ProcessException {
        reason = 'goodlinks did not start';
      }
      // Ctrl-C at a terminal also ends the goodlinks process. That is a
      // stop, not a failure of GoodLinks.
      if (_stopped()) throw const ImportInterrupted();
      if (attempt >= tries) {
        throw GoodLinksException(
          reason,
          tries: attempt,
          firstRequest: _answered == 0,
        );
      }
      _retried++;
      await _delay(pause);
    }
  }

  /// The last line of the error output, when it is plain text with no
  /// address in it. GoodLinks writes its own messages there, but a later
  /// version could write a link, and no link goes to the output of the
  /// import (GH39-AC39).
  static String _lastLine(String stderr, int exitCode) {
    final lines = stderr
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    final fallback = 'goodlinks ended with exit code $exitCode';
    if (lines.isEmpty) return fallback;
    final line = lines.last;
    final safe =
        line.length <= 200 &&
        !line.contains('://') &&
        !RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(line);
    return safe ? line : fallback;
  }
}

/// The path of the `goodlinks` CLI (GH39-AC2): [override], or the one in
/// the GoodLinks app, or the first `goodlinks` on `PATH`. Null when there
/// is none.
String? findGoodLinks({
  required Map<String, String> environment,
  required bool Function(String path) exists,
  String? override,
}) {
  if (override != null) return exists(override) ? override : null;
  if (exists(goodLinksAppCli)) return goodLinksAppCli;
  for (final folder in (environment['PATH'] ?? '').split(':')) {
    if (folder.isEmpty) continue;
    final path = '$folder/goodlinks';
    if (exists(path)) return path;
  }
  return null;
}

/// Where GoodLinks for macOS 4.1 keeps its CLI.
const goodLinksAppCli =
    '/Applications/GoodLinks.app/Contents/MacOS/CLI/goodlinks';
