import 'dart:async';
import 'dart:convert';

import 'package:atode_client/atode_client.dart';

import 'account_api.dart';
import 'email_api.dart';
import 'link_pager.dart';
import 'list_viewport.dart';
import 'passkey_api.dart';
import 'search.dart';
import 'sessions_controller.dart';

/// How many archived links one page of the archive has, and how many links
/// show from a server that has no `account.findLinks` (M10-AC6).
const shownLinks = 500;

/// How many links one page of a search shows (GH-99).
const searchPageSize = 50;

/// The most keys in one delete call: the server limit (GH69-AC7).
const deleteBatch = 100;

/// [number] with a comma between each group of three digits: 1,000.
String groupedNumber(int number) =>
    number.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// Where the app is.
///
/// [invite] is the page of an invite link, and [recover] the page of the
/// recovery code (GH-53). [recoverEmail] is the page of a recovery link
/// from an email (GH-55). The three are for a person who is not signed in.
enum Phase { loading, signedOut, signedIn, invite, recover, recoverEmail }

/// What the user asked to do with a client, before they confirm it.
enum ClientAction { rotate, revoke }

enum Destination {
  links('Saved links'),
  sessions('Sessions'),
  settings('Settings');

  const Destination(this.label);
  final String label;
}

/// A link as the app shows it (M10-AC9).
class LinkRow {
  LinkRow(LinkData link)
    : key = link.normalizedUrl,
      title = link.title.isEmpty ? link.url : link.title,
      url = link.url,
      site = Uri.tryParse(link.url)?.host ?? '',
      saved = dateText(link.savedAt),
      groups = link.tags
          .where(
            (tag) =>
                tag.startsWith(sessionPrefix) &&
                tag.length > sessionPrefix.length,
          )
          .toList(),
      state = link.archivedAt != null
          ? 'archived'
          : link.readAt != null
          ? 'read'
          : 'unread';

  /// The normalized URL, which names the link on the server.
  final String key;
  final String title;
  final String url;
  final String site;
  final List<String> groups;
  final String saved;
  final String state;
}

/// A client as the app shows it (M10-AC10).
class ClientRow {
  ClientRow(ClientInfo client)
    : id = client.id,
      label = client.label,
      created = dateText(client.createdAt),
      lastUsed = client.lastUsedAt == null
          ? 'never'
          : dateText(client.lastUsedAt!),
      revoked = client.revokedAt != null,
      signIn = switch (client.method) {
        'passkey' => 'passkey',
        'github' => 'GitHub',
        _ => 'token',
      },
      canRotate = client.method == null;

  /// How the device signed in: `passkey`, `GitHub`, or `token` for a
  /// pasted token (GH53-AC27).
  final String signIn;

  /// Only a device with a pasted token has a token to rotate. A device
  /// that signed in through the browser signs in again.
  final bool canRotate;

  final UuidValue id;
  final String label;
  final String created;
  final String lastUsed;
  final bool revoked;
}

/// A passkey as the app shows it (GH53-AC15).
class PasskeyRow {
  PasskeyRow(PasskeyInfo passkey)
    : id = passkey.id,
      label = passkey.label,
      created = dateText(passkey.createdAt),
      lastUsed = passkey.lastUsedAt == null
          ? 'never'
          : dateText(passkey.lastUsedAt!),
      where = passkey.synced ? 'synced' : 'this device only';

  final UuidValue id;
  final String label;
  final String created;
  final String lastUsed;

  /// `synced` for a passkey that a password manager copies to other
  /// devices, or `this device only`.
  final String where;
}

/// A date as `YYYY-MM-DD` in the browser's time zone.
String dateText(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// A local date and time to the minute, such as `2026-12-14 15:05`
/// (GH71-AC14).
String timeText(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dateText(time)} ${two(local.hour)}:${two(local.minute)}';
}

/// The last backup of one device as the app shows it (GH71-AC14).
class BackupRow {
  BackupRow(BackupReportInfo report)
    : label = report.clientLabel,
      at = timeText(report.at),
      ok = report.ok,
      result = report.ok
          ? 'Good, ${report.linkCount == 1 ? '1 link' : '${groupedNumber(report.linkCount)} links'}'
          : 'Failed: ${report.error ?? 'no reason'}';

  final String label;
  final String at;
  final bool ok;
  final String result;
}

/// The text for the `signin` query parameter that the server's sign-in
/// callback adds (M10-AC8).
String? signInNotice(String? signin) => switch (signin) {
  'not-invited' =>
    'This GitHub account is not invited to Atode. Ask the owner for an '
        'invitation.',
  'failed' => 'Sign-in with GitHub failed. Try again.',
  _ => null,
};

