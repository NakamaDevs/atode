import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

/// One page of link states from the server, and the cursor of the page
/// after it. A null cursor says that no link follows.
typedef RemotePage = ({List<LinkState> states, String? cursor});

/// A link that the server has, and whether a save made it.
typedef SavedLink = ({Link link, bool created});

/// The server calls that the extension makes for links (GH-77, Part 4).
///
/// A call throws [RemoteRefusal] when the server answered and refused the
/// request. Each other error means that the server gave no answer.
abstract interface class RemoteLinks {
  /// The newest links that are not archived.
  Future<RemotePage> recent({required int limit, String? cursor});

  /// The links of [recent] whose title or URL holds each word of [query].
  Future<RemotePage> search(String query, {required int limit, String? cursor});

  /// Saves [link]. True when the link is new on the server.
  Future<bool> save(Link link);

  /// Saves at most 100 [links] in one call, and returns the link of the
  /// server for each, in order. A link that exists does not change.
  Future<List<SavedLink>> saveAll(List<Link> links);

  /// Merges [states] into the links of the server, and returns the merged
  /// state of each, in order.
  Future<List<LinkState>> update(List<LinkState> states);

  /// The newest links, archived ones too, that have each of [tags] and
  /// each word of [text].
  Future<RemotePage> find({
    String? text,
    List<String> tags = const [],
    required int limit,
    String? cursor,
  });
}

/// Opens the server of [settings]. Call `close` after use.
typedef OpenRemote = ({RemoteLinks links, void Function() close}) Function(
  SyncSettings settings,
);

/// The server answered and refused the request. [message] is for the
/// person.
final class RemoteRefusal implements Exception {
  const RemoteRefusal(this.message, {this.later = false});

  final String message;

  /// True when the same request can pass later, as after a full account
  /// has room again. A save then waits in the outbox (GH40-AC19).
  final bool later;

  @override
  String toString() => message;
}

/// The server gave no answer, or no server is set.
final class NoAnswer implements Exception {
  const NoAnswer();

  @override
  String toString() => 'The server did not answer. Try again later.';
}

/// What a save did.
enum SaveStatus {
  /// The server has a new link.
  created,

  /// The server, or the outbox, had the link before.
  duplicate,

  /// The link waits in the outbox for the server (GH77-AC38).
  queued,

  /// The page has no URL that can be a link.
  refused,

  /// The server refused the link.
  failed,
}

/// What the popup shows for a list or a search.
typedef LinkList = ({
  /// The links of the server, or of the cache when [fromCache].
  List<LinkState> states,

  /// The cursor of the next page, or null.
  String? cursor,

  /// The saves that wait in the outbox.
  List<LinkState> waiting,

  /// True when a server is set.
  bool on,

  /// True when the server gave no answer and [states] is the cache.
  bool fromCache,

  /// The message of a request that failed, or null.
  String? error,
});

/// The JSON form of [state], for `chrome.storage` and for messages.
Map<String, Object?> stateToJson(LinkState state) => {
  'link': state.link.toJson(),
  'readChangedAt': state.readChangedAt.toIso8601String(),
  'archivedChangedAt': state.archivedChangedAt.toIso8601String(),
  'tagsChangedAt': state.tagsChangedAt.toIso8601String(),
  'favoriteChangedAt': state.favoriteChangedAt.toIso8601String(),
  'attributesChangedAt': state.attributesChangedAt.toIso8601String(),
  'deletedAt': state.deletedAt?.toIso8601String(),
};

