import 'dart:async';
import 'dart:math';

import 'package:atode_core/atode_core.dart';

import 'paged_link_store.dart';
import 'storage_area.dart';

/// Where a list is: the first visible link, and how many pixels of it are
/// above the top edge (GH-108 Decision 18).
final class ListAnchor {
  const ListAnchor(this.place, this.pixel);

  /// The anchor of [json], or null when it is not one.
  static ListAnchor? fromJson(Object? json) {
    if (json case {
      'savedAt': final String savedAt,
      'link': final String link,
      'pixel': final num pixel,
    }) {
      final at = DateTime.tryParse(savedAt);
      if (at != null && pixel.isFinite) {
        return ListAnchor((
          savedAt: at.toUtc(),
          normalizedUrl: link,
        ), pixel.toDouble());
      }
    }
    return null;
  }

  final LinkPlace place;
  final double pixel;

  Map<String, Object?> toJson() => {
    'savedAt': place.savedAt.toUtc().toIso8601String(),
    'link': place.normalizedUrl,
    'pixel': pixel,
  };
}

/// The anchor of each list of this device. It is never synced (GH-108
/// Decision 19).
final class ListAnchorStore {
  ListAnchorStore(this.area);

  static const storageKey = 'atode.list-anchors.v1';

  final StorageArea area;

  Future<Map<String, Object?>> _all() async {
    try {
      if (await area.get(storageKey) case final Map<String, Object?> all) {
        return all;
      }
    } on FormatException {
      // A damaged file means only that a list starts at its top.
    }
    return const {};
  }

  Future<ListAnchor?> read(String list) async =>
      ListAnchor.fromJson((await _all())[list]);

  /// Stores [anchor] for [list]. Null is the top of the list.
  Future<void> write(String list, ListAnchor? anchor) async {
    final all = {...await _all()}..remove(list);
    if (anchor != null) all[list] = anchor.toJson();
    await area.set(storageKey, all);
  }
}

/// The links of a [LinkSnapshot] near the screen (GH-108 Decisions 14 to
/// 16). It keeps at most [maxPages] pages in memory, and loads the pages
/// next to the visible rows before they show.
final class LinkWindow {
  LinkWindow({required this.onChange, this.pageSize = 100, this.maxPages = 10});

  /// Runs when rows loaded, and when [show] changed the list.
  final void Function() onChange;
  final int pageSize;
  final int maxPages;

  LinkSnapshot _snapshot = MemoryLinkSnapshot(const []);
  var _pages = <int, List<Link?>>{};
  final _loading = <int>{};
  var _shows = 0;
  var _first = 0;
  var _last = 0;
  var _pixel = 0.0;
  var _scrolling = false;
  Completer<void>? _idle;

  LinkSnapshot get snapshot => _snapshot;

  int get length => _snapshot.length;

  /// The place where the list must go. The list goes there when the number
  /// changes.
  ({int number, int index, double pixel}) get move => _move;
  var _move = (number: 0, index: 0, pixel: 0.0);

  /// The links in memory, in list order.
  List<Link> get loaded => [
    for (final page in _pages.keys.toList()..sort())
      for (final link in _pages[page]!) ?link,
  ];

  /// Whether every link of the list is in memory.
  bool get hasAll => _pages.length * pageSize >= length;

  /// The normalized URL of each link of the list. With every link in
  /// memory it reads nothing.
  Future<Set<String>> keys() async {
    if (hasAll) return {for (final link in loaded) link.normalizedUrl};
    final snapshot = _snapshot;
    final found = <String>{};
    for (var start = 0; start < snapshot.length; start += 500) {
      for (final link in await snapshot.read(start, 500)) {
        if (link != null) found.add(link.normalizedUrl);
      }
      // Lets the window draw between the parts.
      await Future<void>.delayed(Duration.zero);
    }
    return found;
  }

  /// The link at [index], or null while its page loads.
  Link? operator [](int index) {
    final page = _pages[index ~/ pageSize];
    if (page == null) {
      unawaited(_load(index ~/ pageSize));
      return null;
    }
    final at = index % pageSize;
    return at < page.length ? page[at] : null;
  }

