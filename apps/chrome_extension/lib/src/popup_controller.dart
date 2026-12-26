import 'package:atode_sync/atode_sync.dart';

import 'link_service.dart';

/// The tab that "Save this page" saves: the toolbar tab of the popup.
typedef ToolbarTab = ({int id, String url, String title});

/// Who uses the extension. The [name] is null for a pasted token: the
/// extension does not know the account then.
typedef PopupAccount = ({bool signedIn, String? name});

/// What the popup needs from Chrome. The extension implements it with
/// `chrome.*`; tests use a fake.
abstract interface class PopupBackend {
  /// The tab the toolbar popup was opened for, or null when the popup runs
  /// as a page in a tab.
  Future<ToolbarTab?> toolbarTab();

  /// Sends [message] to the worker and returns its reply.
  Future<Map<String, Object?>> send(Map<String, Object?> message);

  /// The window of the popup.
  Future<int> windowId();

  /// The sign-in that the extension holds. It asks no server.
  Future<PopupAccount> account();

  /// Opens the options page.
  Future<void> openOptions();

  /// Opens [url] in a new tab.
  Future<void> openTab(String url);
}

/// One row of the popup list.
final class LinkRow {
  LinkRow(this.linkState, {this.waiting = false})
    : url = linkState.link.url,
      label = linkState.link.title.isEmpty
          ? linkState.link.url
          : linkState.link.title,
      host = Uri.parse(linkState.link.url).host,
      isRead = linkState.link.isRead;

  /// The state of the link, which an action sends back to the worker.
  final LinkState linkState;

  /// True for a save that waits in the outbox. It has no actions.
  final bool waiting;

  final String url;
  final String label;
  final String host;
  final bool isRead;
}

/// The views of the popup. Settings is the options page (GH-134).
enum PopupPage {
  links('Saved links'),
  sessions('Sessions');

  const PopupPage(this.label);

  final String label;
}

/// What the popup shows.
final class PopupState {
  const PopupState({
    this.rows = const [],
    this.notice,
    this.loading = true,
    this.status,
    this.syncOff = false,
    this.hasMore = false,
    this.query = '',
    this.count,
  });

  /// The saves that wait, then the links of the server.
  final List<LinkRow> rows;

  /// The status line (GH-77 decision 34), or null when there is nothing to
  /// say.
  final String? status;

  /// True when no server is set, so the popup links to the options page.
  final bool syncOff;

  /// A one-line message: the save result or an error.
  final String? notice;
  final bool loading;

  /// True when the server has a page after the rows (GH77-AC35).
  final bool hasMore;

  /// The search that the rows answer, or empty for the newest links.
  final String query;

  /// The number of links, or null when the list is not complete (GH-134).
  final int? count;
}

/// The popup's behavior, without any rendering. Each list comes from the
/// worker, which asks the server (GH77-AC35).
final class PopupController {
  PopupController(this.backend);

  final PopupBackend backend;
  PopupState state = const PopupState();

  /// The view that shows. The popup always opens with Saved links.
  var page = PopupPage.links;

  /// Called after every change of [state].
  void Function()? onChange;

  /// Called after a sign-out, to remove the data of the account from the
  /// other parts of the popup.
  void Function()? onSignedOut;

  /// The sign-in for the header, or null until the worker answers
  /// (GH110-AC11).
  PopupAccount? account;

  /// True while a sign-out waits for the worker.
  var signingOut = false;

  /// The account line of the header, or null until the worker answers.
  String? get accountText => switch (account) {
    null => null,
    (signedIn: false, name: _) => 'Not signed in',
    (signedIn: true, :final name) => name ?? 'Signed in with an API token',
  };

  String? _cursor;

  /// The number of list requests, so an old answer cannot replace a newer
  /// list (GH101-AC5).
  var _requests = 0;

  /// The search of the last list request, which can still wait for its
  /// answer.
  var _query = '';

  static const _notices = {
    'created': 'Saved.',
    'duplicate': 'Already saved.',
    'queued': 'Saved. It waits for the server.',
    'refused': "This page can't be saved.",
    'failed': 'Could not save this page.',
  };

  /// True when the popup has a tab that "Save this page" can save
  /// (GH101-AC4).
  var canSave = false;

  /// True while a save waits for the worker.
  var saving = false;

  /// Shows the account and the list. It saves nothing (GH101-AC1).
  Future<void> start() =>
      Future.wait([_readAccount(), _readTab(), _load(null)]);

  Future<void> _readTab() async {
    try {
      canSave = await backend.toolbarTab() != null;
    } on Object {
      // The popup has no page to save. The list shows a worker error.
    }
    onChange?.call();
  }

  /// Saves the toolbar tab, and then loads the same list again
  /// (GH101-AC2).
  Future<void> savePage() async {
    if (saving) return;
    saving = true;
    onChange?.call();
    String? notice;
    try {
      // Read again: the title of a page can come after the popup opened.
      final tab = await backend.toolbarTab();
      if (tab == null) return;
      final reply = await backend.send({
        'type': 'save',
        'tab': {'id': tab.id, 'url': tab.url, 'title': tab.title},
      });
      final error = reply['error'];
      final text = _notices[reply['outcome']] ?? _noAnswer;
      notice = error is! String
          ? text
          : reply['outcome'] == 'queued'
          ? '$text $error'
          : error;
    } on Object {
      notice = _noAnswer;
    } finally {
      saving = false;
      onChange?.call();
    }
    await _load(notice, query: state.query);
  }

