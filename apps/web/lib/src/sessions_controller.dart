import 'package:atode_client/atode_client.dart';

import 'account_api.dart';
import 'app_controller.dart';
import 'search.dart';

/// The start of the tag of a session (GH-109 decision 1).
const sessionPrefix = 'session:';

/// The most sessions that the page lists: the server limit.
const shownSessions = 500;

String _tabs(int count) =>
    count == 1 ? '1 tab' : '${groupedNumber(count)} tabs';

/// A session as the page shows it.
class SessionRow {
  SessionRow(LinkSession session)
    : tag = session.tag,
      name = session.tag.substring(sessionPrefix.length),
      links = session.links,
      countText = _tabs(session.links),
      saved = timeText(session.savedAt);

  final String tag;
  final String name;
  final int links;
  final String countText;

  /// The time of the newest link.
  final String saved;
}

/// The Sessions page of the web app (GH-109 part 2): the saved sessions,
/// and the links of one of them.
final class SessionsController {
  SessionsController(
    this._api, {
    required this._run,
    required this._notify,
    required this._changed,
    required this._visit,
    required this._returnToLinks,
    required this._invalidateLinks,
    required this._go,
  });

  final AccountApi _api;

  /// Runs a call with the busy state and the notices of the app.
  final Future<void> Function(Future<void> Function() body) _run;
  final void Function(String notice) _notify;
  final void Function() _changed;

  /// User choices add history. A correction to the current group replaces it.
  final Future<void> Function(String address) _visit;
  final void Function() _returnToLinks;
  final void Function() _invalidateLinks;
  final void Function(String path)? _go;

  static const fragment = '#sessions';

  /// True while the page shows in place of the saved links.
  bool open = false;

  /// The sessions, newest first.
  List<SessionRow> rows = const [];

  /// The session whose links show, or null for the list.
  SessionRow? current;

  /// The links of [current].
  List<LinkRow> links = const [];

  /// Whether the server has another page of [links].
  bool more = false;
  String? _cursor;

  /// The tag of the session whose name the person edits.
  String? renaming;

  /// The tag whose removal waits for a confirmation on the page.
  String? removing;

  /// Shows the page for the query part [search] of the address: the
  /// session of its `tag`, or the list. Call it in a `run`.
  Future<void> load(String search) async {
    open = true;
    final tag = WebSearch.parse(search).search.tags
        .where((tag) => tag.startsWith(sessionPrefix))
        .firstOrNull;
    await (tag == null ? _loadList() : _loadSession(tag));
  }

  Future<void> openList() => _visit('/$fragment');

  Future<void> openSession(String tag) => _visit(address(tag));

  /// Adds the next page of the links of [current].
  Future<void> showMore() async {
    final tag = current?.tag;
    if (tag == null || !more) return;
    await _run(() => _readLinks(tag, cursor: _cursor));
  }

  /// Reads the list again when the person comes back to the page. An edit
  /// and an open session do not change.
  Future<void> refresh() async {
    if (!open || current != null || renaming != null || removing != null) {
      return;
    }
    await _run(_loadList);
  }

  void startRename(String tag) {
    renaming = tag;
    removing = null;
    _changed();
  }

  /// Gives the session of [startRename] the name [name].
  Future<void> rename(String name) async {
    final tag = renaming;
    if (tag == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return _notify('Enter a name for the session.');
    if ('$sessionPrefix$trimmed' == tag) return cancel();
    await _run(() async {
      await _api.renameSession(tag, trimmed);
      _invalidateLinks();
      renaming = null;
      if (current == null) return _loadList();
      final next = '$sessionPrefix$trimmed';
      _go?.call(address(next));
      await _loadSession(next);
    });
  }

  void askRemove(String tag) {
    removing = tag;
    renaming = null;
    _changed();
  }

  /// Removes the tag of the confirmed question. The links stay.
  Future<void> confirmRemove() async {
    final tag = removing;
    if (tag == null) return;
    removing = null;
    await _run(() async {
      final count = await _api.removeSession(tag);
      _invalidateLinks();
      _go?.call('/$fragment');
      await _loadList();
      _notify(
        'Removed the session "${tag.substring(sessionPrefix.length)}". '
        '${count == 1 ? 'Its link stays' : 'Its ${groupedNumber(count)} links stay'} '
        'in Atode.',
      );
    });
  }

  /// Drops the rename or the removal that waits.
  void cancel() {
    renaming = null;
    removing = null;
    _changed();
  }

  /// Goes back to the saved links.
  void close() => _returnToLinks();

  /// Forgets the page, as after a sign-out.
  void reset() {
    open = false;
    rows = const [];
    _showList();
  }

  void _showList() {
    current = null;
    links = const [];
    more = false;
    _cursor = null;
    renaming = null;
    removing = null;
  }

  Future<void> _loadList() async {
    rows = [
      for (final session in await _api.listSessions(shownSessions))
        SessionRow(session),
    ];
    _showList();
  }

  Future<void> _loadSession(String tag) async {
    await _loadList();
    final row = rows.where((row) => row.tag == tag).firstOrNull;
    if (row == null) {
      _go?.call('/$fragment');
      _notify(
        'The session "${tag.substring(sessionPrefix.length)}" has no links.',
      );
      return;
    }
    await _readLinks(tag);
    current = row;
  }

  Future<void> _readLinks(String tag, {String? cursor}) async {
    final page = await _api.findLinks(
      LinkQuery(tags: [tag]),
      searchPageSize,
      cursor: cursor,
    );
    links = [
      if (cursor != null) ...links,
      for (final state in page.states) LinkRow(state.link),
    ];
    _cursor = page.cursor;
    more = page.cursor != null;
  }

  /// The extension and the website use the same encoded address.
  static String address(String tag) =>
      '${WebSearch(tags: [tag]).address('/')}$fragment';
}