/// The text for the `github` query parameter that the server adds after
/// "Add GitHub sign-in" (GH53-AC16).
String? gitHubNotice(String? github) => switch (github) {
  'linked' => 'GitHub sign-in is added to this account.',
  'in-use' =>
    'This GitHub account signs in to another Atode account. Nothing '
        'changed.',
  'failed' => 'GitHub sign-in was not added. Try again.',
  _ => null,
};

const _badRecoveryLink = 'This link does not work. Ask for a new one.';
const _badCheckLink =
    'This link does not work. Set the address again on the account page.';

/// The state and the actions of the web app. The view renders [phase] and
/// the fields, and calls the actions. [onChange] runs after each change.
class AppController {
  AppController(
    this._api, {
    this.copyText,
    this.viewport,
    PasskeyApi? passkeys,
    EmailApi? email,
    this.go,
    this.push,
    this.returnSearch,
    this.base = '/',
  }) : _passkeys = passkeys, // ignore: prefer_initializing_formals
       _email = email; // ignore: prefer_initializing_formals

  /// The calls of the recovery email, or null in a build with none.
  final EmailApi? _email;

  /// True when the account page shows the recovery email.
  bool get emailOffered => _email != null;

  /// False on a server that sends no email (GH55-AC14).
  bool emailAvailable = false;

  /// The verified recovery email of the account, or null.
  String? email;

  /// The address that waits for its check, or null.
  String? pendingEmail;

  /// True after the page asked for a recovery link (GH55-AC18).
  bool recoverySent = false;

  final AccountApi _api;

  /// The Sessions page (GH-109).
  late final sessions = SessionsController(
    _api,
    run: _run,
    notify: (text) {
      notice = text;
      _changed();
    },
    changed: _changed,
    visit: visit,
    returnToLinks: () => unawaited(visit(linksAddress)),
    invalidateLinks: _invalidateLinks,
    go: (address) {
      if (_superseded) return;
      _remember(address);
      go?.call(address);
    },
  );

  /// The path of the app, with a slash at the end. Only the demo has
  /// another one than `/` (GH-147).
  final String base;

  /// The path of the page for [address], such as `/#sessions`. The
  /// controller knows only addresses that start at `/`.
  String href(String address) => '$base${address.substring(1)}';

  /// Navigation leaves the session tag out of the return search.
  final String? Function(String login)? returnSearch;
  final void Function(String address)? push;
  String get linksAddress => search.address('/');
  Destination destination = Destination.links;
  String get heading =>
      sessions.current?.name ??
      (archived == null ? destination.label : 'Archived links');

  bool _mainReady = false;
  bool loadingPage = false;
  bool loadFailed = false;
  String _queryString = '';
  String _fragment = '';
  int _request = 0;
  int _running = 0;
  Completer<void>? _idle;
  bool get _superseded => _running != _request;

  /// A navigation link writes a new entry. Auth and session repairs use go.
  Future<void> visit(String address) {
    if (phase != Phase.signedIn) return Future.value();
    (push ?? go)?.call(address);
    _remember(address);
    return showAddress(_queryString, _fragment);
  }

  void _remember(String address) {
    final hash = address.indexOf('#');
    _queryString = address.substring(1, hash < 0 ? null : hash);
    _fragment = hash < 0 ? '' : address.substring(hash);
  }

  /// Look at the entire address, including query-only traversals. Wait for
  /// any write to finish. Only the last request can change the address.
  Future<void> showAddress(
    String search,
    String fragment, {
    String? returnQuery,
  }) async {
    // A passkey prompt can outlive the page that opened it. Only remember
    // the public address while signed out. The access check still runs first.
    if (phase != Phase.signedIn &&
        phase != Phase.signedOut &&
        phase != Phase.loading) {
      return;
    }
    _queryString = search;
    _fragment = fragment;
    if (phase == Phase.signedOut) return;
    final request = ++_request;
    final idle = _idle;
    if (idle != null) await idle.future;
    if (request != _request || phase != Phase.signedIn) return;
    await _run(() => _showPage(search, fragment, returnQuery: returnQuery));
  }

  /// Runs [write], then reads the page again in its place. [done] gives the
  /// notice. Only the demo changes links in the web app (GH-147).
  Future<void> change(void Function() write, {String? Function()? done}) =>
      _run(() async {
        write();
        _mainReady = false;
        switch (destination) {
          case Destination.settings:
            await _reload();
          case Destination.sessions:
            _invalidateLinks();
            await sessions.load(_queryString);
          case Destination.links when archived != null:
            _invalidateLinks();
            await _startArchive();
          case Destination.links when results != null:
            await _findFirstPage(search);
          case Destination.links:
            await _firstLinks();
        }
        notice = done?.call() ?? notice;
      });

