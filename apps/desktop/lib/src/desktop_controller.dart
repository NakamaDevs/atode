import 'dart:async';
import 'dart:math';
import 'dart:io' show Directory;

import 'package:atode_backup/atode_backup_io.dart';
import 'package:atode_cli/atode_cli.dart';
import 'package:atode_client/atode_client.dart'
    show BackupReportData, PostForm, revokeDevice;
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart'
    show
        LinkSnapshot,
        LinkView,
        LinkWindow,
        ListAnchorStore,
        MemoryLinkSnapshot,
        WordsMatch;
import 'package:flutter/foundation.dart';

import 'mcp_control.dart';
import 'navigation.dart';
import 'reader.dart';
import 'search.dart';
import 'sessions.dart';

export 'search.dart' show DesktopSearch, LinkFilter;
import 'backup.dart';
import 'sync_scheduler.dart';

/// The state of the restore view (GH-72).
final class RestoreView {
  RestoreView(this.backups);

  /// The backups in the backup place, newest first.
  final List<BackupSummary> backups;

  /// The path of the chosen backup folder.
  String? chosen;

  /// The plan of [chosen]. Null until it is read, and after a restore.
  RestorePlan? plan;

  /// Whether a read or a write runs.
  var working = false;

  /// The result of the last restore.
  String? result;

  /// Why the last step failed. Never holds a token.
  String? error;
}

/// The state of the app and every action of its screens.
///
/// The links and the queue are those of [service], the `desktop` profile of
/// `atode_cli`. A change goes to the local copy first, so it works with no
/// network (GH30-AC8), and [SyncScheduler] sends it (GH30-AC11).
final class DesktopController extends ChangeNotifier {
  DesktopController({
    required this.service,
    required this.browserSignIn,
    required this.tokenSignIn,
    required this.mcp,
    required this.post,
    required String defaultServerUrl,
    SyncScheduler Function(Future<void> Function() sync)? scheduler,
    DesktopBackup Function(
      Future<void> Function() sync,
      Future<void> Function(BackupReportData report) report,
    )?
    backup,
    Future<String?> Function(String prompt)? pickFolder,
    ArticleSource? articles,
    Random? random,
  }) : articles = articles ?? ServiceArticleSource(service),
       _random = random ?? Random.secure(),
       serverUrl = defaultServerUrl,
       _pickFolder = pickFolder ?? ((_) async => null) {
    _scheduler = (scheduler ?? (sync) => SyncScheduler(sync: sync))(syncNow);
    this.backup = backup?.call(_syncBeforeBackup, _reportBackup)
      ?..onChange = notifyListeners;
  }

  final AtodeService service;
  final SignIn Function() browserSignIn;
  final SignIn Function(String token) tokenSignIn;
  final McpControl mcp;

  /// Sends a form to the server, to end the device session at sign-out.
  final PostForm post;

  /// How long sign-out waits for the server.
  static const revokeTimeout = Duration(seconds: 10);
  late final SyncScheduler _scheduler;

  /// The scheduled backup (GH-71), or null on a system with no backup
  /// place.
  late final DesktopBackup? backup;

  /// Null until [load] knows.
  bool? signedIn;

  /// The server of the profile, or the default before a sign-in.
  String serverUrl;

  /// The search and the filters of the list (GH-97).
  DesktopSearch search = const DesktopSearch();

  /// The tab of the list.
  LinkFilter get filter => search.tab;

  /// The text of the search field.
  String get query => search.text;

  /// The links of [filter] that match [search], newest first. Only the
  /// links near the screen are in memory (GH-108).
  late final window = LinkWindow(onChange: notifyListeners);

  /// The links of [window] that are in memory.
  List<Link> get links => window.loaded;

  /// The links that the server found, or null when the list pages the local
  /// copy: a full tab, or a search with no server.
  List<Link>? _found;

  /// Whether the list is a full tab, with no search and no filter.
  var _isTab = true;

  /// The checked links that a search with no server hides.
  Set<String> _hidden = const {};

  /// The tab or the search that [window] shows.
  String? _shown;

  late final _anchors = ListAnchorStore(service.settings.area);

  /// The links of one `link.find` page (GH-97).
  static const findPageSize = 50;

  /// The cursor of the next `link.find` page, or null.
  String? _cursor;

  /// Whether "Show more" can read another page (GH97-AC16).
  bool get hasMore => _cursor != null;