  /// Shows the view [next] (GH134-AC1).
  void show(PopupPage next) {
    page = next;
    onChange?.call();
  }

  /// Shows the links that match [query], or the newest links when it has
  /// no word (GH77-AC36). The result is in Saved links (GH134-AC2).
  Future<void> search(String query) {
    show(PopupPage.links);
    return _load(null, query: query.trim());
  }

  /// The text of the search field changed. An empty field shows the newest
  /// links again, and any other text waits for [search] (GH-103).
  Future<void> typed(String text) async {
    if (text.trim().isEmpty && _query.isNotEmpty) await _load(null);
  }

  /// Reads the first page of the same list again, after a change that the
  /// popup did not make itself (GH-109).
  Future<void> refresh() => _load(state.notice, query: state.query);

  /// Adds the next page to the rows (GH77-AC35).
  Future<void> more() async {
    final cursor = _cursor;
    if (cursor == null) return;
    await _load(state.notice, query: state.query, cursor: cursor);
  }

  Future<void> options() => backend.openOptions();

  /// Signs this browser out (GH110-AC11). The worker removes the sign-in,
  /// and then ends the device session on the server.
  Future<void> signOut() async {
    if (signingOut) return;
    signingOut = true;
    onChange?.call();
    String? notice;
    try {
      final reply = await backend.send({'type': 'clearSettings'});
      if (reply['ok'] == true) {
        page = PopupPage.links;
        onSignedOut?.call();
      } else {
        notice = _errorText(reply);
      }
    } on Object {
      notice = _noAnswer;
    }
    signingOut = false;
    await _readAccount();
    await _load(notice);
  }

  Future<void> _readAccount() async {
    try {
      account = await backend.account();
    } on Object {
      // The header stays as it is. The list shows the error.
    }
    onChange?.call();
  }

  Future<void> open(LinkRow row) => backend.openTab(row.url);

  Future<void> toggleRead(LinkRow row) =>
      _change(row.isRead ? 'markUnread' : 'markRead', row);

  Future<void> archive(LinkRow row) => _change('archive', row);

  Future<void> _change(String type, LinkRow row) async {
    String? notice;
    try {
      final reply = await backend.send({
        'type': type,
        'state': stateToJson(row.linkState),
      });
      if (reply.containsKey('error')) notice = _errorText(reply);
    } on Object {
      notice = _noAnswer;
    }
    await _load(notice, query: state.query);
  }

  /// Loads one page and shows [notice]. Never throws: an error shows as
  /// the notice, so the popup always leaves "Loading…".
  Future<void> _load(
    String? notice, {
    String query = '',
    String? cursor,
  }) async {
    final request = ++_requests;
    _query = query;
    try {
      final reply = await backend.send({
        'type': query.isEmpty ? 'list' : 'search',
        if (query.isNotEmpty) 'query': query,
        'cursor': ?cursor,
      });
      if (request != _requests) return;
      List<LinkState> states(String key) => [
        if (reply[key] case final List<Object?> items)
          for (final item in items) ?stateFromJson(item),
      ];
      final error = reply['error'];
      final waiting = states('waiting');
      final fromCache = reply['fromCache'] == true;
      final on = reply['on'] != false;
      final next = reply['cursor'];
      _cursor = next is String ? next : null;
      final rows = [
        if (cursor != null)
          ...state.rows
        else
          for (final one in waiting) LinkRow(one, waiting: true),
        for (final one in states('states')) LinkRow(one),
      ];
      state = PopupState(
        rows: List.unmodifiable(rows),
        count: _cursor == null && !fromCache && error == null
            ? rows.length
            : null,
        notice: notice ?? (error is String ? error : null),
        loading: false,
        status: _status(on: on, waiting: waiting.length, fromCache: fromCache),
        syncOff: !on,
        hasMore: _cursor != null,
        query: query,
      );
    } on Object {
      if (request != _requests) return;
      _cursor = null;
      state = PopupState(
        rows: cursor == null ? const [] : state.rows,
        notice: notice ?? _noAnswer,
        loading: false,
        query: query,
      );
    }
    onChange?.call();
  }

  /// The status line (GH-77 decision 34).
  static String? _status({
    required bool on,
    required int waiting,
    required bool fromCache,
  }) {
    final parts = [
      if (!on) 'Sync is off.',
      if (fromCache)
        'The server did not answer. These are the last links shown.',
      if (waiting == 1) '1 save waits for the server.',
      if (waiting > 1) '$waiting saves wait for the server.',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  static const _noAnswer = 'The extension did not answer.';

  static String _errorText(Map<String, Object?> reply) =>
      '${reply['error'] ?? _noAnswer}';
}
