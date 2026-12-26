import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:flutter/foundation.dart';

/// Changes the links of some keys with one write, and starts a sync.
typedef ChangeLinks = Future<int> Function(
  Iterable<String> keys,
  Link Function(Link link, DateTime at) change,
);

/// The Sessions view (GH-126): the sessions of the local copy, and the
/// links of the open one.
///
/// It reads the local copy only while a view is open, because the search
/// for the tags reads every link file.
final class MobileSessions extends ChangeNotifier {
  MobileSessions(
    this._store, {
    required this._changeLinks,
    required this._changed,
  });

  final KeyedLinkStore _store;
  final ChangeLinks _changeLinks;

  /// Reads the lists again after a change.
  final Future<void> Function() _changed;

  /// The sessions, newest first, or null before the first read.
  List<SavedSession>? rows;

  /// The tag of the open session, or null.
  String? tag;

  /// The links of [tag], newest first, archived links too. Only the links
  /// near the screen are in memory.
  late final window = LinkWindow(onChange: notifyListeners);

  /// The session that [window] shows.
  String? _shown;

  /// Whether [window] has the links of [tag].
  bool get ready => tag != null && _shown == tag;

  bool _listOpen = false;
  var _reads = 0;

  Future<void> openList() {
    _listOpen = true;
    return refresh();
  }

  void closeList() => _listOpen = false;

  Future<void> open(String tag) {
    this.tag = tag;
    _shown = null;
    return refresh();
  }

  /// Closes the session. The list below it can be old, so it is read again.
  void close() {
    tag = null;
    _shown = null;
    unawaited(refresh());
  }

  /// Reads the open view again, for example after a sync. A read that fails
  /// keeps what the screen shows.
  Future<void> refresh() async {
    final read = ++_reads;
    final tag = this.tag;
    try {
      if (tag != null) {
        final links = await _store.tagged(tag);
        if (read != _reads) return;
        final another = _shown != tag;
        _shown = tag;
        await window.show(links, another: another);
      } else if (_listOpen) {
        final found = await _store.sessions();
        if (read != _reads) return;
        rows = found;
        notifyListeners();
      }
    } on Object {
      // The next sync or the next open reads again.
    }
  }

  /// The URL of each link of the open session, in the order of the list.
  Future<List<String>> urls() async {
    final links = window.snapshot;
    return [
      for (final link in (await links.read(0, links.length)).nonNulls) link.url,
    ];
  }

  /// The number of links that [archiveAll] archives.
  Future<int> liveLinks() async {
    final tag = this.tag;
    if (tag == null) return 0;
    return (await _store.tagged(tag, view: LinkView.live)).length;
  }

  Future<void> archiveAll() => _change(
    (tag) =>
        (link, at) => link.isArchived ? link : link.archive(at),
  );

  /// Gives the open session the name [name]. Returns null, or a message for
  /// the person when nothing changed.
  Future<String?> rename(String name) async {
    final tag = this.tag;
    if (tag == null) return null;
    final String next;
    try {
      next = sessionTagFor(name);
    } on FormatException catch (error) {
      return error.message;
    }
    if (next == tag) return null;
    if ((await _store.tagged(next)).length > 0) {
      return 'A session with this name exists.';
    }
    await _change(
      (tag) =>
          (link, at) => replaceTag(link, tag, next),
      next: next,
    );
    return null;
  }

  /// Removes the tag of the open session. The links stay.
  Future<void> remove() => _change(
    (tag) =>
        (link, at) => replaceTag(link, tag, null),
  );

  /// Changes each link of the open session. With [next], the session has
  /// that tag after it.
  Future<void> _change(
    Link Function(Link link, DateTime at) Function(String tag) change, {
    String? next,
  }) async {
    final tag = this.tag;
    if (tag == null) return;
    final found = await _store.tagged(tag);
    final links = await found.read(0, found.length);
    await _changeLinks([
      for (final link in links.nonNulls) link.normalizedUrl,
    ], change(tag));
    // The same links with a new name, so the list keeps its place.
    if (next != null && this.tag == tag) this.tag = _shown = next;
    await _changed();
  }
}