  /// Why the list comes from the local copy for a search that needs the
  /// server, or null (GH97-AC17).
  String? searchNote;

  /// The Sessions view (GH-126).
  late final sessions = DesktopSessions(
    service,
    changed: () async {
      _scheduler.changed();
      await refresh();
    },
  );

  /// The normalized URLs that the server does not have yet.
  Set<String> unsynced = const {};

  /// The normalized URL of the link in the details pane.
  String? selected;

  /// The normalized URLs of the checked archived links (GH69-AC9).
  Set<String> checked = {};

  var busy = false;

  /// Whether a sync runs. The timers and the sync button can start one
  /// each; the sync lock of the service runs them one after the other.
  bool get syncing => _syncs > 0;
  var _syncs = 0;
  var _refreshes = 0;

  /// The last error for the person. Never holds a token.
  String? message;

  /// The result of the last sync, for the status line.
  String? syncStatus;

  bool mcpEnabled = true;
  McpStatus? mcpStatus;

  /// The link in the details pane, when it is in the list.
  Link? get selectedLink =>
      _selectedLink?.normalizedUrl == selected ? _selectedLink : null;
  Link? _selectedLink;

  /// The article text of a link (GH-73).
  final ArticleSource articles;

  /// Makes the ids of new highlights.
  final Random _random;

  /// The reading settings (GH73-AC7).
  ReaderSettings readerSettings = const ReaderSettings();

  /// The navigation of a wide window (GH135-AC4).
  WideLayout wideLayout = WideLayout.tabs;

  Future<void> setWideLayout(WideLayout layout) async {
    wideLayout = layout;
    notifyListeners();
    await WideLayoutStore(service.settings.area).write(layout);
  }

  /// The open reader, or null (GH73-AC6).
  ReaderContent? reader;

  /// Why the last write in the reader changed nothing, or null.
  String? readerError;

  /// The article text of the open reader, kept for its next content.
  String? _readerArticle;

  /// The result of the article call of the open reader, or null while the
  /// call runs (GH73-AC25).
  ArticleReadStatus? readerArticleStatus;

  /// The most article texts that the app keeps in memory (GH73-AC30).
  static const articleCacheSize = 20;

  /// The last article texts, by normalized URL, the oldest first.
  final _articleCache = <String, String>{};

  /// The number of the last article call. An answer of an older call is
  /// dropped (GH73-AC29).
  var _articleCall = 0;

  /// Opens the reader for the selected link at once, and then gets its
  /// article text (GH73-AC25).
  Future<void> openReader() async {
    final link = selectedLink;
    if (link == null) return;
    readerError = null;
    final key = link.normalizedUrl;
    final cached = _articleCache.remove(key);
    if (cached != null) {
      _articleCall++;
      _articleCache[key] = cached;
      _showArticle(link, ArticleRead(ArticleReadStatus.text, cached));
      return;
    }
    _showArticle(link, null);
    await _loadArticle(link);
  }

  /// Asks for the article text of the open reader again (GH73-AC28).
  Future<void> retryArticle() async {
    final open = reader;
    if (open == null) return;
    _showArticle(open.link, null);
    await _loadArticle(open.link);
  }

  Future<void> _loadArticle(Link link) async {
    final call = ++_articleCall;
    ArticleRead read;
    try {
      read = await articles.article(link);
    } on Object {
      read = const ArticleRead(ArticleReadStatus.failed);
    }
    final open = reader;
    if (call != _articleCall ||
        open == null ||
        open.link.normalizedUrl != link.normalizedUrl) {
      return;
    }
    final text = read.markdown;
    if (read.status == ArticleReadStatus.text && text != null) {
      _articleCache[link.normalizedUrl] = text;
      while (_articleCache.length > articleCacheSize) {
        _articleCache.remove(_articleCache.keys.first);
      }
    }
    _showArticle(open.link, read);
  }

  /// Shows [link] in the reader with the article [read], or with no text
  /// while [read] is null.
  void _showArticle(Link link, ArticleRead? read) {
    _readerArticle = read?.markdown;
    readerArticleStatus = read?.status;
    reader = ReaderContent.fromLink(link, article: _readerArticle);
    readerMatches = findMatches(reader!.segments, readerQuery);
    if (readerMatch >= readerMatches.length) readerMatch = 0;
    notifyListeners();
  }

