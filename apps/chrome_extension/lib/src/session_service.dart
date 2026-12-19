import 'dart:convert';

import 'package:atode_client/atode_client.dart' show CallPacer;
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

import 'link_service.dart';
import 'options_controller.dart';
import 'tab_options.dart';
import 'tab_saver.dart';

/// One tab of a browser window.
typedef BrowserTab = ({
  int id,
  int windowId,
  String url,
  String title,
  bool active,
  bool pinned,
});

/// The tab of a `chrome.tabs.Tab` as JSON, or null with no tab ID.
///
/// A tab on its way to another page has `pendingUrl`. The person asked for
/// that page, and the title is still the one of the page before.
BrowserTab? browserTabFromJson(Map<String, Object?> json) {
  final id = json['id'];
  if (id is! num) return null;
  final url = json['url'] is String ? json['url']! as String : '';
  final pending = json['pendingUrl'];
  final moves = pending is String && pending.isNotEmpty && pending != url;
  return (
    id: id.toInt(),
    windowId: (json['windowId'] as num?)?.toInt() ?? 0,
    url: moves ? pending : url,
    title: !moves && json['title'] is String ? json['title']! as String : '',
    active: json['active'] == true,
    pinned: json['pinned'] == true,
  );
}

/// The title of each page of the web app, in `apps/web/web/index.html`.
const webAppTitle = 'Atode';

/// Whether the `chrome.tabs.Tab` [json] shows the web app at [url]: null
/// while the page loads, and false for another page, such as an error page.
///
/// Chrome tells an extension without a host permission no HTTP status, so
/// the title is the sign. An error page has another title.
bool? webAppLoaded(Map<String, Object?> json, String url) {
  final pending = json['pendingUrl'];
  if (json['status'] != 'complete' || pending is String && pending.isNotEmpty) {
    return null;
  }
  final shown = json['url'];
  return shown is String &&
      shown.split('#').first == url.split('#').first &&
      json['title'] == webAppTitle;
}

/// The calls on browser tabs that a session needs. The extension
/// implements it with `chrome.*`; tests use a fake.
abstract interface class BrowserTabs {
  /// The tabs of the window [windowId], pinned ones too, in their order.
  Future<List<BrowserTab>> inWindow(int windowId);

  /// Closes the tabs [ids].
  Future<void> close(List<int> ids);

  /// Opens each of [urls] as a tab of one new window.
  Future<void> openWindow(List<String> urls);

  /// The tabs of each window whose address starts with [root].
  Future<List<BrowserTab>> under(String root);

  /// Goes to [url] in the tab [id], and shows that tab and its window.
  Future<void> show(int id, String url);

  /// Opens [url] in a new tab of the window [windowId], or of the last
  /// window that had the focus. Returns the ID of the tab.
  Future<int> openTab(String url, {int? windowId});

  /// Waits until the tab [id] shows the web app at [url]. False when it
  /// shows another page, or when it takes too long.
  Future<bool> loadsApp(int id, String url);

  /// Shows [message] on the toolbar button, or removes it with null.
  Future<void> warn(String? message);
}

/// The start of each session tag (GH-109 decision 1).
const sessionPrefix = 'session:';

/// The most characters of a session name.
const maxSessionName = 100;

/// The tag of the session [name]. With no name, it is the local time of
/// [now] (GH109-AC2).
String sessionTag(String name, DateTime now) {
  var clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.startsWith(sessionPrefix)) {
    clean = clean.substring(sessionPrefix.length).trim();
  }
  if (clean.length > maxSessionName) {
    clean = clean.substring(0, maxSessionName).trim();
  }
  if (clean.isEmpty) {
    final at = now.toLocal();
    String two(int value) => '$value'.padLeft(2, '0');
    clean =
        '${at.year}-${two(at.month)}-${two(at.day)}-'
        '${two(at.hour)}${two(at.minute)}${two(at.second)}';
  }
  return '$sessionPrefix$clean';
}

