import 'package:atode_core/atode_core.dart';

import 'link_match.dart';

/// The views of the link list that a [PagedLinkStore] gives (GH-108).
enum LinkView {
  /// The links that are not archived.
  live,

  /// The links that are not archived and not read.
  unread,

  /// The links that are not archived and read.
  read,

  /// The archived links.
  archived,

  /// Every link.
  all,

  /// The links that are not read, archived or not.
  allUnread;

  /// Whether a link with this state is in the view.
  bool has({required bool isRead, required bool isArchived}) => switch (this) {
    live => !isArchived,
    unread => !isArchived && !isRead,
    read => !isArchived && isRead,
    archived => isArchived,
    all => true,
    allUnread => !isRead,
  };
}

/// A place in the list order: newest `savedAt` first, then the normalized
/// url.
typedef LinkPlace = ({DateTime savedAt, String normalizedUrl});

/// One view of the library at one time. It does not change when the store
/// does (GH108-AC3).
abstract interface class LinkSnapshot {
  /// The number of links in the view.
  int get length;

  /// The links from [start], at most [count], in list order. A link that
  /// the store no longer has is null.
  Future<List<Link?>> read(int start, int count);

  /// The index of the link at [place], or of the next link in the order
  /// when it is not there (GH108-AC11). It is [length] after the last one.
  Future<int> indexOf(LinkPlace place);

  /// The links of this view that [match] accepts, in the same order
  /// (GH-95).
  Future<LinkSnapshot> matching(LinkMatch match);
}

/// A store that gives a view of the library by page.
abstract interface class PagedLinkStore {
  Future<LinkSnapshot> snapshot(LinkView view);
}

/// A [LinkSnapshot] of links in memory, in list order.
final class MemoryLinkSnapshot implements LinkSnapshot {
  MemoryLinkSnapshot(Iterable<Link> links) : _links = List.unmodifiable(links);

  final List<Link> _links;

  @override
  int get length => _links.length;

  @override
  Future<List<Link?>> read(int start, int count) async =>
      _links.skip(start).take(count).toList();

  @override
  Future<LinkSnapshot> matching(LinkMatch match) async =>
      MemoryLinkSnapshot(_links.where(match.has));

  @override
  Future<int> indexOf(LinkPlace place) async {
    var low = 0;
    var high = _links.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      final link = _links[middle];
      final byTime = place.savedAt.compareTo(link.savedAt);
      final order = byTime != 0
          ? byTime
          : link.normalizedUrl.compareTo(place.normalizedUrl);
      if (order < 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }
}
