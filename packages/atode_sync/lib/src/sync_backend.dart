import 'package:atode_core/atode_core.dart';

/// One page of links that a [SyncBackend] returns from [SyncBackend.pull].
final class SyncPage {
  SyncPage({
    required Iterable<Link> links,
    required this.cursor,
    required this.hasMore,
  }) : links = List.unmodifiable(links);

  /// The links that changed since the cursor of the request. It cannot be
  /// changed.
  final List<Link> links;

  /// The cursor to pass to the next [SyncBackend.pull]. Keep it to resume
  /// later, also when [hasMore] is false.
  final String cursor;

  /// Whether more pages follow at once.
  final bool hasMore;
}

/// Sends links to a server and reads the links that changed there.
///
/// There is no implementation yet. Deletes and conflicts come in M5.
abstract interface class SyncBackend {
  /// Sends [links] to the server.
  Future<void> push(Iterable<Link> links);

  /// Returns the links that changed since [cursor]. A null cursor starts at
  /// the beginning.
  Future<SyncPage> pull(String? cursor);
}

/// The result of [pullAll]: the links, and the cursor to resume from.
final class PullResult {
  PullResult({required Iterable<Link> links, required this.cursor})
    : links = List.unmodifiable(links);

  /// Each changed link once, by normalized url. It cannot be changed.
  final List<Link> links;

  /// The last cursor that [SyncBackend.pull] returned.
  final String? cursor;
}

/// Pulls pages from [backend] from [since] until no more pages follow.
///
/// A link that comes in more than one page is kept once, as the later page
/// has it. A last page may return the cursor it got: that is a pull with
/// nothing new. Throws [StateError] when a page says more follow but returns
/// a cursor the loop already saw, so a faulty backend cannot loop forever.
Future<PullResult> pullAll(SyncBackend backend, {String? since}) async {
  final links = <String, Link>{};
  final seen = <String?>{since};
  String? cursor = since;
  while (true) {
    final page = await backend.pull(cursor);
    for (final link in page.links) {
      links[link.normalizedUrl] = link;
    }
    if (page.hasMore && !seen.add(page.cursor)) {
      throw StateError(
        'The backend says more pages follow, but it returned cursor '
        '${page.cursor} again.',
      );
    }
    cursor = page.cursor;
    if (!page.hasMore) return PullResult(links: links.values, cursor: cursor);
  }
}