  /// The index of the link with [key] when it is in memory, else null.
  int? loadedIndexOf(String key) {
    for (final MapEntry(key: page, value: links) in _pages.entries) {
      final at = links.indexWhere((link) => link?.normalizedUrl == key);
      if (at >= 0) return page * pageSize + at;
    }
    return null;
  }

  /// The list shows the rows [first] to [last], and [pixel] pixels of the
  /// first one are above the top edge.
  void visible(int first, int last, double pixel) {
    _first = first;
    _last = last;
    _pixel = pixel;
    for (final page in _pagesAt(first, last, length)) {
      if (!_pages.containsKey(page)) unawaited(_load(page));
    }
  }

  /// Whether the person scrolls now. [show] waits for the end, so the rows
  /// do not jump under the finger.
  bool get scrolling => _scrolling;
  set scrolling(bool value) {
    _scrolling = value;
    if (!value) {
      _idle?.complete();
      _idle = null;
    }
  }

  /// The anchor of the list now, or null at its top.
  Future<ListAnchor?> anchor() async {
    if (_atTop || length == 0) return null;
    final link = this[_first] ?? (await _snapshot.read(_first, 1)).firstOrNull;
    if (link == null) return null;
    return ListAnchor((
      savedAt: link.savedAt,
      normalizedUrl: link.normalizedUrl,
    ), _pixel);
  }

  bool get _atTop => _first == 0 && _pixel <= 0;

  /// Shows [next]. The first visible link stays at its pixel, and the top
  /// stays the top (GH108-AC9). With [another], the list is not the same
  /// one: it goes to [at], or to the top.
  ///
  /// The rows near the screen load before the change, so the list does not
  /// flicker. Returns false when a later call replaced this one.
  Future<bool> show(
    LinkSnapshot next, {
    bool another = false,
    ListAnchor? at,
  }) async {
    final show = ++_shows;
    while (true) {
      if (!another && _scrolling) await (_idle ??= Completer<void>()).future;
      if (show != _shows) return false;
      final first = _first;
      final pixel = _pixel;
      final rows = max(0, _last - first);
      final target = another ? at : await anchor();
      var index = target == null ? 0 : await next.indexOf(target.place);
      if (index >= next.length) index = max(0, next.length - 1);
      final pages = <int, List<Link?>>{
        for (final page in _pagesAt(index, index + rows, next.length))
          page: await next.read(page * pageSize, pageSize),
      };
      if (show != _shows) return false;
      // The person scrolled during the reads: find the place again.
      if (!another && (_scrolling || _first != first || _pixel != pixel)) {
        continue;
      }
      _snapshot = next;
      _pages = pages;
      _loading.clear();
      _first = index;
      _last = index + rows;
      _pixel = target?.pixel ?? 0;
      _move = (number: _move.number + 1, index: index, pixel: _pixel);
      onChange();
      return true;
    }
  }

  /// The pages of the rows [first] to [last], and one on each side, for a
  /// list of [length] rows.
  Iterable<int> _pagesAt(int first, int last, int length) sync* {
    if (length == 0) return;
    final end = (length - 1) ~/ pageSize;
    final from = max(0, first ~/ pageSize - 1);
    final to = min(end, last ~/ pageSize + 1);
    for (var page = from; page <= to; page++) {
      yield page;
    }
  }

  Future<void> _load(int page) async {
    if (!_loading.add(page)) return;
    final snapshot = _snapshot;
    final List<Link?> links;
    try {
      links = await snapshot.read(page * pageSize, pageSize);
    } on Object {
      // The row stays empty. The next build of it tries again.
      if (identical(snapshot, _snapshot)) _loading.remove(page);
      return;
    }
    if (!identical(snapshot, _snapshot)) return;
    _loading.remove(page);
    _pages[page] = links;
    final middle = (_first + _last) ~/ 2 ~/ pageSize;
    while (_pages.length > maxPages) {
      _pages.remove(
        _pages.keys.reduce(
          (a, b) => (a - middle).abs() >= (b - middle).abs() ? a : b,
        ),
      );
    }
    // A fast scroll can leave the page before it loaded.
    if (_pages.containsKey(page)) onChange();
  }
}