  /// Saves [text] as the note of the open link, in the atode namespace
  /// (GH73-AC15). An empty text removes the note.
  Future<void> saveNote(String text) => _writeReader(
    (link) {
      final Map<String, Object?> value;
      try {
        value = withNote(atodeValueOf(link), text, at: DateTime.now().toUtc());
      } on NoteTooLong {
        return null;
      }
      return service.putAtodeAttributes(link.normalizedUrl, value);
    },
    refused: 'A note has at most 4,000 characters.',
    tooLarge: 'The note is too long for this link.',
  );

  /// Adds a highlight of [text], the selected article text, to the open
  /// link (GH73-AC22).
  Future<void> addHighlight(String text) => _writeReader(
    (link) {
      final Map<String, Object?> value;
      try {
        value = withHighlight(
          atodeValueOf(link),
          text,
          id: newHighlightId(_random),
          at: DateTime.now().toUtc(),
        );
      } on HighlightNotValid {
        return null;
      }
      return service.putAtodeAttributes(link.normalizedUrl, value);
    },
    refused: 'A highlight has 1 to 2,000 characters.',
    tooLarge: 'The highlight is too long for this link.',
  );

  /// Saves [text] as the note of the highlight [id] (GH73-AC23).
  Future<void> saveHighlightNote(String id, String text) => _writeReader(
    (link) {
      final Map<String, Object?> value;
      try {
        value = withHighlightNote(
          atodeValueOf(link),
          id,
          text,
          at: DateTime.now().toUtc(),
        );
      } on NoteTooLong {
        return null;
      }
      return service.putAtodeAttributes(link.normalizedUrl, value);
    },
    refused: 'A note has at most 4,000 characters.',
    tooLarge: 'The note is too long for this link.',
  );

  /// Deletes the highlight [id] of the open link (GH73-AC23).
  Future<void> deleteHighlight(String id) => _writeReader(
    (link) => service.putAtodeAttributes(
      link.normalizedUrl,
      withoutHighlight(atodeValueOf(link), id, at: DateTime.now().toUtc()),
    ),
  );

  /// Adds [tag] to the open link (GH73-AC21).
  Future<void> addTag(String tag) => _writeReader(
    (link) => service.setTags(link.normalizedUrl, [...link.tags, tag]),
  );

  /// Removes [tag] from the open link (GH73-AC21).
  Future<void> removeTag(String tag) => _writeReader(
    (link) => service.setTags(link.normalizedUrl, [
      for (final t in link.tags)
        if (t != tag) t,
    ]),
  );

  /// Runs [write] on the link of the open reader, and shows the new link.
  /// When [write] gives null, the reader shows [refused]. A write that
  /// breaks a GH-41 limit changes nothing, and the reader shows [tooLarge]
  /// (GH73-AC16).
  Future<void> _writeReader(
    Future<Link>? Function(Link link) write, {
    String refused = '',
    String tooLarge = 'The link cannot take this change.',
  }) async {
    final open = reader;
    if (open == null) return;
    readerError = null;
    try {
      final pending = write(open.link);
      if (pending == null) {
        readerError = refused;
        notifyListeners();
        return;
      }
      final changed = await pending;
      if (reader != null) {
        reader = ReaderContent.fromLink(changed, article: _readerArticle);
        readerMatches = findMatches(reader!.segments, readerQuery);
        if (readerMatch >= readerMatches.length) readerMatch = 0;
      }
      _scheduler.changed();
    } on ArgumentError {
      readerError = tooLarge;
    } on NoSuchLinkException {
      readerError = 'That link is not saved any more.';
    }
    await refresh();
  }

  /// Closes the reader. The link stays selected.
  void closeReader() {
    reader = null;
    readerError = null;
    _readerArticle = null;
    readerArticleStatus = null;
    _articleCall++;
    readerQuery = '';
    readerMatches = const [];
    readerMatch = 0;
    notifyListeners();
  }

  /// The search in the text of the reader (GH73-AC13).
  String readerQuery = '';
  List<TextMatch> readerMatches = const [];

  /// The index of the current match in [readerMatches].
  int readerMatch = 0;

  void setReaderQuery(String query) {
    readerQuery = query;
    readerMatches = findMatches(reader?.segments ?? const [], query);
    readerMatch = 0;
    notifyListeners();
  }

  void nextMatch() => _moveMatch(1);

  void previousMatch() => _moveMatch(-1);

  void _moveMatch(int step) {
    final count = readerMatches.length;
    if (count == 0) return;
    readerMatch = (readerMatch + step) % count;
    notifyListeners();
  }