/// What a save of a window did, in tabs.
typedef SessionSaved = ({
  String tag,

  /// Tabs whose link is on the server with the tag.
  int saved,

  /// Tabs with an address that cannot be a link.
  int skipped,

  /// Tabs that were not saved. They stay open.
  int failed,
  int closed,

  /// Why tabs were not saved or not closed, or null.
  String? error,
});

/// The sessions of the account. [complete] is false when the server has
/// more links than the extension read.
typedef SessionList = ({
  List<({String tag, int count})> sessions,
  bool complete,
  String? error,
});

/// Saves the tabs of a window as links with one tag, and opens them again
/// (GH-109). The extension keeps no session: the server has the links.
final class SessionService {
  SessionService({
    required this.settings,
    required this._open,
    required this.tabs,
    required this.badge,
    required this.options,
    DateTime Function()? clock,
    this._delay,
  }) : _clock = clock ?? DateTime.now;

  /// The most links or states of one call, which is the limit of the server.
  static const batchSize = LinkService.batchSize;

  /// The most bytes of one call. The server refuses more than 512 KiB.
  static const maxBatchBytes = 256 * 1024;

  /// The links of one page, which is the limit of the server.
  static const pageSize = 100;

  /// The most pages that [sessions] reads.
  static const maxListPages = 10;

  static const _signIn = 'Sign in first, then save or open a session.';

  final SyncSettingsStore settings;
  final OpenRemote _open;
  final BrowserTabs tabs;
  final Badge badge;
  final TabOptionsStore options;
  final DateTime Function() _clock;
  final Future<void> Function(Duration wait)? _delay;

  /// The saves that run, by window.
  final _running = <int, Future<SessionSaved>>{};

  /// Saves the tabs of the window [windowId] (GH109-AC1 to AC8). Then it
  /// shows the session in the web app and closes the tabs that the server
  /// has, unless an option keeps them (AC15, AC16). A second call for a
  /// window that is being saved, as after a double click, joins the first.
  Future<SessionSaved> save({required int windowId, String name = ''}) =>
      _running[windowId] ??= _save(windowId, name).whenComplete(() {
        _running.remove(windowId);
      });

  Future<SessionSaved> _save(int windowId, String name) async {
    final now = _clock();
    final tag = sessionTag(name, now);
    final chosen = await options.read();
    final root = await _root();
    final inWindow = await tabs.inWindow(windowId);
    // The tab of the web app shows the session, so it is not part of it.
    final app = inWindow.where((tab) => _isApp(tab, root)).firstOrNull;
    final all = [
      for (final tab in inWindow)
        if (!_isApp(tab, root)) tab,
    ];

    // One link for each normalized URL, in the order of the tabs. The
    // newest link comes first in each list, so each next tab is one
    // millisecond older.
    final links = <String, Link>{};
    final keys = <int, String>{};
    for (final tab in all) {
      final Link link;
      try {
        link = Link.capture(
          url: tab.url,
          title: tab.title,
          savedAt: now.subtract(Duration(milliseconds: links.length)),
          source: LinkSource.chromeExtension,
        ).copyWith(tags: [tag]);
      } on FormatException {
        continue;
      } on ArgumentError {
        continue;
      }
      links.putIfAbsent(link.normalizedUrl, () => link);
      keys[tab.id] = link.normalizedUrl;
    }

    final done = <String>{};
    var error = links.isEmpty
        ? null
        : await _send(links.values.toList(), tag, now, done);
    if (error == null && done.length < links.length) {
      error = 'The server did not keep each link. Try again.';
    }
    final savedTabs = [
      for (final tab in all)
        if (done.contains(keys[tab.id])) tab,
    ];
    var closed = 0;
    if (!chosen.keepTabs && savedTabs.isNotEmpty) {
      try {
        // The page opens first, so the window always has a tab. A server
        // can have no web app, or not answer now. Then the tabs stay.
        final url = _webUrl(root, tag);
        final int shown;
        if (app == null) {
          shown = await tabs.openTab(url, windowId: windowId);
        } else {
          shown = app.id;
          await tabs.show(shown, url);
        }
        if (await tabs.loadsApp(shown, url)) {
          closed = await _close(windowId, [
            for (final tab in savedTabs)
              if (!tab.pinned || chosen.closePinned) tab,
          ]);
        } else {
          error ??= 'The Atode web app did not open, so the tabs stay open.';
        }
      } on Object {
        error ??= 'Could not close the tabs.';
      }
    }
    final failed = keys.length - savedTabs.length;
    try {
      // The popup can be closed, so the toolbar button has the reason too.
      await tabs.warn(
        error == null
            ? null
            : [
                if (failed == 1) '1 tab is not saved and stays open.',
                if (failed > 1) '$failed tabs are not saved and stay open.',
                error,
              ].join(' '),
      );
    } on Object {
      // The save already has its result.
    }
    for (final tab in all) {
      if (!tab.active) continue;
      try {
        await badge.show(tab.id, failed == 0 && error == null ? '✓' : '!');
      } on Object {
        // The badge is only a hint, and the tab may be closed.
      }
    }
    return (
      tag: tag,
      saved: savedTabs.length,
      skipped: all.length - keys.length,
      failed: failed,
      closed: closed,
      error: error,
    );
  }

