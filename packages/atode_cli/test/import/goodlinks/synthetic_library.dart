import 'dart:convert';
import 'dart:math';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';

/// A synthetic GoodLinks library. Every URL is under `example.com`,
/// `example.org`, or `example.net`, and every title is "Synthetic link
/// 000123". No value comes from a real library.
final class SyntheticLibrary {
  SyntheticLibrary(
    this.links, {
    this.highlights = const [],
    this.fractional = false,
    Map<String, String>? articles,
  }) : articles = articles ?? {};

  /// The cached article text of each link, by ID, as
  /// `link content <id> --format markdown --auto-download false` gives it
  /// (GH-41 step 3).
  /// A link with no entry has no cached text.
  final Map<String, String> articles;

  /// How many of the next `link content` requests fail with "Unable to
  /// reach the GoodLinks API".
  int articleFailNext = 0;

  /// The links whose `link content` request always fails after a wait, as
  /// one link of the owner's library did (GH41-AC49).
  final stuckArticles = <String>{};

  /// Whether each link has a hidden fraction of a second, as in GoodLinks
  /// 4.1: `addedAt` shows whole seconds, but `--added-after` and
  /// `--added-before` compare the full time (found on the owner's library,
  /// 2026-12-15).
  final bool fractional;

  /// The full time of [link]: its shown second plus a stable fraction.
  DateTime trueTime(GoodLinksLink link) => fractional
      ? link.addedAt.add(Duration(milliseconds: 1 + _n(link.id) * 37 % 999))
      : link.addedAt;

  /// Makes [count] links, oldest first, one minute apart from 2012-01-01.
  ///
  /// Each entry of [sameSecond] is the size of a group of links that share
  /// one saved time. [notHttp], [read], [starred], and [tagged] say how
  /// many links have a URL that is not http, a read time, a star, or
  /// tags; they are spread over the library. [marker] goes into each URL,
  /// title, and tag, so a test can search output for it.
  factory SyntheticLibrary.generate({
    required int count,
    List<int> sameSecond = const [],
    int notHttp = 0,
    int read = 0,
    int starred = 0,
    int tagged = 0,
    int duplicates = 0,
    int highlights = 0,
    int articles = 0,
    int largeArticles = 0,
    String marker = 'synthetic',
    bool fractional = false,
  }) {
    Set<int> spread(int n, int shift) => n == 0
        ? const {}
        : {for (var k = 0; k < n; k++) (shift + k * (count ~/ n)) % count};
    final notHttpAt = spread(notHttp, 3);
    final readAt = spread(read, 5);
    final starredAt = spread(starred, 7);
    final taggedAt = spread(tagged, 11);
    final duplicateAt = spread(duplicates, 13);

    // The groups start at even steps through the library.
    final groupOf = <int, int>{};
    for (var g = 0; g < sameSecond.length; g++) {
      final start = (g + 1) * count ~/ (sameSecond.length + 2);
      for (var i = start; i < start + sameSecond[g] && i < count; i++) {
        groupOf[i] = start;
      }
    }
    final base = DateTime.utc(2012);
    const hosts = ['example.com', 'example.org', 'example.net'];
    final links = <GoodLinksLink>[];
    for (var i = 0; i < count; i++) {
      final number = i.toString().padLeft(6, '0');
      final at = base.add(Duration(minutes: groupOf[i] ?? i));
      final host = hosts[i % hosts.length];
      final path = duplicateAt.contains(i) && i > 0
          // The same page as the link before, with another fragment.
          ? '$marker/${(i - 1).toString().padLeft(6, '0')}#again'
          : '$marker/$number';
      final dupHost = duplicateAt.contains(i) && i > 0
          ? hosts[(i - 1) % hosts.length]
          : host;
      links.add(
        GoodLinksLink(
          id: i.toRadixString(16).padLeft(32, '0'),
          url: notHttpAt.contains(i)
              ? 'ftp://$host/$path'
              : 'https://$dupHost/$path',
          addedAt: at,
          title: i % 7 == 3 ? null : 'Synthetic link $number $marker',
          tags: taggedAt.contains(i) ? ['$marker-tag', 'path/$marker'] : null,
          starred: starredAt.contains(i),
          readAt: readAt.contains(i) ? at.add(const Duration(days: 1)) : null,
        ),
      );
    }
    // Highlights go to every third link, a few on each, oldest first.
    final made = <Map<String, Object?>>[];
    for (var h = 0; h < highlights && count > 0; h++) {
      final link = links[(h * 3) % count];
      final id = 'h${h.toRadixString(16).padLeft(31, '0')}';
      made.add({
        'id': id,
        'deeplink': 'goodlinks://x-callback-url/highlight?id=$id',
        'linkID': link.id,
        'content': 'Synthetic highlight $h $marker',
        'markdownContent': '**Synthetic highlight $h $marker**',
        if (h.isEven) 'note': 'Synthetic note $h',
        'createdAt': goodLinksTime(
          link.addedAt.add(Duration(hours: 1, seconds: h)),
        ),
      });
    }
    // Articles go to a spread of links; the first [largeArticles] of them
    // have 1 MiB and 1 byte of text.
    final texts = <String, String>{};
    for (final (k, i) in spread(articles, 17).indexed) {
      final link = links[i];
      texts[link.id] = k < largeArticles
          ? 'x' * (1024 * 1024 + 1)
          : '# Synthetic article $i $marker\n\n'
                'Synthetic-article-text with "quotes", é, and a list:\n\n'
                '- one\n- two\n';
    }
    return SyntheticLibrary(
      links,
      highlights: made,
      fractional: fractional,
      articles: texts,
    );
  }