  Future<void> retryPage() => showAddress(_queryString, _fragment);

  void _cancelActions() {
    renaming = null;
    deleting = null;
    confirming = null;
    _toDelete = null;
    shownToken = null;
    shownTokenLabel = null;
    copied = false;
  }

  Future<void> _showPage(
    String query,
    String fragment, {
    bool loginChecked = false,
    String? returnQuery,
  }) async {
    if (fragment.isNotEmpty && returnQuery != null) {
      // A history jump can skip the last Saved links page entirely.
      final previous = WebSearch.parse(returnQuery).search;
      if (previous.address('/') != linksAddress) _resetResults();
      search = previous;
    }
    _cancelActions();
    sessions.reset();
    _resetArchive();
    destination = switch (fragment) {
      '#settings' => Destination.settings,
      SessionsController.fragment => Destination.sessions,
      _ => Destination.links,
    };
    loadingPage = true;
    loadFailed = false;
    _changed();
    try {
      // Another tab can replace the cookie. Check before using either the
      // previous reader's cache or a new response under their name.
      if (!loginChecked && await _api.me() != login) throw const SessionEnded();
      if (_superseded) return;
      switch (destination) {
        case Destination.settings:
          await _reload();
        case Destination.sessions:
          await sessions.load(query);
        case Destination.links:
          if (fragment == '#archive') {
            await _startArchive();
          } else {
            await _showLinks(query);
          }
      }
    } catch (_) {
      loadFailed = true;
      rethrow;
    } finally {
      loadingPage = false;
    }
  }

  Future<void> _showLinks(String query) async {
    final parsed = WebSearch.parse(query);
    final next = parsed.search;
    final changed = next.address('/') != linksAddress;
    search = next;
    if (changed || next.isEmpty) _resetResults();
    if (next.isEmpty) {
      if (!_mainReady && !await _restorePlace()) await _firstLinks();
      _mainReady = true;
    } else if (results == null) {
      try {
        await _findFirstPage(next);
      } on FormatException catch (e) {
        notice = e.message;
        return;
      }
    }
    if (parsed.ignored.isNotEmpty) {
      notice =
          'The address has a value that is not valid, so the search '
          'ignores it: ${parsed.ignored.join(', ')}.';
    }
  }

  /// The passkey calls, or null in a build with no passkeys.
  final PasskeyApi? _passkeys;

  /// Replaces the page address with [path]. The browser gives it in
  /// main.dart.
  final void Function(String path)? go;

  /// True when the sign-in page offers a passkey.
  bool get passkeysOffered => _passkeys != null;

  /// False in a browser that has no passkeys.
  bool get passkeysSupported => _passkeys?.supported ?? false;

  /// False for an account that signs in with passkeys only (GH53-AC16).
  bool hasGitHub = true;

  List<PasskeyRow> passkeys = const [];

  /// The recovery code that the server just made, shown once
  /// (GH53-AC17). The app forgets it in [closeRecoveryCode].
  String? shownRecoveryCode;

  /// True after the copy button copied [shownRecoveryCode].
  bool recoveryCopied = false;

  /// The passkey whose name the person edits.
  UuidValue? renaming;

  /// The passkey whose deletion waits for a confirmation on the page.
  UuidValue? deleting;

  /// The code of the invite link, held in memory only.
  String? _invite;

  /// Writes a text to the clipboard. The browser gives it in main.dart.
  final Future<void> Function(String text)? copyText;

  void Function()? onChange;

  Phase phase = Phase.loading;

  /// A sign-in notice, or the message of a failed call.
  String? notice;

  String login = '';

  /// The links of the main list, by page (GH-108).
  late final pager = LinkPager((cursor, limit) async {
    final page = await _api.findLinks(LinkQuery(), limit, cursor: cursor);
    return (links: [for (final s in page.states) s.link], next: page.cursor);
  });

  /// The links of the main list that are in memory.
  List<LinkRow> get links => [for (final link in pager.loaded) LinkRow(link)];

  /// The place of the list in the window. The browser gives it in
  /// main.dart.
  final ListViewport? viewport;

  /// The rows of the main list that the page holds.
  ({int first, int end}) shown = (first: 0, end: 0);

  /// The height of a row in pixels, or 0 before the first one shows.
  double rowHeight = 0;

  /// Whether the last page of the main list did not load.
  bool moreFailed = false;