/// The state of [json], or null when it is not one.
LinkState? stateFromJson(Object? json) {
  if (json is! Map) return null;
  final link = json['link'];
  if (link is! Map) return null;
  DateTime? time(String key) {
    final value = json[key];
    return value is String ? DateTime.tryParse(value)?.toUtc() : null;
  }

  try {
    final parsed = Link.fromJson({
      for (final entry in link.entries) '${entry.key}': entry.value,
    });
    return LinkState(
      link: parsed,
      readChangedAt: time('readChangedAt') ?? parsed.savedAt,
      archivedChangedAt: time('archivedChangedAt') ?? parsed.savedAt,
      tagsChangedAt: time('tagsChangedAt') ?? parsed.savedAt,
      favoriteChangedAt: time('favoriteChangedAt') ?? parsed.savedAt,
      attributesChangedAt: time('attributesChangedAt'),
      deletedAt: time('deletedAt'),
    );
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

List<LinkState> _statesOf(Object? value) => [
  if (value is List)
    for (final item in value) ?stateFromJson(item),
];

/// The saves that wait for the server, in `chrome.storage.local`
/// (GH77-AC38). One list under [key], oldest first, one state for each
/// link.
final class Outbox {
  Outbox(this.area);

  static const key = 'atode.outbox.v1';

  final StorageArea area;

  /// The states that wait. A value that is not readable reads as empty.
  Future<List<LinkState>> read() async => _statesOf(await area.get(key));

  /// Adds [state] when the outbox has no state of its link. True when it
  /// was added.
  Future<bool> add(LinkState state) async => (await addAll([state])) == 1;

  /// Adds each of [states] whose link is not in the outbox. Returns the
  /// number that it added.
  Future<int> addAll(Iterable<LinkState> states) async {
    final all = await read();
    final keys = {for (final state in all) state.key};
    final before = all.length;
    for (final state in states) {
      if (keys.add(state.key)) all.add(state);
    }
    if (all.length != before) await _write(all);
    return all.length - before;
  }

  /// Removes the states of [keys].
  Future<void> removeAll(Set<String> keys) async {
    final all = await read();
    final rest = [
      for (final state in all)
        if (!keys.contains(state.key)) state,
    ];
    if (rest.length != all.length) await _write(rest);
  }

  Future<void> _write(List<LinkState> states) => states.isEmpty
      ? area.remove(key)
      : area.set(key, [for (final state in states) stateToJson(state)]);
}

/// The last first page that the popup showed, for a popup with no
/// network (GH77-AC40). At most [maxLinks] links under [key].
final class RecentCache {
  RecentCache(this.area);

  static const key = 'atode.recent.v1';
  static const maxLinks = 50;

  final StorageArea area;

  Future<List<LinkState>> read() async => _statesOf(await area.get(key));

  Future<void> write(List<LinkState> states) => area.set(key, [
    for (final state in states.take(maxLinks)) stateToJson(state),
  ]);

  Future<void> clear() => area.remove(key);
}

/// The links of the extension: each read and each change goes to the
/// server, and only the saves that wait stay in the browser (GH-77,
/// Part 4).
final class LinkService {
  LinkService({
    required this.settings,
    required this.open,
    required StorageArea area,
    DateTime Function()? clock,
    this.armAlarm,
  }) : outbox = Outbox(area),
       cache = RecentCache(area),
       _clock = clock ?? DateTime.now;

  /// The links of one page of the popup.
  static const pageSize = 50;

  /// The most states of one `update` call, which is the limit of the
  /// server.
  static const batchSize = 100;

  final SyncSettingsStore settings;
  final OpenRemote open;
  final Outbox outbox;
  final RecentCache cache;

  /// Starts the alarm that calls [sendOutbox] later. The service calls it
  /// each time states stay in the outbox.
  final void Function()? armAlarm;
  final DateTime Function() _clock;

  /// One outbox change at a time, so two saves never lose a state.
  final _lock = SerialLock();

  /// Runs [body] with the server, or throws [NoAnswer] with no server.
  Future<T> _with<T>(Future<T> Function(RemoteLinks links) body) async {
    final current = await settings.read();
    if (current == null) throw const NoAnswer();
    final remote = open(current);
    try {
      return await body(remote.links);
    } finally {
      remote.close();
    }
  }

  /// Saves the page [url] with [title] (GH77-AC37, AC38).
  Future<({SaveStatus outcome, String? error})> save({
    required String? url,
    required String? title,
  }) async {
    final Link link;
    try {
      link = Link.capture(
        url: url ?? '',
        title: title ?? '',
        savedAt: _clock(),
        source: LinkSource.chromeExtension,
      );
    } on FormatException {
      return (outcome: SaveStatus.refused, error: null);
    } on ArgumentError {
      return (outcome: SaveStatus.refused, error: null);
    }
    final bool created;
    try {
      created = await _with((links) => links.save(link));
    } on Object catch (error) {
      final refusal = error is RemoteRefusal ? error : null;
      if (refusal != null && !refusal.later) {
        return (outcome: SaveStatus.failed, error: refusal.message);
      }
      final added = await _lock.run(() => outbox.add(LinkState.created(link)));
      armAlarm?.call();
      return (
        outcome: added ? SaveStatus.queued : SaveStatus.duplicate,
        error: refusal?.message,
      );
    }
    // The server answers, so the saves that waited can go now.
    await sendOutbox();
    return (
      outcome: created ? SaveStatus.created : SaveStatus.duplicate,
      error: null,
    );
  }

  Future<void>? _sending;

  /// The message of the server when it refused the outbox, until a send
  /// passes.
  String? _outboxRefusal;

  /// Sends the outbox to the server in batches (GH77-AC39). A state
  /// leaves the outbox only after the server took it. Never throws: the
  /// states that stay wait for the next call, and the alarm is set.
  Future<void> sendOutbox() => _sending ??= _send().whenComplete(() {
    _sending = null;
  });

  Future<void> _send() async {
    try {
      while (true) {
        final batch = (await outbox.read()).take(batchSize).toList();
        if (batch.isEmpty) {
          _outboxRefusal = null;
          return;
        }
        await _with((links) => links.update(batch));
        await _lock.run(
          () => outbox.removeAll({for (final state in batch) state.key}),
        );
      }
    } on Object catch (error) {
      _outboxRefusal = error is RemoteRefusal ? error.message : null;
      armAlarm?.call();
    }
  }

  /// The newest links, from [cursor] (GH77-AC35). With no answer from the
  /// server, the first page is the cache (GH77-AC40).
  Future<LinkList> list({String? cursor}) => _read(
    (links) => links.recent(limit: pageSize, cursor: cursor),
    firstPage: cursor == null,
  );

  /// The links that match [query], from [cursor] (GH77-AC36).
  Future<LinkList> search(String query, {String? cursor}) => _read(
    (links) => links.search(query, limit: pageSize, cursor: cursor),
    firstPage: false,
  );

  Future<LinkList> _read(
    Future<RemotePage> Function(RemoteLinks links) read, {
    required bool firstPage,
  }) async {
    final on = await settings.read() != null;
    if (on) await sendOutbox();
    Future<List<LinkState>> waiting() async => [
      for (final state in await outbox.read())
        if (!state.isDeleted) state,
    ];
    if (!on) {
      return (
        states: const <LinkState>[],
        cursor: null,
        waiting: await waiting(),
        on: false,
        fromCache: false,
        error: null,
      );
    }
    try {
      final page = await _with(read);
      if (firstPage) await cache.write(page.states);
      final waits = await waiting();
      return (
        states: page.states,
        cursor: page.cursor,
        waiting: waits,
        on: true,
        fromCache: false,
        // Why the saves still wait, when the server said so.
        error: waits.isEmpty ? null : _outboxRefusal,
      );
    } on RemoteRefusal catch (refusal) {
      return (
        states: const <LinkState>[],
        cursor: null,
        waiting: await waiting(),
        on: true,
        fromCache: false,
        error: refusal.message,
      );
    } on Object {
      return (
        states: firstPage ? await cache.read() : const <LinkState>[],
        cursor: null,
        waiting: await waiting(),
        on: true,
        fromCache: firstPage,
        error: firstPage ? null : '${const NoAnswer()}',
      );
    }
  }

  /// Sends one change of [state] to the server: `markRead`, `markUnread`,
  /// or `archive` (GH77-AC41). Throws [NoAnswer] when the server gives no
  /// answer, and [RemoteRefusal] when it refuses. Nothing waits in the
  /// outbox.
  Future<void> change(String type, LinkState state) async {
    final now = _clock().toUtc();
    final at = now.isBefore(state.link.savedAt) ? state.link.savedAt : now;
    final changed = switch (type) {
      'markRead' => state.copyWith(
        link: state.link.markRead(at),
        readChangedAt: at,
      ),
      'markUnread' => state.copyWith(
        link: state.link.markUnread(),
        readChangedAt: at,
      ),
      'archive' => state.copyWith(
        link: state.link.archive(at),
        archivedChangedAt: at,
      ),
      _ => throw ArgumentError.value(type, 'type', 'is not a change'),
    };
    try {
      await _with((links) => links.update([changed]));
    } on RemoteRefusal {
      rethrow;
    } on ArgumentError {
      rethrow;
    } on Object {
      throw const NoAnswer();
    }
  }

  /// Removes the cache after a sign-out. The saves that wait stay.
  Future<void> signedOut() => cache.clear();
}