  /// The highlights, oldest first, as `highlight search` gives them.
  final List<Map<String, Object?>> highlights;

  /// The links, oldest first.
  final List<GoodLinksLink> links;

  /// For how many of the next requests the links that share one saved
  /// time come in another order, as GoodLinks can give them.
  int unstableNext = 0;

  /// Shown seconds whose links a request with `--added-after` and no
  /// `--added-before` leaves out when its time is less than one minute
  /// before them. GoodLinks 4.1.2 did this to 6,456 of 148,481 links of
  /// the owner's library; the same request with `--added-before` gave
  /// them all (GH41-AC50, 2026-12-19).
  final afterOnlyHides = <DateTime>{};

  /// How many of the next requests fail.
  int failNext = 0;

  /// The argument lists of the requests.
  final requests = <List<String>>[];

  final _random = Random(39);

  /// A stable number for an ID, for the spread of the extra fields.
  static int _n(String id) => id.codeUnits.fold(0, (a, b) => a + b);

  static Map<String, Object?> _json(GoodLinksLink link) => {
    'id': link.id,
    // Fields that Atode has no column for, and one that GoodLinks may add
    // later: the import keeps them all (GH41-AC21).
    if (_n(link.id) % 2 == 0) 'summary': 'Synthetic summary ${link.id}',
    if (_n(link.id) % 3 == 0) 'author': 'Synthetic Author',
    if (_n(link.id) % 5 != 4) 'wordCount': 100 + _n(link.id),
    if (_n(link.id) % 11 == 0) 'futureField': {'kept': true},
    'deeplink': 'goodlinks://x-callback-url/open?id=${link.id}',
    'url': link.url,
    // GoodLinks leaves a null field out.
    if (link.title != null) 'title': link.title,
    if (link.tags != null) 'tags': link.tags,
    'starred': link.starred,
    'highlighted': false,
    'addedAt': goodLinksTime(link.addedAt),
    'modifiedAt': goodLinksTime(link.addedAt),
    if (link.readAt != null) 'readAt': goodLinksTime(link.readAt!),
  };

  /// Answers one command line as the `goodlinks` CLI of GoodLinks 4.1.2
  /// does: `link search` with `--sort oldest-saved`, `--limit` from 1 to
  /// 1,000, `--offset`, and a strict `--added-after` and `--added-before`.
  /// Any other subcommand is an error, and so is any other option.
  /// The `link search` requests, in order: a run also reads highlights.
  List<List<String>> get linkRequests => [
    for (final request in requests)
      if (request.first == 'link' && request[1] == 'search') request,
  ];

  /// The `link content` requests, in order (GH-41 step 3).
  List<List<String>> get contentRequests => [
    for (final request in requests)
      if (request.first == 'link' && request[1] == 'content') request,
  ];