  /// Reads the first page of the main list, and goes to its top.
  Future<void> _firstLinks() async {
    moreFailed = false;
    try {
      await pager.start();
    } on SessionEnded {
      rethrow;
    } on ApiRefused {
      rethrow;
    } catch (_) {
      // A server before `account.findLinks` has only the newest links.
      pager.fix(await _api.recentLinks(shownLinks));
    }
    _goal = null;
    _mainReady = true;
    _place();
  }

  /// Sets the rows again when the page has drawn the list.
  void _moveSoon() => viewport?.afterFrame(() => unawaited(moved()));

  /// Sets [shown] from the window. Returns whether it changed.
  bool _place() {
    final at = viewport?.measure();
    if (at != null) rowHeight = at.row;
    final next = windowOf(
      top: at?.top ?? 0,
      height: at?.height ?? 0,
      row: rowHeight,
      count: pager.length,
    );
    final changed = next != shown;
    shown = next;
    return changed;
  }

  Timer? _keep;

  /// The place to go to, in rows, when the page has drawn the list.
  double? _goal;

  bool get _inList =>
      phase == Phase.signedIn &&
      destination == Destination.links &&
      !loadingPage &&
      results == null &&
      archived == null &&
      search.isEmpty;

  /// Save the measured row before replacing the list with a different view.
  void keepPlace() {
    _keep?.cancel();
    if (_inList && _mainReady) _keepPlace();
  }

  /// The person scrolled, or the window has another size.
  Future<void> moved() async {
    if (!_inList) return;
    final at = viewport?.measure();
    if (at == null) return;
    if (_goal case final goal?) {
      _goal = null;
      // A row can have another height when the window has another width.
      viewport?.scrollBy(goal * at.row - at.top);
    }
    if (_place()) _changed();
    _keep?.cancel();
    _keep = Timer(const Duration(milliseconds: 500), keepPlace);
    await loadShown();
  }

  /// Loads the pages of [shown], and the next one near the end. It goes on
  /// until the window has its rows: at the end of the known rows, no other
  /// scroll comes to ask for the next page.
  Future<void> loadShown() async {
    while (true) {
      final int? change;
      try {
        change = await pager.need(shown.first, shown.end);
      } on SessionEnded {
        _signedOut();
        _changed();
        return;
      } catch (_) {
        moreFailed = true;
        _changed();
        return;
      }
      if (change == null || !_inList) return;
      moreFailed = false;
      _place();
      _changed();
      if (change != 0) viewport?.scrollBy(change * rowHeight);
    }
  }

  /// Keeps the pages and the place for a reload (GH108-AC13).
  void _keepPlace() {
    final at = viewport?.measure();
    if (at == null || at.row <= 0) return;
    if (at.top <= 0) return viewport?.store(null);
    viewport?.store(
      jsonEncode({
        'login': login,
        'top': at.top,
        'row': at.row,
        'pager': pager.toJson(),
      }),
    );
  }

  /// Goes to the place that [_keepPlace] kept. Returns false when there is
  /// none for this account.
  Future<bool> _restorePlace() async {
    final viewport = this.viewport;
    final text = viewport?.stored();
    if (viewport == null || text == null) return false;
    try {
      final kept = jsonDecode(text);
      if (kept
          case {
            'login': final String login,
            'top': final num top,
            'row': final num row,
            'pager': final pages,
          }
          when login == this.login && row > 0 && pager.restore(pages)) {
        rowHeight = row.toDouble();
        shown = windowOf(
          top: top.toDouble(),
          height: 1000,
          row: rowHeight,
          count: pager.length,
        );
        final change = await pager.need(shown.first, shown.end) ?? 0;
        _goal = top / row + change;
        return true;
      }
    } on SessionEnded {
      rethrow;
    } catch (_) {
      // The place is only a convenience.
    }
    viewport.store(null);
    pager.clear();
    return false;
  }

  /// The search and the filters of the form (GH-99). The page address
  /// holds them.
  WebSearch search = const WebSearch();

  /// The links of the search, or null when no search runs: then the list
  /// is [links] (GH99-AC8).
  List<LinkRow>? results;

  /// Whether the server has another page of [results] (GH99-AC7).
  bool moreResults = false;

  /// The query and the cursor of the next page of [results].
  LinkQuery? _query;
  String? _findCursor;

  /// The archived links that the view shows, newest archive first, or
  /// null while the archive view is closed (GH69-AC6).
  List<LinkRow>? archived;

  /// Whether the server has more archived links after [archived]
  /// (GH69-AC18).
  bool moreArchived = false;

  /// The cursor of the last archive page that the view read.
  String? _archiveCursor;

  /// The keys of the archived links that the person selected (GH69-AC7).
  Set<String> selected = {};

