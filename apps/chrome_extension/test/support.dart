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

  @override
  Future<void> update(List<LinkState> sent) async {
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
  }
}

final class SilentBadge implements Badge {
  @override
  Future<void> show(int tabId, String text) async {}
}

/// A worker with a link service that has no server.
WorkerCommands plainWorker({
  SettingsCommands? settings,
  SignInCommands? signIn,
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
  );
}