  GoodLinksOutput answer(List<String> arguments) {
    requests.add(arguments);
    if (arguments.length >= 2 &&
        arguments[0] == 'highlight' &&
        arguments[1] == 'search') {
      return _highlightSearch(arguments);
    }
    if (arguments.length >= 2 &&
        arguments[0] == 'link' &&
        arguments[1] == 'content') {
      return _content(arguments);
    }
    if (arguments.length < 2 ||
        arguments[0] != 'link' ||
        arguments[1] != 'search') {
      return const GoodLinksOutput(
        64,
        '',
        'Error: the fake allows only "link search" and "highlight search".',
      );
    }
    if (failNext > 0) {
      failNext--;
      return const GoodLinksOutput(
        1,
        '',
        'Error: Unable to reach the GoodLinks API. Make sure GoodLinks for '
            'macOS is running and API access is turned on in Settings → API.',
      );
    }
    var limit = 20;
    var offset = 0;
    DateTime? after;
    DateTime? before;
    String? sort;
    for (var i = 2; i < arguments.length; i += 2) {
      final value = i + 1 < arguments.length ? arguments[i + 1] : null;
      if (value == null) {
        return const GoodLinksOutput(64, '', 'Error: Missing value.');
      }
      switch (arguments[i]) {
        case '--limit':
          limit = int.parse(value);
        case '--offset':
          offset = int.parse(value);
        case '--sort':
          sort = value;
        case '--added-after':
          after = DateTime.parse(value);
        case '--added-before':
          before = DateTime.parse(value);
        default:
          return const GoodLinksOutput(64, '', 'Error: Unknown option.');
      }
    }
    if (sort != 'oldest-saved' || limit < 1 || limit > 1000) {
      return const GoodLinksOutput(64, '', 'Error: Invalid value.');
    }
    bool hidden(GoodLinksLink link) =>
        after != null &&
        before == null &&
        afterOnlyHides.contains(link.addedAt) &&
        link.addedAt.difference(after).inSeconds < 60;
    var matches = [
      for (final link in links)
        if ((after == null || trueTime(link).isAfter(after)) &&
            (before == null || trueTime(link).isBefore(before)) &&
            !hidden(link))
          link,
    ];
    if (fractional) {
      // Oldest first by the full time; the sort is stable.
      final order = {for (var i = 0; i < links.length; i++) links[i]: i};
      matches.sort((a, b) {
        final byTime = trueTime(a).compareTo(trueTime(b));
        return byTime != 0 ? byTime : order[a]!.compareTo(order[b]!);
      });
    }
    if (unstableNext > 0) {
      unstableNext--;
      matches = _shuffleEqualTimes(matches);
    }
    final page = matches.skip(offset).take(limit).toList();
    return GoodLinksOutput(
      0,
      jsonEncode({
        'data': [for (final link in page) _json(link)],
        'hasMore': offset + page.length < matches.length,
      }),
      '',
    );
  }

  /// `highlight search` with `--sort oldest`, `--limit`, and `--offset`.
  GoodLinksOutput _highlightSearch(List<String> arguments) {
    if (failNext > 0) {
      failNext--;
      return const GoodLinksOutput(
        1,
        '',
        'Error: Unable to reach the GoodLinks API.',
      );
    }
    var limit = 20;
    var offset = 0;
    String? sort;
    for (var i = 2; i + 1 < arguments.length; i += 2) {
      switch (arguments[i]) {
        case '--limit':
          limit = int.parse(arguments[i + 1]);
        case '--offset':
          offset = int.parse(arguments[i + 1]);
        case '--sort':
          sort = arguments[i + 1];
        default:
          return const GoodLinksOutput(64, '', 'Error: Unknown option.');
      }
    }
    if (arguments.length.isOdd ||
        sort != 'oldest' ||
        limit < 1 ||
        limit > 1000) {
      return const GoodLinksOutput(64, '', 'Error: Invalid value.');
    }
    final page = highlights.skip(offset).take(limit).toList();
    return GoodLinksOutput(
      0,
      jsonEncode({
        'data': page,
        'hasMore': offset + page.length < highlights.length,
      }),
      '',
    );
  }

  List<GoodLinksLink> _shuffleEqualTimes(List<GoodLinksLink> sorted) {
    final result = <GoodLinksLink>[];
    var start = 0;
    while (start < sorted.length) {
      var end = start + 1;
      while (end < sorted.length &&
          sorted[end].addedAt == sorted[start].addedAt) {
        end++;
      }
      result.addAll(sorted.sublist(start, end)..shuffle(_random));
      start = end;
    }
    return result;
  }

  /// Answers `link content <id> --format markdown --auto-download false`
  /// as GoodLinks 4.1 does. Any other option is an error: the import must
  /// never let GoodLinks download (GH-41 Decision 14).
  GoodLinksOutput _content(List<String> arguments) {
    if (arguments.length != 7 ||
        arguments[3] != '--format' ||
        arguments[4] != 'markdown' ||
        arguments[5] != '--auto-download' ||
        arguments[6] != 'false') {
      return const GoodLinksOutput(
        64,
        '',
        'Error: the fake allows only "link content <id> --format markdown '
            '--auto-download false".',
      );
    }
    if (stuckArticles.contains(arguments[2]) || articleFailNext > 0) {
      if (!stuckArticles.contains(arguments[2])) articleFailNext--;
      return const GoodLinksOutput(
        1,
        '',
        'Error: Unable to reach the GoodLinks API. Make sure GoodLinks for '
            'macOS is running and API access is turned on in Settings → API.',
      );
    }
    final text = articles[arguments[2]];
    if (text == null) return const GoodLinksOutput(1, '', 'Error: Not Found\n');
    return GoodLinksOutput(0, text, '');
  }

  /// A process runner on this library.
  Future<GoodLinksOutput> run(List<String> arguments, Duration timeout) async =>
      answer(arguments);
}