  /// Sends [links] in batches, and adds to [done] the key of each link
  /// that the server has with [tag]. Returns the first error, or null.
  Future<String?> _send(
    List<Link> links,
    String tag,
    DateTime now,
    Set<String> done,
  ) async {
    final current = await settings.read();
    if (current == null) return _signIn;
    final remote = _open(current);
    final pacer = CallPacer(delay: _delay);
    String? error;
    try {
      for (final batch in _batches(links, (link) => link.toJson())) {
        try {
          await _sendBatch(remote.links, pacer, batch, tag, now, done);
        } on RemoteRefusal catch (refusal) {
          error ??= refusal.message;
          // A full account refuses the next batch too.
          if (refusal.later) break;
        }
      }
    } on Object {
      error ??= '${const NoAnswer()}';
    } finally {
      remote.close();
    }
    return error;
  }

  /// Saves [batch]. Then it adds only the tag to each link that the server
  /// had before, because a new state would replace its other fields
  /// (GH-109 decision 2).
  Future<void> _sendBatch(
    RemoteLinks remote,
    CallPacer pacer,
    List<Link> batch,
    String tag,
    DateTime now,
    Set<String> done,
  ) async {
    await pacer.beforeCall();
    final answers = await remote.saveAll(batch);
    final stored = <LinkState>[];
    for (final answer in answers) {
      if (answer.created) {
        done.add(answer.link.normalizedUrl);
      } else {
        stored.add(_tagged(answer.link, tag, now));
      }
    }
    // The second round is for the tags that another device changed between
    // the calls (GH109-AC8).
    for (var round = 0; round < 2 && stored.isNotEmpty; round++) {
      final sent = [...stored];
      stored.clear();
      for (final part in _batches(sent, stateToJson)) {
        await pacer.beforeCall();
        for (final state in await remote.update(part)) {
          if (state.isDeleted) continue;
          if (state.link.tags.contains(tag)) {
            done.add(state.key);
          } else {
            stored.add(
              _tagged(
                state.link,
                tag,
                state.tagsChangedAt.add(const Duration(milliseconds: 1)),
              ),
            );
          }
        }
      }
    }
  }

  /// A state of the [stored] link that changes only its tags: each other
  /// clock is `savedAt`, so each value of the server wins or is equal. The
  /// state has no `customAttributes`, because a GoodLinks link can have
  /// many; the merge keeps those of the server.
  static LinkState _tagged(Link stored, String tag, DateTime at) {
    final link = stored.copyWith(
      tags: [...stored.tags, tag],
      customAttributes: const {},
    );
    final changed = !stored.tags.contains(tag) && at.isAfter(stored.savedAt);
    return LinkState.created(link)
        .copyWith(tagsChangedAt: changed ? at : stored.savedAt);
  }

