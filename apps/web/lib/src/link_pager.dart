import 'dart:async';
import 'dart:math';

import 'package:atode_client/atode_client.dart';

/// Reads the links after [cursor], at most [limit], newest first.
typedef ReadLinks = Future<({List<LinkData> links, String? next})> Function(
  String? cursor,
  int limit,
);

/// The place of a link in the list: newest first, then its key.
typedef _End = ({DateTime savedAt, String key});

int _compare(LinkData link, _End end) {
  final byTime = end.savedAt.compareTo(link.savedAt);
  return byTime != 0 ? byTime : link.normalizedUrl.compareTo(end.key);
}

/// One page that the server gave: where it starts, its last link, and its
/// number of links.
final class _Page {
  _Page(this.cursor, this.end, this.count);

  final String? cursor;
  final _End end;
  int count;
}

/// The links of the main list, by page (GH-108 Decisions 21 to 24).
///
/// It keeps the cursor of each page, and the links of at most [maxPages]
/// pages. A page that comes back on the screen loads again.
final class LinkPager {
  LinkPager(this._read, {this.pageSize = 100, this.maxPages = 10});

  final ReadLinks _read;
  final int pageSize;
  final int maxPages;

  final _pages = <_Page>[];
  final _loaded = <int, List<LinkData>>{};
  final _busy = <int>{};

  /// The cursor of the page after the last one, or null at the end.
  String? _next;

  /// Whether the server has links after the known pages.
  bool get hasMore => _next != null;

  /// The links of the known pages.
  int get length => _pages.fold(0, (sum, page) => sum + page.count);

  /// The links in memory, in list order.
  List<LinkData> get loaded => [
    for (final page in _loaded.keys.toList()..sort()) ..._loaded[page]!,
  ];

  /// Reads the first page. The earlier pages go when it is there.
  Future<void> start() async {
    final first = await _read(null, pageSize);
    _pages.clear();
    _loaded.clear();
    _add(null, first.links, first.next);
  }

  /// Shows [links] as the full list, for a server with no pages.
  void fix(List<LinkData> links) {
    _pages.clear();
    _loaded.clear();
    _add(null, links, null);
  }

  void clear() => fix(const []);

  void _add(String? cursor, List<LinkData> links, String? next) {
    if (links.isNotEmpty) {
      final last = links.last;
      _pages.add(
        _Page(cursor, (
          savedAt: last.savedAt,
          key: last.normalizedUrl,
        ), links.length),
      );
      _loaded[_pages.length - 1] = links;
    }
    _next = next;
  }

  /// The page of the row [index], and the index of its first row.
  (int, int) _pageOf(int index) {
    var start = 0;
    for (var page = 0; page < _pages.length; page++) {
      final end = start + _pages[page].count;
      if (index < end) return (page, start);
      start = end;
    }
    return (_pages.length, start);
  }

  /// The link of the row [index], or null while its page loads.
  LinkData? operator [](int index) {
    final (page, start) = _pageOf(index);
    final links = _loaded[page];
    return links == null || index - start >= links.length
        ? null
        : links[index - start];
  }

  /// Loads the pages of the rows [first] to [last], and the next page when
  /// [last] is less than [ahead] rows before the end. Returns how many rows
  /// came or went above [first], or null when nothing loaded.
  Future<int?> need(int first, int last, {int ahead = 100}) async {
    if (_pages.isEmpty) return null;
    final from = _pageOf(max(0, first)).$1;
    final to = min(_pageOf(last).$1, _pages.length - 1);
    int? moved;
    for (var page = from; page <= to; page++) {
      if (_loaded.containsKey(page) || !_busy.add(page)) continue;
      try {
        final change = await _reload(page);
        // Only the first of these pages starts above the row [first].
        if (change != null) moved = (moved ?? 0) + (page == from ? change : 0);
      } finally {
        _busy.remove(page);
      }
    }
    if (hasMore && last + ahead >= length && _busy.add(-1)) {
      try {
        final cursor = _next;
        final page = await _read(cursor, pageSize);
        if (cursor == _next) {
          _add(cursor, page.links, page.next);
          moved ??= 0;
        }
      } finally {
        _busy.remove(-1);
      }
    }
    if (moved != null) _drop((from + to) ~/ 2);
    return moved;
  }

  /// Reads the known page [index] again, from its cursor to its last link.
  /// New links at the top make the first page longer, and a deleted link
  /// makes its page shorter: no link shows two times, and none is missing.
  Future<int?> _reload(int index) async {
    final page = _pages[index];
    final links = <LinkData>[];
    var cursor = page.cursor;
    while (true) {
      final part = await _read(cursor, pageSize);
      if (index >= _pages.length || !identical(_pages[index], page)) {
        return null;
      }
      final inside = [
        for (final link in part.links)
          if (_compare(link, page.end) <= 0) link,
      ];
      links.addAll(inside);
      cursor = part.next;
      if (inside.length < part.links.length ||
          cursor == null ||
          (links.isNotEmpty && _compare(links.last, page.end) == 0)) {
        break;
      }
    }
    final change = links.length - page.count;
    page.count = links.length;
    _loaded[index] = links;
    return change;
  }

  void _drop(int middle) {
    while (_loaded.length > maxPages) {
      _loaded.remove(
        _loaded.keys.reduce(
          (a, b) => (a - middle).abs() >= (b - middle).abs() ? a : b,
        ),
      );
    }
  }

  /// The cursors and the sizes of the pages, with no title (GH108-AC13).
  Map<String, Object?> toJson() => {
    'pages': [
      for (final page in _pages)
        [
          page.cursor,
          page.end.savedAt.toUtc().toIso8601String(),
          page.end.key,
          page.count,
        ],
    ],
    'next': _next,
  };

  /// Takes the pages of [json]. Returns false, and changes nothing, when
  /// it is not valid.
  bool restore(Object? json) {
    if (json case {'pages': final List<Object?> pages, 'next': final next}
        when next is String?) {
      final read = <_Page>[];
      for (final page in pages) {
        if (page
            case [
              final String? cursor,
              final String savedAt,
              final String key,
              final int count,
            ]
            when count >= 0 && (cursor == null) == read.isEmpty) {
          final at = DateTime.tryParse(savedAt);
          if (at == null) return false;
          read.add(_Page(cursor, (savedAt: at, key: key), count));
        } else {
          return false;
        }
      }
      if (read.isEmpty) return false;
      _pages
        ..clear()
        ..addAll(read);
      _loaded.clear();
      _next = next;
      return true;
    }
    return false;
  }
}

/// The rows of [count] that the page must hold, for a list whose first
/// row starts [top] pixels above the top of a viewport of [height] pixels.
/// It has [margin] pixels on each side, in steps of 10 rows (GH-108
/// Decision 21).
({int first, int end}) windowOf({
  required double top,
  required double height,
  required double row,
  required int count,
  double margin = 1000,
}) {
  const step = 10;
  if (row <= 0) return (first: 0, end: min(count, 50));
  final first = (top - margin) / row ~/ step * step;
  final end = ((top + height + margin) / row / step).ceil() * step;
  final from = first.clamp(0, max(0, count - 1)) ~/ step * step;
  return (first: from, end: end.clamp(min(from + step, count), count));
}
