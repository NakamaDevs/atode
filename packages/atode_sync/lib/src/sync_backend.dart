import 'package:atode_core/atode_core.dart';

import 'link_state.dart';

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

/// One page of link states that [SyncBackend.pullChanges] returns (M11).
final class StatePage {
  StatePage({
    required Iterable<LinkState> states,
    required this.cursor,
    required this.hasMore,
  }) : states = List.unmodifiable(states);

  /// The states that changed since the cursor of the request, tombstones
  /// included. It cannot be changed.
  final List<LinkState> states;

  /// The cursor to pass to the next [SyncBackend.pullChanges]. Keep it to
  /// resume later, also when [hasMore] is false.
  final String cursor;

  /// Whether more pages follow at once.
  final bool hasMore;
}

/// Sends links to a server and reads the links that changed there.
abstract interface class SyncBackend {
  /// Sends new [links] to the server.
  Future<void> push(Iterable<Link> links);

  /// Returns the live links that changed since [cursor]. A null cursor
  /// starts at the beginning.
  Future<SyncPage> pull(String? cursor);

  /// Sends [states] to the server to merge, and returns the merged state of
  /// each, in order (M11).
  Future<List<LinkState>> pushStates(Iterable<LinkState> states);

  /// Returns the states that changed since [cursor], tombstones included
  /// (M11). A null cursor starts at the beginning.
  Future<StatePage> pullChanges(String? cursor);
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

/// The result of [pullAllChanges]: the states, and the cursor to resume
/// from (M11).
final class StatePullResult {
  StatePullResult({required Iterable<LinkState> states, required this.cursor})
    : states = List.unmodifiable(states);

  /// Each changed state once, by key. It cannot be changed.
  final List<LinkState> states;

  /// The last cursor that [SyncBackend.pullChanges] returned.
  final String? cursor;
}

/// Pulls change pages from [backend] from [since] until no more follow
/// (M11-AC14).
///
/// A state that comes in more than one page is kept once, as the later page
/// has it. Throws [StateError] when a page says more follow but returns a
/// cursor the loop already saw, as [pullAll] does.
Future<StatePullResult> pullAllChanges(
  SyncBackend backend, {
  String? since,
}) async {
  final states = <String, LinkState>{};
  final seen = <String?>{since};
  String? cursor = since;
  while (true) {
    final page = await backend.pullChanges(cursor);
    for (final state in page.states) {
      states.remove(state.key);
      states[state.key] = state;
    }
    if (page.hasMore && !seen.add(page.cursor)) {
      throw StateError(
        'The backend says more pages follow, but it returned cursor '
        '${page.cursor} again.',
      );
    }
    cursor = page.cursor;
    if (!page.hasMore) {
      return StatePullResult(states: states.values, cursor: cursor);
    }
  }
}
