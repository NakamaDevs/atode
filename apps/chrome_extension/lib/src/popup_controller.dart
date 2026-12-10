import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';

/// A tab the popup can save: the toolbar tab it was opened for.
typedef ToolbarTab = ({int id, String url, String title});

/// What the popup needs from Chrome. The extension implements it with
/// `chrome.*`; tests use a fake.
abstract interface class PopupBackend {
  /// The tab the toolbar popup was opened for, or null when the popup runs
  /// as a page in a tab.
  Future<ToolbarTab?> toolbarTab();

  /// The stored links that are not archived, newest first.
  Future<List<Link>> recentLinks();

  /// Sends [message] to the worker and returns its reply.
  Future<Map<String, Object?>> send(Map<String, Object?> message);

  /// Opens [url] in a new tab.
  Future<void> openTab(String url);

  /// Asks the worker to sync, and ends when the sync ends.
  Future<void> sync();

  /// What to show about sync.
  Future<SyncView> syncView();
}

/// One row of the popup list.
final class LinkRow {
  LinkRow(Link link)
    : url = link.url,
      normalizedUrl = link.normalizedUrl,
      label = link.title.isEmpty ? link.url : link.title,
      host = Uri.parse(link.url).host,
      isRead = link.isRead;

  final String url;
  final String normalizedUrl;
  final String label;
  final String host;
  final bool isRead;
}

/// What the popup shows.
final class PopupState {
  const PopupState({
    this.rows = const [],
    this.notice,
    this.loading = true,
    this.syncStatus,
    this.syncOff = false,
  });

  final List<LinkRow> rows;

  /// The sync status line (M5-AC7), or null when it cannot be read.
  final String? syncStatus;

  /// True when no server is set, so the popup links to the options page.
  final bool syncOff;

  /// A one-line message: the save result or an error.
  final String? notice;
  final bool loading;
}

/// The popup's behavior, without any rendering.
final class PopupController {
  PopupController(this.backend);

  final PopupBackend backend;
  PopupState state = const PopupState();

  /// Called after every change of [state].
  void Function()? onChange;

  static const _notices = {
    'created': 'Saved.',
    'duplicate': 'Already saved.',
    'refused': "This page can't be saved.",
    'failed': 'Could not save this page.',
  };

  /// Saves the toolbar tab when there is one, loads the list, then syncs
  /// and loads the list again, with any pulled links.
  Future<void> start() async {
    String? notice;
    try {
      final tab = await backend.toolbarTab();
      if (tab != null) {
        final reply = await backend.send({
          'type': 'save',
          'tab': {'id': tab.id, 'url': tab.url, 'title': tab.title},
        });
        notice = _notices[reply['outcome']] ?? _errorText(reply);
      }
    } on Object {
      notice = _noAnswer;
    }
    await _reload(notice);
    try {
      await backend.sync();
    } on Object {
      // The sync state says what went wrong.
    }
    await _reload(notice);
  }

  Future<void> open(LinkRow row) => backend.openTab(row.url);

  Future<void> toggleRead(LinkRow row) =>
      _change(row.isRead ? 'markUnread' : 'markRead', row);

  Future<void> archive(LinkRow row) => _change('archive', row);

  Future<void> delete(LinkRow row) => _change('delete', row);

  Future<void> _change(String type, LinkRow row) async {
    String? notice;
    try {
      final reply = await backend.send({
        'type': type,
        'normalizedUrl': row.normalizedUrl,
      });
      if (reply.containsKey('error')) notice = _errorText(reply);
    } on Object {
      notice = _noAnswer;
    }
    await _reload(notice);
  }

  /// Loads the list and shows [notice]. Never throws: an error shows as the
  /// notice, so the popup always leaves "Loading…".
  Future<void> _reload(String? notice) async {
    SyncView? view;
    try {
      view = await backend.syncView();
    } on Object {
      view = null;
    }
    final syncStatus = view == null ? null : syncStatusText(view);
    final syncOff = view != null && !view.on;
    try {
      final links = await backend.recentLinks();
      state = PopupState(
        rows: List.unmodifiable(links.map(LinkRow.new)),
        notice: notice,
        loading: false,
        syncStatus: syncStatus,
        syncOff: syncOff,
      );
    } on Object {
      state = PopupState(
        notice: _unreadable,
        loading: false,
        syncStatus: syncStatus,
        syncOff: syncOff,
      );
    }
    onChange?.call();
  }

  /// The status line for [view], with the time in local time.
  static String syncStatusText(SyncView view) {
    if (!view.on) return 'Sync is off.';
    String two(int n) => n.toString().padLeft(2, '0');
    final retryAt = view.retryAt?.toLocal();
    if (retryAt != null) {
      return 'Sync waits: too many requests. '
          'Next try at ${two(retryAt.hour)}:${two(retryAt.minute)}.';
    }
    if (view.error != null) return 'Sync failed: ${view.error}.';
    final at = view.syncedAt?.toLocal();
    if (at == null) return 'Not synced yet.';
    final synced = 'Synced at ${two(at.hour)}:${two(at.minute)}.';
    // Changes that the server refused and the sync dropped (GH38-AC13).
    final unsynced = view.unsynced;
    if (unsynced == 0) return synced;
    return '$synced $unsynced ${unsynced == 1 ? 'link' : 'links'} '
        'could not sync.';
  }

  static const _noAnswer = 'The extension did not answer.';
  static const _unreadable = 'Could not read the saved links.';

  static String _errorText(Map<String, Object?> reply) =>
      '${reply['error'] ?? _noAnswer}';
}