  /// Selects the next link of the list, or the first (GH73-AC10).
  void selectNext() => _moveSelection(1);

  /// Selects the previous link of the list, or the first.
  void selectPrevious() => _moveSelection(-1);

  Future<void> _moveSelection(int step) async {
    if (window.length == 0) return;
    final snapshot = window.snapshot;
    final from = selectedLink;
    // With the row in memory there is no wait, so fast key presses count.
    final at = from == null
        ? -1
        : window.loadedIndexOf(from.normalizedUrl) ??
              await snapshot.indexOf((
                savedAt: from.savedAt,
                normalizedUrl: from.normalizedUrl,
              ));
    final next = at < 0 ? 0 : (at + step).clamp(0, snapshot.length - 1);
    final link = window[next] ?? (await snapshot.read(next, 1)).firstOrNull;
    if (link == null || selectedLink != from) return;
    select(link);
  }

  Future<void> setReaderSettings(ReaderSettings settings) async {
    readerSettings = settings;
    notifyListeners();
    await ReaderSettingsStore(service.settings.area).write(settings);
  }

  /// Reads the profile, and starts the sync timers when it is signed in.
  Future<void> load() async {
    try {
      serverUrl = await service.settings.serverUrl() ?? serverUrl;
      signedIn = await service.hasCredentials();
    } on VaultException catch (error) {
      signedIn = false;
      message = error.message;
    }
    mcpEnabled = await mcp.enabled();
    readerSettings = await ReaderSettingsStore(service.settings.area).read();
    wideLayout = await WideLayoutStore(service.settings.area).read();
    search = await DesktopSearchStore(service.settings.area).read();
    await refresh();
    if (signedIn == true) _scheduler.start();
    // A backup has the local copy, so it runs also when signed out.
    await backup?.load();
    backup?.start();
  }

  /// A backup syncs first when the profile is signed in, so it has the
  /// newest data (GH71-AC8).
  Future<void> _syncBeforeBackup() async {
    if (signedIn == true) await syncNow();
  }

  /// A backup reports to the server when the profile is signed in
  /// (GH71-AC15).
  Future<void> _reportBackup(BackupReportData report) async {
    if (signedIn == true) await service.reportBackup(report);
  }

  Future<void> setBackupEnabled(bool on) async => backup?.setEnabled(on);

  Future<void> setBackupInterval(BackupInterval interval) async =>
      backup?.setInterval(interval);

  /// "Back up now" (GH71-AC9).
  Future<void> backupNow() async {
    await backup?.now();
  }

  /// Shows a folder picker with a prompt, and gives the chosen path or
  /// null.
  final Future<String?> Function(String prompt) _pickFolder;

  /// "Choose folder…": the backups go in the folder that the person picks
  /// (GH71-AC16). Cancel changes nothing (GH71-AC20).
  Future<void> chooseBackupPlace() async {
    final backup = this.backup;
    if (backup == null) return;
    final path = await _pickFolder('Choose the folder for Atode backups');
    if (path == null || path.isEmpty) return;
    await backup.setFolder(path);
  }

  /// "Use iCloud Drive": the backups go in iCloud Drive again
  /// (GH71-AC19).
  Future<void> useIcloudDriveForBackup() async => backup?.setFolder(null);

  /// The restore view, or null when it is closed (GH-72).
  RestoreView? restore;

  /// "Restore…": lists the backups of the backup place (GH72-AC11).
  void openRestore() {
    final place = backup?.place;
    restore = RestoreView(place == null ? const [] : BackupFolder(place).all());
    notifyListeners();
  }

  void closeRestore() {
    restore = null;
    notifyListeners();
  }

  /// "Open a backup folder…": plans the folder that the person picks.
  Future<void> pickBackupFolder() async {
    final path = await _pickFolder(
      'Choose an Atode backup folder (atode-backup-…)',
    );
    if (path == null || path.isEmpty) return;
    await chooseBackup(path);
  }

  /// Reads the backup [path] and the account, and shows the plan. It
  /// writes nothing (GH72-AC11). Signed out, it says to sign in first
  /// (GH72-AC12).
  Future<void> chooseBackup(String path) async {
    final view = restore ??= RestoreView(const []);
    view
      ..chosen = path
      ..plan = null
      ..result = null
      ..error = null;
    if (signedIn != true) {
      view.error =
          'Sign in first. A restore writes the links to the account on the '
          'server.';
      notifyListeners();
      return;
    }
    await _restoreStep(view, () async {
      view.plan = await service.planRestoreFrom(Directory(path));
    });
  }