  /// [values] in parts that fit in one call each.
  static Iterable<List<T>> _batches<T>(
    List<T> values,
    Object? Function(T value) encode,
  ) sync* {
    var batch = <T>[];
    var bytes = 0;
    for (final value in values) {
      final size = utf8.encode(jsonEncode(encode(value))).length + 1;
      if (batch.isNotEmpty &&
          (batch.length == batchSize || bytes + size > maxBatchBytes)) {
        yield batch;
        batch = <T>[];
        bytes = 0;
      }
      batch.add(value);
      bytes += size;
    }
    if (batch.isNotEmpty) yield batch;
  }

  /// Closes the tabs of [saved] that still show the saved address, and
  /// returns their number (GH109-AC6).
  Future<int> _close(int windowId, List<BrowserTab> saved) async {
    final urls = {for (final tab in saved) tab.id: tab.url};
    final open = await tabs.inWindow(windowId);
    final ids = [
      for (final tab in open)
        if (urls[tab.id] == tab.url) tab.id,
    ];
    if (ids.isEmpty) return 0;
    await tabs.close(ids);
    return ids.length;
  }

  /// The sessions of the account, the one with the newest link first
  /// (GH109-AC9).
  Future<SessionList> sessions() async {
    final counts = <String, int>{};
    final read = await _readAll(
      text: 'session',
      maxPages: maxListPages,
      onLink: (link) {
        for (final tag in link.tags) {
          if (tag.startsWith(sessionPrefix)) {
            counts[tag] = (counts[tag] ?? 0) + 1;
          }
        }
      },
    );
    return (
      sessions: [
        for (final entry in counts.entries)
          (tag: entry.key, count: entry.value),
      ],
      complete: read.complete,
      error: read.error,
    );
  }

  /// Opens each link with [tag] in one new window (GH109-AC10).
  Future<({int opened, String? error})> open(String tag) async {
    final urls = <String>[];
    final read = await _readAll(
      tags: [tag],
      onLink: (link) => urls.add(link.url),
    );
    if (read.error != null) return (opened: 0, error: read.error);
    if (urls.isEmpty) {
      return (opened: 0, error: 'This session has no links.');
    }
    await tabs.openWindow(urls);
    return (opened: urls.length, error: null);
  }

  /// Shows the sessions page of the web app, or the session [tag], in the
  /// Atode tab that is open or in a new one (GH109-AC13, AC14).
  ///
  /// A web app with no sessions page ignores `#sessions`. It shows its
  /// list, newest link first. Up to 0.15.0 it ignores [tag] too.
  Future<void> openWeb({String? tag}) async {
    final root = await _root();
    final url = _webUrl(root, tag);
    for (final tab in await tabs.under(root)) {
      if (_isApp(tab, root)) return tabs.show(tab.id, url);
    }
    await tabs.openTab(url);
  }

  /// The address of the web app.
  Future<String> _root() async =>
      (await settings.read())?.serverUrl ?? OptionsController.defaultServerUrl;

  static String _webUrl(String root, String? tag) {
    final query = tag == null ? '' : '?tag=${Uri.encodeQueryComponent(tag)}';
    return '$root$query#sessions';
  }

  /// Whether [tab] shows the web app. Another page of the server, such as
  /// a sign-in, is not the app.
  static bool _isApp(BrowserTab tab, String root) =>
      tab.url.split(RegExp('[?#]')).first == root;

  Future<({bool complete, String? error})> _readAll({
    String? text,
    List<String> tags = const [],
    int? maxPages,
    required void Function(Link link) onLink,
  }) async {
    final current = await settings.read();
    if (current == null) return (complete: false, error: _signIn);
    final remote = _open(current);
    final pacer = CallPacer(delay: _delay);
    try {
      String? cursor;
      var pages = 0;
      do {
        if (pages++ == maxPages) return (complete: false, error: null);
        await pacer.beforeCall();
        final page = await remote.links.find(
          text: text,
          tags: tags,
          limit: pageSize,
          cursor: cursor,
        );
        for (final state in page.states) {
          onLink(state.link);
        }
        cursor = page.cursor;
      } while (cursor != null);
      return (complete: true, error: null);
    } on RemoteRefusal catch (refusal) {
      return (complete: false, error: refusal.message);
    } on Object {
      return (complete: false, error: '${const NoAnswer()}');
    } finally {
      remote.close();
    }
  }
}