  /// The keys that wait for the confirmation of a delete.
  List<String>? _toDelete;

  /// The question of a delete that waits for its confirmation, or null.
  String? get deleteQuestion => switch (_toDelete?.length) {
    null => null,
    1 => 'Delete 1 archived link?',
    final count => 'Delete ${groupedNumber(count)} archived links?',
  };
  List<ClientRow> clients = const [];

  /// The last backup of each device, or null when the server did not
  /// give the reports (GH71-AC14).
  List<BackupRow>? backups = const [];

  /// The token that was just created or rotated, shown once (M10-AC11).
  /// The app forgets it in [closeToken].
  String? shownToken;

  /// The label of the client of [shownToken].
  String? shownTokenLabel;

  /// True after the copy button copied [shownToken].
  bool copied = false;

  /// The client action that waits for a confirmation on the page.
  ({UuidValue id, ClientAction action})? confirming;

  /// True while a call runs. The view disables the buttons.
  bool busy = false;

  /// Loads the page. [signin] and [github] are the query parameters of
  /// those names, [path] is the path of the page, and [fragment] its
  /// fragment with the `#`.
  ///
  /// [search] is the query part of the address. A search in it runs after
  /// the sign-in check (GH99-AC10).
  Future<void> start({
    String? signin,
    String? github,
    String path = '/',
    String fragment = '',
    String search = '',
  }) async {
    notice = signInNotice(signin) ?? gitHubNotice(github);
    final kept = notice;
    if (_passkeys != null && path == '/invite') {
      final code = fragment.startsWith('#') ? fragment.substring(1) : fragment;
      if (code.isEmpty) {
        phase = Phase.signedOut;
        notice = 'This invite does not work.';
      } else {
        // The code leaves the address bar and the history at once.
        _invite = code;
        go?.call('/invite');
        phase = Phase.invite;
      }
      _changed();
      return;
    }
    if (_passkeys != null && path == '/recover') {
      phase = Phase.recover;
      recoverySent = false;
      _changed();
      return;
    }
    final code = fragment.startsWith('#') ? fragment.substring(1) : fragment;
    if (_passkeys != null && path == '/recover-email') {
      if (code.isEmpty) {
        phase = Phase.signedOut;
        notice = _badRecoveryLink;
      } else {
        // The code leaves the address bar and the history at once.
        _invite = code;
        go?.call('/recover-email');
        phase = Phase.recoverEmail;
      }
      _changed();
      return;
    }
    final emailApi = _email;
    if (emailApi != null && path == '/verify-email') {
      go?.call('/verify-email');
      String result;
      try {
        if (code.isEmpty) throw const ApiRefused(_badCheckLink);
        await emailApi.verify(code);
        result = 'Your recovery email is set.';
      } on ApiRefused catch (e) {
        result = e.message;
      } on SessionEnded {
        // The link works only where the person is signed in (GH55-AC3).
        result = 'Sign in, then open the link in the message again.';
      } catch (_) {
        result = 'The server did not answer. Open the link again.';
      }
      go?.call('/');
      // The person can be signed in or not. The result shows in both.
      await _run(_load);
      notice = result;
      _changed();
      return;
    }
    _queryString = search;
    _fragment = fragment;
    await _run(clearNotice: false, () async {
      await _load();
      if (github != null && notice == null) notice = kept;
    });
  }

  /// Runs [next] and shows the first page of its links (GH99-AC5). An
  /// empty search shows the newest links, as before (GH99-AC8). The page
  /// address gets the search (GH99-AC9).
  Future<void> find(WebSearch next) async {
    if (next.isEmpty) return clearSearch();
    try {
      next.toLinkQuery();
    } on FormatException catch (e) {
      // GH99-AC13: no call runs.
      notice = e.message;
      _changed();
      return;
    }
    keepPlace();
    await _run(() async {
      await _findFirstPage(next);
      if (!_superseded) {
        final address = next.address('/');
        (push ?? go)?.call(address);
        _remember(address);
        search = next;
      }
    });
  }

  /// Adds the next page of the search to [results] (GH99-AC7).
  Future<void> showMoreResults() async {
    final query = _query;
    if (query == null || !moreResults) return;
    await _run(() async {
      final page = await _api.findLinks(
        query,
        searchPageSize,
        cursor: _findCursor,
      );
      results = [...?results, for (final s in page.states) LinkRow(s.link)];
      _findCursor = page.cursor;
      moreResults = page.cursor != null;
    });
  }

  /// Removes the search and each filter, and shows the newest links
  /// (GH99-AC8).
  Future<void> clearSearch() async {
    (push ?? go)?.call('/');
    _remember('/');
    search = const WebSearch();
    _resetResults();
    await _run(_firstLinks);
  }