  /// "Restore N links": writes the plan, then syncs (GH72-AC12).
  Future<void> runRestore() async {
    final view = restore;
    final plan = view?.plan;
    if (view == null || plan == null || signedIn != true) return;
    await _restoreStep(view, () async {
      final result = await service.applyRestorePlan(plan);
      view
        ..plan = null
        ..result =
            'Restored: ${result.written} '
            '${result.written == 1 ? 'link' : 'links'} written.';
    });
    await refresh();
  }

  Future<void> _restoreStep(
    RestoreView view,
    Future<void> Function() step,
  ) async {
    if (view.working) return;
    view.working = true;
    notifyListeners();
    try {
      await step();
    } on NoBackupHere catch (error) {
      view.error = '$error';
    } on BackupDamaged catch (error) {
      view.error = '$error';
    } on NotSignedInException {
      view.error = 'Sign in first.';
    } on Object catch (error) {
      view.error = 'The restore failed: ${describeSyncError(error)}.';
    } finally {
      view.working = false;
      notifyListeners();
    }
  }

  /// Whether [link] is in the list of [tab].
  static bool _inTab(Link link, LinkFilter tab) => switch (tab) {
    LinkFilter.unread => !link.isArchived && !link.isRead,
    LinkFilter.read => !link.isArchived && link.isRead,
    LinkFilter.archived => link.isArchived,
  };

  static LinkView _viewOf(LinkFilter tab) => switch (tab) {
    LinkFilter.unread => LinkView.unread,
    LinkFilter.read => LinkView.read,
    LinkFilter.archived => LinkView.archived,
  };

  /// Stores the place of the list of the tab (GH108-AC10). A search has no
  /// stored place.
  Future<void> keepPlace() async {
    final tab = _shown;
    if (tab == null || !_isTab) return;
    try {
      await _anchors.write(tab, await window.anchor());
    } on Object {
      // The place is only a convenience: the next start is at the top.
    }
  }

  /// The checked links that the list shows. A search can hide one.
  List<String> get shownChecked => switch (_found) {
    null => checked.difference(_hidden).toList(),
    final found => [
      for (final link in found)
        if (checked.contains(link.normalizedUrl)) link.normalizedUrl,
    ],
  };

  /// [found] with the local copy of each link that the app has, and only
  /// the links of [tab] (GH97-AC21). A change that waits for the next sync
  /// so shows at once.
  Future<List<Link>> _withLocalCopy(List<Link> found, LinkFilter tab) async {
    final local = await service.store.findAll([
      for (final link in found) link.normalizedUrl,
    ]);
    return [
      for (final link in found)
        if (_inTab(local[link.normalizedUrl] ?? link, tab))
          local[link.normalizedUrl] ?? link,
    ];
  }

  static const _localOnly =
      'The list comes from this Mac: the search reads titles and URLs, '
      'and the other filters are off.';

