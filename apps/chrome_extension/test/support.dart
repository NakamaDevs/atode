import 'package:atode_chrome_extension/atode_chrome_extension.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_sync/atode_sync.dart';

final saved = DateTime.utc(2026, 12, 15, 9);
final later = DateTime.utc(2026, 12, 15, 10);

Link link(String path, {DateTime? at}) => Link.capture(
  url: 'https://example.com/$path',
  title: 'Page $path',
  savedAt: at ?? saved,
  source: LinkSource.chromeExtension,
);

LinkState state(String path, {DateTime? at}) =>
    LinkState.created(link(path, at: at));

final settings = SyncSettings.parse(
  serverUrl: 'https://atode.example',
  token: 'a-token-that-has-thirty-two-char',
);

final class FixedSettings implements SyncSettingsStore {
  FixedSettings([this.value]);
  SyncSettings? value;

  @override
  Future<SyncSettings?> read() async => value;

  @override
  Future<void> write(SyncSettings settings) async => value = settings;

  @override
  Future<void> clear() async => value = null;
}

/// A server in memory. [down] makes each call throw as a lost network.
final class FakeRemote implements RemoteLinks {
  final states = <String, LinkState>{};
  final calls = <String>[];
  var down = false;

  /// When set, `recent` and `search` throw it.
  RemoteRefusal? refusal;

  /// When set, `save` throws it.
  RemoteRefusal? saveRefusal;

  /// When set, `update` throws it.
  RemoteRefusal? updateRefusal;

  /// When set, each `update` after this number of them has no answer.
  int? failAfterUpdates;
  var _updates = 0;

  void _answer() {
    if (down) throw StateError('no network');
  }

  List<LinkState> get _list => [
    for (final state in states.values)
      if (!state.isDeleted && !state.link.isArchived) state,
  ]..sort((a, b) => b.link.savedAt.compareTo(a.link.savedAt));

  RemotePage _page(List<LinkState> all, int limit, String? cursor) {
    final from = cursor == null ? 0 : int.parse(cursor);
    final end = from + limit;
    return (
      states: all.skip(from).take(limit).toList(),
      cursor: end < all.length ? '$end' : null,
    );
  }

  @override
  Future<RemotePage> recent({required int limit, String? cursor}) async {
    calls.add('recent $limit ${cursor ?? '-'}');
    _answer();
    if (refusal != null) throw refusal!;
    return _page(_list, limit, cursor);
  }

  @override
  Future<RemotePage> search(
    String query, {
    required int limit,
    String? cursor,
  }) async {
    calls.add('search $query $limit ${cursor ?? '-'}');
    _answer();
    if (refusal != null) throw refusal!;
    return _page(
      [
        for (final state in _list)
          if (state.link.title.toLowerCase().contains(query.toLowerCase()))
            state,
      ],
      limit,
      cursor,
    );
  }

  @override
  Future<bool> save(Link link) async {
    calls.add('save ${link.url}');
    _answer();
    if (saveRefusal != null) throw saveRefusal!;
    if (states.containsKey(link.normalizedUrl)) return false;
    states[link.normalizedUrl] = LinkState.created(link);
    return true;
  }

  /// When set, each `saveAll` after this number of them throws [saveError].
  int? failAfterSaves;
  Object saveError = StateError('no network');
  var _saves = 0;

  /// Called after each `saveAll`, as another device that changes a link.
  void Function()? afterSave;

  @override
  Future<List<SavedLink>> saveAll(List<Link> links) async {
    calls.add('saveAll ${links.length}');
    _answer();
    if (failAfterSaves != null && _saves++ >= failAfterSaves!) throw saveError;
    final answers = [
      for (final link in links)
        if (states[link.normalizedUrl] case final stored?)
          (link: stored.link, created: false)
        else
          () {
            states[link.normalizedUrl] = LinkState.created(link);
            return (link: link, created: true);
          }(),
    ];
    afterSave?.call();
    return answers;
  }

  /// As `link.find`: archived links too, and each tag must match.
  @override
  Future<RemotePage> find({
    String? text,
    List<String> tags = const [],
    required int limit,
    String? cursor,
  }) async {
    calls.add('find ${text ?? tags.join(',')} $limit ${cursor ?? '-'}');
    _answer();
    if (refusal != null) throw refusal!;
    final all = [
      for (final state in states.values)
        if (!state.isDeleted &&
            tags.every(state.link.tags.contains) &&
            (text == null ||
                '${state.link.title} ${state.link.tags}'.contains(text)))
          state,
    ]..sort((a, b) => b.link.savedAt.compareTo(a.link.savedAt));
    return _page(all, limit, cursor);
  }

  @override
  Future<List<LinkState>> update(List<LinkState> sent) async {
    calls.add('update ${sent.length}');
    _answer();
    if (updateRefusal != null) throw updateRefusal!;
    if (failAfterUpdates != null && _updates++ >= failAfterUpdates!) {
      throw StateError('no network');
    }
    for (final state in sent) {
      final stored = states[state.key];
      states[state.key] = stored == null
          ? state
          : mergeLinkStates(stored, state);
    }
    return [for (final state in sent) states[state.key]!];
  }
}

/// The tabs of one browser window, in memory.
final class FakeTabs implements BrowserTabs {
  FakeTabs([List<BrowserTab>? tabs]) : tabs = tabs ?? [];

  List<BrowserTab> tabs;
  final events = <String>[];
  final windows = <List<String>>[];

  @override
  Future<List<BrowserTab>> inWindow(int windowId) async => [...tabs];

  @override
  Future<void> close(List<int> ids) async {
    events.add('close ${ids.join(',')}');
    tabs = [
      for (final tab in tabs)
        if (!ids.contains(tab.id)) tab,
    ];
  }

  @override
  Future<void> openWindow(List<String> urls) async => windows.add(urls);

  /// The addresses that a query asked for.
  final asked = <String>[];

  @override
  Future<List<BrowserTab>> under(String root) async {
    asked.add(root);
    return [
      for (final tab in tabs)
        if (tab.url.startsWith(root)) tab,
    ];
  }

  @override
  Future<void> show(int id, String url) async => events.add('show $id $url');

  @override
  Future<int> openTab(String url, {int? windowId}) async {
    if (openError != null) throw openError!;
    events.add('open $url');
    return 99;
  }

  /// Whether the web app loads in a tab that opens.
  var appLoads = true;

  @override
  Future<bool> loadsApp(int id, String url) async {
    events.add('wait $id');
    return appLoads;
  }

  Object? openError;

  /// Each warning of the toolbar button, and null for none.
  final warnings = <String?>[];

  @override
  Future<void> warn(String? message) async => warnings.add(message);
}

BrowserTab tab(
  int id,
  String url, {
  bool active = false,
  bool pinned = false,
}) => (
  id: id,
  windowId: 1,
  url: url,
  title: 'Tab $id',
  active: active,
  pinned: pinned,
);

final class SilentBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {}
}

/// A worker with a link service that has no server.
WorkerCommands plainWorker({
  SettingsCommands? settings,
  SignInCommands? signIn,
  ToolbarActions? toolbar,
}) {
  final links = LinkService(
    settings: FixedSettings(),
    open: (_) => throw StateError('no server in this test'),
    area: FakeStorageArea(),
  );
  return WorkerCommands(
    links,
    TabSaver(links.save, SilentBadge()),
    settings: settings,
    signIn: signIn,
    toolbar: toolbar,
  );
}