  void _invalidateLinks() {
    _mainReady = false;
    _resetResults();
  }

  void _resetResults() {
    results = null;
    moreResults = false;
    _query = null;
    _findCursor = null;
  }

  /// Reads the first page of [next]. A refusal leaves [results] as they
  /// were (GH99-AC12).
  Future<void> _findFirstPage(WebSearch next) async {
    final query = next.toLinkQuery();
    final page = await _api.findLinks(query, searchPageSize);
    if (_superseded) return;
    results = [for (final s in page.states) LinkRow(s.link)];
    _query = query;
    _findCursor = page.cursor;
    moreResults = page.cursor != null;
  }

  Future<void> _load() async {
    login = await _api.me();
    phase = Phase.signedIn;
    notice = null;
    await _showPage(
      _queryString,
      _fragment,
      loginChecked: true,
      returnQuery: returnSearch?.call(login),
    );
  }

  /// Signs in with a passkey (GH53-AC14).
  Future<void> signInWithPasskey() async {
    final passkeys = _passkeys;
    if (passkeys == null) return;
    await _run(() async {
      await passkeys.signIn();
      await _load();
    });
  }

  /// Makes the account of the invite link, with a passkey and the name
  /// [name] (GH53-AC11).
  Future<void> acceptInvite(String name) async {
    final passkeys = _passkeys;
    final invite = _invite;
    if (passkeys == null || invite == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      notice = 'Enter your name. It shows in the app.';
      _changed();
      return;
    }
    await _run(() async {
      final code = await passkeys.register(
        invite: invite,
        displayName: trimmed,
      );
      _invite = null;
      _showCode(code);
      go?.call('/');
      await _load();
    });
  }