  /// Reads the links of [search]: from the server for a search or a
  /// filter when the app is signed in, else from the local copy (GH-97).
  Future<void> refresh() async {
    // Two reads can overlap, as a sync ends while the person types. Only the
    // newest one may set the state, or an older read shows old links.
    final generation = ++_refreshes;
    final search = this.search;
    List<Link>? matches;
    String? cursor;
    String? note;
    if (search.usesServer && signedIn == true) {
      try {
        final page = await service.findLinks(
          search.toLinkQuery(),
          limit: findPageSize,
        );
        matches = await _withLocalCopy(page.links, search.tab);
        cursor = page.cursor;
      } on FormatException catch (error) {
        note = '${error.message} $_localOnly';
      } on Object {
        note = 'The server did not answer. $_localOnly';
      }
    } else if (search.hasFilters) {
      note = 'Sign in to use the filters. $_localOnly';
    }
    final words = search.text.trim();
    // A search with no server reads the lines of the local copy, and the
    // list pages its result (GH-94).
    final local = matches == null && words.isNotEmpty;
    final LinkSnapshot snapshot;
    Link? selectedLink;
    var checked = this.checked;
    var hidden = const <String>{};
    if (matches != null) {
      snapshot = MemoryLinkSnapshot(matches);
      for (final link in matches) {
        if (link.normalizedUrl == selected) selectedLink = link;
      }
    } else {
      final view = _viewOf(search.tab);
      final match = local ? WordsMatch.of(words) : null;
      snapshot = match == null
          ? await service.store.snapshot(view)
          : await service.store.matching(view, match);
      final stored = await service.store.findAll([...checked, ?selected]);
      final link = stored[selected];
      if (link != null &&
          _inTab(link, search.tab) &&
          (match?.has(link) ?? true)) {
        selectedLink = link;
      }
      checked = {
        for (final key in checked)
          if (stored[key]?.isArchived ?? false) key,
      };
      hidden = {
        for (final key in checked)
          if (match != null && !match.has(stored[key]!)) key,
      };
    }
    // The list of another tab or search starts at its own place.
    final isTab = matches == null && !local;
    final shown = isTab ? search.tab.name : '${search.toJson()}';
    final another = shown != _shown;
    final anchor = another && isTab ? await _anchors.read(shown) : null;
    final state = await SyncStateStore(service.settings.area).read();
    if (generation != _refreshes) return;
    _found = matches;
    _isTab = isTab;
    _hidden = hidden;
    _shown = shown;
    _selectedLink = selectedLink;
    this.checked = checked;
    _cursor = cursor;
    searchNote = note;
    unsynced = {
      ...state.pending,
      ...state.changes.keys,
      // A queued note counts too (GH73-AC17).
      ...state.attributes.keys,
    };
    // The list waits for the end of a scroll. The rest shows now.
    if (window.scrolling) notifyListeners();
    await window.show(snapshot, another: another, at: anchor);
    await sessions.refresh();
  }

  /// Signs in in the browser (GH30-AC4). Returns whether it worked.
  Future<bool> signInWithBrowser(String server) =>
      _signIn(browserSignIn(), server);

  /// Signs in with a token from the web app (GH30-AC4).
  Future<bool> signInWithToken(String token, String server) =>
      _signIn(tokenSignIn(token.trim()), server);

  Future<bool> _signIn(SignIn method, String server) async {
    final String url;
    try {
      url = checkServerUrl(server);
    } on FormatException catch (error) {
      return _fail(error.message);
    }
    busy = true;
    message = null;
    notifyListeners();
    try {
      await service.signIn(method, url);
      serverUrl = url;
      signedIn = true;
      _scheduler.start();
      return true;
    } on SignInException catch (error) {
      return _fail(error.message);
    } on VaultException catch (error) {
      // GH30-AC6: the message names the store that is missing.
      return _fail(error.message);
    } finally {
      busy = false;
      await refresh();
    }
  }

  bool _fail(String text) {
    message = text;
    notifyListeners();
    return false;
  }

  /// Signs out: deletes the token, keeps the links (GH34-AC8), and ends
  /// the device session on the server (GH110-AC12).
  ///
  /// The token goes first, so a server that does not answer cannot keep
  /// the app signed in.
  Future<void> signOut() async {
    _scheduler.stop();
    ({String serverUrl, String token})? session;
    try {
      session = await service.deviceSession();
      await service.signOut();
    } on VaultException catch (error) {
      message = error.message;
    }
    signedIn = false;
    selected = null;
    await refresh();
    if (session != null) {
      await revokeDevice(
        session.serverUrl,
        session.token,
        post,
      ).timeout(revokeTimeout, onTimeout: () => false);
    }
  }

