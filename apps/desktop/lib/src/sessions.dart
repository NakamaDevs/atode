import 'dart:async';

import 'package:atode_cli/atode_cli.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart' show LinkWindow;
import 'package:flutter/foundation.dart';

/// The Sessions view (GH-126): the sessions of the local copy, and the
/// links of the open one.
///
/// It reads the local copy only while a view is open, because the search
/// for the tags reads every link file.
final class DesktopSessions extends ChangeNotifier {
  DesktopSessions(this._service, {required this._changed});

  final AtodeService _service;

  /// Starts the sync of a change, and reads the lists again.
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

  /// Reads the open view again, for example after a sync.
  Future<void> refresh() async {
    final read = ++_reads;
    final tag = this.tag;
    if (tag != null) {
      final links = await _service.sessionLinks(tag);
      if (read != _reads) return;
      final another = _shown != tag;
      _shown = tag;
      await window.show(links, another: another);
    } else if (_listOpen) {
      final found = await _service.sessions();
      if (read != _reads) return;
      rows = found;
      notifyListeners();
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
    return (await _service.store.tagged(tag, view: LinkView.live)).length;
  }

  Future<void> archiveAll() async {
    final tag = this.tag;
    if (tag == null) return;
    await _service.archiveSession(tag);
    await _changed();
  }

  /// Gives the open session the name [name]. Returns null, or a message for
  /// the person when nothing changed.
  Future<String?> rename(String name) async {
    final tag = this.tag;
    if (tag == null) return null;
    try {
      await _service.renameSession(tag, name);
    } on FormatException catch (error) {
      return error.message;
    } on SessionExistsException {
      return 'A session with this name exists.';
    }
    // The same links with a new name, so the list keeps its place.
    this.tag = _shown = sessionTagFor(name);
    await _changed();
    return null;
  }

  /// Removes the tag of the open session. The links stay.
  Future<void> remove() async {
    final tag = this.tag;
    if (tag == null) return;
    await _service.removeSession(tag);
    await _changed();
  }
}