  /// Adds a passkey with the recovery code [code] (GH53-AC17).
  Future<void> recover(String code) async {
    final passkeys = _passkeys;
    if (passkeys == null) return;
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      notice = 'Enter your recovery code.';
      _changed();
      return;
    }
    await _run(() async {
      _showCode(await passkeys.register(recoveryCode: trimmed));
      go?.call('/');
      await _load();
    });
  }

  /// Makes a passkey with the code of a recovery link from an email, and
  /// shows the account page with its lists (GH55-AC19).
  Future<void> recoverByEmail() async {
    final passkeys = _passkeys;
    final invite = _invite;
    if (passkeys == null || invite == null) return;
    await _run(() async {
      try {
        await passkeys.register(invite: invite);
      } on PasskeyFailed catch (e) {
        throw PasskeyFailed(
          e.message == 'This invite does not work.'
              ? _badRecoveryLink
              : e.message,
        );
      }
      _invite = null;
      _fragment = '#settings';
      go?.call('/#settings');
      await _load();
      notice =
          'You are signed in with a new passkey. Check the lists below, and '
          'remove each passkey and device that you lost.';
    });
  }

  /// Asks for a recovery link to [address] (GH55-AC18). The page shows
  /// the same text for every address.
  Future<void> sendRecoveryLink(String address) async {
    final email = _email;
    if (email == null) return;
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      notice = 'Enter your email address.';
      _changed();
      return;
    }
    await _run(() async {
      await email.recover(trimmed);
      recoverySent = true;
    });
  }

  /// Sets [address] as the recovery email. It counts after the person
  /// opens the link in the message (GH55-AC17).
  Future<void> saveEmail(String address) async {
    final email = _email;
    if (email == null) return;
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      notice = 'Enter your email address.';
      _changed();
      return;
    }
    await _run(() async {
      await email.set(trimmed);
      await _loadEmail();
      notice =
          'We sent a message to this address. Open the link in the message '
          'to set the address.';
    });
  }

  /// Deletes the recovery email and the address that waits (GH55-AC17).
  Future<void> removeEmail() async {
    final email = _email;
    if (email == null) return;
    await _run(() async {
      await email.remove();
      await _loadEmail();
    });
  }

  Future<void> _loadEmail() async {
    final api = _email;
    if (api == null) return;
    final status = await api.status();
    emailAvailable = status.available;
    email = status.email;
    pendingEmail = status.pending;
  }

  /// Adds a passkey of this device to the account (GH53-AC15).
  Future<void> addPasskey() async {
    final passkeys = _passkeys;
    if (passkeys == null) return;
    await _run(() async {
      await passkeys.register();
      await _reload();
    });
  }

  /// Opens the name field of the passkey [id].
  void startRename(UuidValue id) {
    renaming = id;
    deleting = null;
    notice = null;
    _changed();
  }

  /// Gives the passkey of [startRename] the name [label].
  Future<void> renamePasskey(String label) async {
    final passkeys = _passkeys;
    final id = renaming;
    if (passkeys == null || id == null) return;
    await _run(() async {
      await passkeys.rename(id, label.trim());
      renaming = null;
      await _reload();
    });
  }

  /// Asks for a confirmation on the page before the passkey [id] goes.
  void askDeletePasskey(UuidValue id) {
    deleting = id;
    renaming = null;
    notice = null;
    _changed();
  }

  /// Drops the pending rename or deletion of a passkey.
  void cancelPasskey() {
    deleting = null;
    renaming = null;
    _changed();
  }

  /// Deletes the passkey of [askDeletePasskey].
  Future<void> confirmDeletePasskey() async {
    final passkeys = _passkeys;
    final id = deleting;
    if (passkeys == null || id == null) return;
    deleting = null;
    await _run(() async {
      await passkeys.delete(id);
      await _reload();
    });
  }

  /// Opens the archive view with the first page of [shownLinks] archived
  /// links (GH69-AC6, GH69-AC18). [showMoreArchived] reads the next one.
  Future<void> openArchive() => visit('/#archive');

  Future<void> _startArchive() async {
    archived = const [];
    _archiveCursor = null;
    moreArchived = false;
    selected = {};
    _toDelete = null;
    await _readArchivePage();
  }

  /// Adds the next page of archived links to the view (GH69-AC18). It
  /// does nothing when the server has no more.
  Future<void> showMoreArchived() async {
    if (archived == null || !moreArchived) return;
    await _run(_readArchivePage);
  }

  /// Reads the archive page after [_archiveCursor]. The cursor is a key
  /// of the last link, so a delete before it skips no row.
  Future<void> _readArchivePage() async {
    final page = await _api.archivedPage(_archiveCursor, shownLinks);
    archived = [...?archived, for (final link in page.links) LinkRow(link)];
    _archiveCursor = page.cursor;
    moreArchived = page.hasMore;
  }

  /// Closes the archive view.
  void closeArchive() => unawaited(visit(linksAddress));

  void _resetArchive() {
    archived = null;
    _archiveCursor = null;
    moreArchived = false;
    selected = {};
    _toDelete = null;
  }

  /// Selects the archived link [key], or clears its selection.
  void toggleSelected(String key) {
    if (!selected.remove(key)) selected.add(key);
    _changed();
  }

  /// Selects every archived link, or clears the selection when all are
  /// selected.
  void selectAll() {
    final all = archived ?? const [];
    selected = selected.length == all.length && all.isNotEmpty
        ? {}
        : {for (final row in all) row.key};
    _changed();
  }

  /// Asks for a confirmation before the archived link [key] goes.
  void askDeleteOne(String key) {
    _toDelete = [key];
    notice = null;
    _changed();
  }

  /// Asks for a confirmation before the selected links go. With no
  /// selection it asks nothing.
  void askDeleteSelected() {
    if (selected.isEmpty) return;
    _toDelete = [
      for (final row in archived ?? const <LinkRow>[])
        if (selected.contains(row.key)) row.key,
    ];
    notice = null;
    _changed();
  }

  /// Drops the delete that waits for its confirmation.
  void cancelDelete() {
    _toDelete = null;
    _changed();
  }

  /// Deletes the links of the confirmed question, in calls of at most
  /// [deleteBatch] keys, one after the other (GH69-AC7). After a failure
  /// the links that the server did not delete stay in the view.
  Future<void> confirmDelete() async {
    final keys = _toDelete;
    if (keys == null) return;
    _toDelete = null;
    await _run(() async {
      for (var start = 0; start < keys.length; start += deleteBatch) {
        final end = start + deleteBatch < keys.length
            ? start + deleteBatch
            : keys.length;
        final asked = keys.sublist(start, end).toSet();
        await _api.deleteArchivedLinks(asked.toList());
        // Keep completed batches out of both cached views even if a later one fails.
        _invalidateLinks();
        // A key that the server skipped is no longer archived or no longer
        // there, so it leaves the view too.
        archived = [
          for (final row in archived ?? const <LinkRow>[])
            if (!asked.contains(row.key)) row,
        ];
        selected = selected.difference(asked);
        _changed();
      }
      await _firstLinks();
      // A delete of every shown link reads the next page, so the view
      // does not say "No archived links." while more are there.
      if ((archived?.isEmpty ?? false) && moreArchived) {
        await _readArchivePage();
      }
    });
  }

  /// Makes a new recovery code. The old one stops working (GH53-AC17).
  Future<void> newRecoveryCode() async {
    final passkeys = _passkeys;
    if (passkeys == null) return;
    await _run(() async => _showCode(await passkeys.newRecoveryCode()));
  }

  /// Copies [shownRecoveryCode] to the clipboard.
  Future<void> copyRecoveryCode() async {
    final code = shownRecoveryCode;
    final copy = copyText;
    if (code == null || copy == null) return;
    try {
      await copy(code);
      recoveryCopied = true;
    } catch (_) {
      notice = 'The browser did not allow the copy. Select the code instead.';
    }
    _changed();
  }

  /// Hides the recovery code and forgets it.
  void closeRecoveryCode() {
    shownRecoveryCode = null;
    recoveryCopied = false;
    _changed();
  }

  void _showCode(String? code) {
    shownRecoveryCode = code;
    recoveryCopied = false;
  }

  /// Adds a client with [label] and shows its token once (M10-AC11).
  Future<void> addClient(String label) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      notice = 'Give the client a name, for example "Work laptop".';
      _changed();
      return;
    }
    await _run(() async {
      _show(await _api.createClient(trimmed));
      await _reload();
    });
  }

  /// Asks for a confirmation on the page before [action] (M10-AC12).
  void ask(UuidValue id, ClientAction action) {
    confirming = (id: id, action: action);
    notice = null;
    _changed();
  }

  /// Drops the pending confirmation.
  void cancel() {
    confirming = null;
    _changed();
  }

  /// Runs the confirmed action (M10-AC12).
  Future<void> confirm() async {
    final pending = confirming;
    if (pending == null) return;
    confirming = null;
    await _run(() async {
      switch (pending.action) {
        case ClientAction.rotate:
          _show(await _api.rotateToken(pending.id));
        case ClientAction.revoke:
          await _api.revokeClient(pending.id);
      }
      await _reload();
    });
  }

  /// Copies [shownToken] to the clipboard.
  Future<void> copyToken() async {
    final token = shownToken;
    final copy = copyText;
    if (token == null || copy == null) return;
    try {
      await copy(token);
      copied = true;
    } catch (_) {
      notice = 'The browser did not allow the copy. Select the token instead.';
    }
    _changed();
  }

  /// Hides the token panel and forgets the token (M10-AC11).
  void closeToken() {
    shownToken = null;
    shownTokenLabel = null;
    copied = false;
    _changed();
  }

  void _show(NewClientToken created) {
    shownToken = created.token;
    shownTokenLabel = created.client.label;
    copied = false;
  }

  Future<void> _reload() async {
    final all = await _api.listClients();
    clients = [for (final client in all) ClientRow(client)];
    await _loadBackups();
    final passkeyApi = _passkeys;
    if (passkeyApi != null) {
      hasGitHub = await passkeyApi.hasGitHub();
      passkeys = [
        for (final passkey in await passkeyApi.list()) PasskeyRow(passkey),
      ];
    }
    await _loadEmail();
  }

  /// A server without the reports still shows the rest of the page.
  Future<void> _loadBackups() async {
    try {
      backups = [
        for (final report in await _api.listBackupReports()) BackupRow(report),
      ];
    } on SessionEnded {
      rethrow;
    } catch (_) {
      backups = null;
    }
  }

  Future<void> _run(
    Future<void> Function() body, {
    bool clearNotice = true,
  }) async {
    if (busy) return;
    final idle = _idle = Completer<void>();
    _running = _request;
    busy = true;
    if (clearNotice) notice = null;
    _changed();
    try {
      await body();
    } on SessionEnded {
      _signedOut();
    } on ApiRefused catch (e) {
      notice = e.message;
    } on PasskeyCanceled {
      // The person closed the prompt. Nothing changed.
    } on PasskeyFailed catch (e) {
      notice = e.message;
    } catch (_) {
      notice = 'The server did not answer. Reload the page to try again.';
    } finally {
      busy = false;
      _idle = null;
      idle.complete();
      if (!_superseded || phase != Phase.signedIn) {
        _changed();
        _moveSoon();
      }
    }
  }

  void _signedOut() {
    phase = Phase.signedOut;
    destination = Destination.links;
    _mainReady = false;
    loadFailed = false;
    _cancelActions();
    sessions.reset();
    login = '';
    pager.clear();
    _goal = null;
    _keep?.cancel();
    viewport?.store(null);
    search = const WebSearch();
    _resetResults();
    _resetArchive();
    clients = const [];
    backups = const [];
    passkeys = const [];
    shownRecoveryCode = null;
    recoveryCopied = false;
    emailAvailable = false;
    email = null;
    pendingEmail = null;
  }

  void _changed() => onChange?.call();
}