  /// Saves [url] in the local copy. Returns null, or a message for the
  /// person.
  Future<String?> save(String url) async {
    message = null;
    try {
      final result = await service.save(url.trim());
      selected = result.link.normalizedUrl;
      if (filter == LinkFilter.archived) {
        search = search.copyWith(tab: LinkFilter.unread);
      }
      _scheduler.changed();
      await refresh();
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  Future<void> setRead(Link link, bool read) => _change(
    () => read
        ? service.markRead(link.normalizedUrl)
        : service.markUnread(link.normalizedUrl),
  );

  Future<void> archive(Link link) =>
      _change(() => service.archive(link.normalizedUrl));

  /// Checks the archived [link], or clears its check box.
  void toggleChecked(Link link) {
    if (!checked.remove(link.normalizedUrl)) checked.add(link.normalizedUrl);
    notifyListeners();
  }

  /// Checks every shown archived link, or none when all are checked.
  Future<void> checkAll() async {
    if (filter != LinkFilter.archived) return;
    final all = await window.keys();
    checked = checked.containsAll(all) && all.isNotEmpty
        ? checked.difference(all)
        : {...checked, ...all};
    notifyListeners();
  }

  /// Deletes the archived links of [keys] in the local copy, and queues
  /// the deletes for the next sync (GH69-AC9). The caller asks first.
  Future<void> deleteArchived(Iterable<String> keys) async {
    message = null;
    final gone = {
      for (final link in await service.deleteArchivedKeys(keys))
        link.normalizedUrl,
    };
    checked = checked.difference(gone);
    if (gone.contains(selected)) selected = null;
    _scheduler.changed();
    await refresh();
  }

  Future<void> _change(Future<Link> Function() change) async {
    message = null;
    try {
      await change();
    } on NoSuchLinkException {
      message = 'That link is not saved any more.';
    }
    _scheduler.changed();
    await refresh();
  }

  void select(Link? link) {
    selected = link?.normalizedUrl;
    _selectedLink = link;
    notifyListeners();
  }

  Future<void> setFilter(LinkFilter value) async {
    checked = {};
    await setSearch(search.copyWith(tab: value));
  }

  Future<void> setQuery(String value) =>
      setSearch(search.copyWith(text: value));

  /// Shows the links of [value], and keeps it for the next start
  /// (GH97-AC15, AC18).
  Future<void> setSearch(DesktopSearch value) async {
    search = value;
    await DesktopSearchStore(service.settings.area).write(value);
    await refresh();
  }

  /// Adds the next `link.find` page to the list (GH97-AC16).
  Future<void> showMore() async {
    final cursor = _cursor;
    if (cursor == null) return;
    final search = this.search;
    final generation = _refreshes;
    try {
      final page = await service.findLinks(
        search.toLinkQuery(),
        cursor: cursor,
        limit: findPageSize,
      );
      final more = await _withLocalCopy(page.links, search.tab);
      if (generation != _refreshes) return;
      final found = _found = [...?_found, ...more];
      _cursor = page.cursor;
      searchNote = null;
      await window.show(MemoryLinkSnapshot(found));
      return;
    } on Object {
      if (generation != _refreshes) return;
      searchNote = 'The server did not answer. Try "Show more" again.';
    }
    notifyListeners();
  }

  /// The window got focus.
  void focused() => _scheduler.focused();

  /// How often the list reads the store while a sync runs.
  static const syncRefresh = Duration(seconds: 2);

  /// Syncs one time, as the sync button and the timers do.
  Future<void> syncNow() async {
    if (signedIn != true) return;
    _syncs++;
    notifyListeners();
    // A first sync of a large library takes minutes. Its links show while
    // it runs (GH-108 Decision 17).
    var reading = false;
    final timer = Timer.periodic(syncRefresh, (_) async {
      if (reading || !_isTab) return;
      reading = true;
      try {
        await refresh();
      } on Object {
        // The refresh after the sync shows the links.
      } finally {
        reading = false;
      }
    });
    try {
      final outcome = await service.sync();
      // A sync that ran replaces an older error with its own result.
      if (outcome != null) message = null;
      syncStatus = switch (outcome?.status) {
        null => null,
        SyncStatus.synced =>
          await service.attributesWait()
              ? 'Synced. Notes wait for a newer server.'
              : 'Synced.',
        SyncStatus.waits =>
          'The server asked to wait. Atode tries again later.',
        SyncStatus.refused =>
          'The server refused the sign-in. Sign out, and sign in again.',
        SyncStatus.failed => 'Sync failed: ${outcome!.error}',
      };
    } on VaultException catch (error) {
      // A locked Keychain or a stopped Secret Service: the service throws
      // before it calls the server.
      message = error.message;
      syncStatus = null;
    } on Object catch (error) {
      message = null;
      syncStatus = 'Sync failed: ${error.runtimeType}.';
    } finally {
      timer.cancel();
      _syncs--;
      await refresh();
    }
  }

  Future<void> setMcpEnabled(bool on) async {
    await mcp.setEnabled(on);
    mcpEnabled = await mcp.enabled();
    notifyListeners();
  }

  Future<void> checkMcp() async {
    mcpStatus = await mcp.status();
    notifyListeners();
  }

  Future<void> signInMcp() async {
    message = null;
    busy = true;
    notifyListeners();
    try {
      final failure = await mcp.signIn(serverUrl);
      if (failure != null) message = failure;
      mcpStatus = await mcp.status();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _scheduler.stop();
    backup?.stop();
    super.dispose();
  }
}
