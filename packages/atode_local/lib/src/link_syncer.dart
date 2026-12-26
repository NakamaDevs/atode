import 'dart:async';
import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show
        InvalidListRequest,
        InvalidUpdateRequest,
        LinkQuotaExceeded,
        ServerpodClientHttpException,
        ServerpodSyncBackend;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'batch_link_store.dart';
import 'serial_lock.dart';
import 'storage_area.dart';
import 'sync_settings.dart';

/// What the popup shows about sync (M5-AC7).
typedef SyncView = ({
  bool on,
  DateTime? syncedAt,
  String? error,
  DateTime? retryAt,
  int unsynced,
});

/// A backend for [SyncSettings], and how to release it.
typedef OpenBackend = ({SyncBackend backend, void Function() close}) Function(
  SyncSettings settings,
);

/// An unsent local change of one link (M11-AC15): the time of each field
/// that changed, or a delete with the deleted link.
final class PendingChange {
  const PendingChange({
    this.readChangedAt,
    this.archivedChangedAt,
    this.tagsChangedAt,
    this.favoriteChangedAt,
  }) : deletedAt = null,
       link = null;

  /// A delete of [link] at [deletedAt]. It replaces every earlier change.
  const PendingChange.deleted(Link this.link, DateTime this.deletedAt)
    : readChangedAt = null,
      archivedChangedAt = null,
      tagsChangedAt = null,
      favoriteChangedAt = null;

  final DateTime? readChangedAt;
  final DateTime? archivedChangedAt;
  final DateTime? tagsChangedAt;
  final DateTime? favoriteChangedAt;

  /// When the user deleted the link, or null for a field change.
  final DateTime? deletedAt;

  /// The deleted link, for its tombstone. Null for a field change.
  final Link? link;

  bool get isDelete => deletedAt != null;

  /// This change and a [later] one of the same link: the later time of each
  /// field. A delete in either replaces the field changes.
  PendingChange then(PendingChange later) {
    if (later.isDelete) return later;
    if (isDelete) return this;
    DateTime? last(DateTime? a, DateTime? b) =>
        a == null || (b != null && b.isAfter(a)) ? b : a;
    return PendingChange(
      readChangedAt: last(readChangedAt, later.readChangedAt),
      archivedChangedAt: last(archivedChangedAt, later.archivedChangedAt),
      tagsChangedAt: last(tagsChangedAt, later.tagsChangedAt),
      favoriteChangedAt: last(favoriteChangedAt, later.favoriteChangedAt),
    );
  }

  /// The state of [local] with these change times, and `savedAt` for each
  /// field that did not change.
  LinkState stateOf(Link local) {
    DateTime clock(DateTime? at) =>
        at == null || at.isBefore(local.savedAt) ? local.savedAt : at;
    return LinkState(
      link: local,
      readChangedAt: clock(readChangedAt),
      archivedChangedAt: clock(archivedChangedAt),
      tagsChangedAt: clock(tagsChangedAt),
      favoriteChangedAt: clock(favoriteChangedAt),
    );
  }

  /// The tombstone of a delete.
  LinkState tombstone() {
    final deleted = link!;
    final at = deletedAt!;
    return LinkState.created(
      deleted,
    ).copyWith(deletedAt: at.isBefore(deleted.savedAt) ? deleted.savedAt : at);
  }

  Map<String, Object?> toJson() => {
    'readChangedAt': readChangedAt?.toIso8601String(),
    'archivedChangedAt': archivedChangedAt?.toIso8601String(),
    'tagsChangedAt': tagsChangedAt?.toIso8601String(),
    'favoriteChangedAt': favoriteChangedAt?.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'link': link?.toJson(),
  };

  /// Reads [json], or returns null when it is not valid.
  static PendingChange? fromJson(Object? json) {
    if (json is! Map) return null;
    DateTime? time(String key) {
      final value = json[key];
      return value is String ? DateTime.tryParse(value)?.toUtc() : null;
    }

    final deletedAt = time('deletedAt');
    if (deletedAt != null) {
      final link = json['link'];
      if (link is! Map) return null;
      try {
        return PendingChange.deleted(
          Link.fromJson({
            for (final entry in link.entries) '${entry.key}': entry.value,
          }),
          deletedAt,
        );
      } on FormatException {
        return null;
      }
    }
    return PendingChange(
      readChangedAt: time('readChangedAt'),
      archivedChangedAt: time('archivedChangedAt'),
      tagsChangedAt: time('tagsChangedAt'),
      favoriteChangedAt: time('favoriteChangedAt'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PendingChange &&
      other.readChangedAt == readChangedAt &&
      other.archivedChangedAt == archivedChangedAt &&
      other.tagsChangedAt == tagsChangedAt &&
      other.favoriteChangedAt == favoriteChangedAt &&
      other.deletedAt == deletedAt &&
      other.link == link;

  @override
  int get hashCode => Object.hash(
    readChangedAt,
    archivedChangedAt,
    tagsChangedAt,
    favoriteChangedAt,
    deletedAt,
    link,
  );
}

/// The worker's sync state, stored under [SyncStateStore.key].
final class SyncState {
  const SyncState({
    this.serverUrl,
    this.cursor,
    this.pending = const [],
    this.changes = const {},
    this.tracksChanges = true,
    this.syncedAt,
    this.error,
    this.retryAt,
    this.retries = 0,
    this.unsynced = const [],
  });

  /// The server this state belongs to. A different URL resets it.
  final String? serverUrl;

  /// The pull cursor, or null to pull everything.
  final String? cursor;

  /// Normalized urls of local links still to push, oldest first.
  final List<String> pending;

  /// Unsent local changes and deletes, by normalized url (M11-AC15).
  final Map<String, PendingChange> changes;

  /// False for a state stored before M11, which had no changes (M11-AC18).
  final bool tracksChanges;

  /// When the last good run ended, in UTC.
  final DateTime? syncedAt;

  /// Why the last run failed, or null after a good run. Never holds the
  /// token or a server message.
  final String? error;

  /// After a `429`, the time of the next try, in UTC (GH38-AC7). No run
  /// calls the server before it.
  final DateTime? retryAt;

  /// How many `429` answers came in a row. A good run resets it.
  final int retries;

  /// Normalized urls of links whose change the server refused, so the run
  /// dropped it (GH38-AC12). A new change of the link queues it again and
  /// takes it off this list (GH38-AC13).
  final List<String> unsynced;

  SyncState copyWith({
    String? serverUrl,
    String? cursor,
    bool clearCursor = false,
    List<String>? pending,
    Map<String, PendingChange>? changes,
    bool? tracksChanges,
    DateTime? syncedAt,
    String? error,
    bool clearError = false,
    DateTime? retryAt,
    int? retries,
    bool clearRetry = false,
    List<String>? unsynced,
  }) => SyncState(
    serverUrl: serverUrl ?? this.serverUrl,
    cursor: clearCursor ? null : cursor ?? this.cursor,
    pending: pending ?? this.pending,
    changes: changes ?? this.changes,
    tracksChanges: tracksChanges ?? this.tracksChanges,
    syncedAt: syncedAt ?? this.syncedAt,
    error: clearError ? null : error ?? this.error,
    retryAt: clearRetry ? null : retryAt ?? this.retryAt,
    retries: clearRetry ? 0 : retries ?? this.retries,
    unsynced: unsynced ?? this.unsynced,
  );

  Map<String, Object?> toJson() => {
    'serverUrl': serverUrl,
    'cursor': cursor,
    'pending': pending,
    'changes': {
      for (final entry in changes.entries) entry.key: entry.value.toJson(),
    },
    'syncedAt': syncedAt?.toIso8601String(),
    'error': error,
    'retryAt': retryAt?.toIso8601String(),
    'retries': retries,
    'unsynced': unsynced,
  };

  /// Reads [json], or returns an empty state when it is not valid. A change
  /// that is not valid is left out.
  factory SyncState.fromJson(Object? json) {
    if (json is! Map) return const SyncState();
    String? text(String key) =>
        json[key] is String ? json[key] as String : null;
    final pending = json['pending'];
    final changes = json['changes'];
    final syncedAt = text('syncedAt');
    final retryAt = text('retryAt');
    final retries = json['retries'];
    final unsynced = json['unsynced'];
    return SyncState(
      serverUrl: text('serverUrl'),
      cursor: text('cursor'),
      pending: pending is List
          ? List.unmodifiable(pending.whereType<String>())
          : const [],
      changes: changes is Map
          ? Map.unmodifiable({
              for (final entry in changes.entries)
                if (entry.key is String &&
                    PendingChange.fromJson(entry.value) != null)
                  entry.key as String: PendingChange.fromJson(entry.value)!,
            })
          : const {},
      tracksChanges: changes is Map,
      syncedAt: syncedAt == null ? null : DateTime.tryParse(syncedAt)?.toUtc(),
      error: text('error'),
      retryAt: retryAt == null ? null : DateTime.tryParse(retryAt)?.toUtc(),
      retries: retries is int && retries > 0 ? retries : 0,
      unsynced: unsynced is List
          ? List.unmodifiable(unsynced.whereType<String>())
          : const [],
    );
  }
}

/// Keeps the [SyncState] under one key of a [StorageArea].
final class SyncStateStore {
  SyncStateStore(this.area);

  static const key = 'atode.sync.v1';

  final StorageArea area;

  Future<SyncState> read() async => SyncState.fromJson(await area.get(key));

  Future<void> write(SyncState state) => area.set(key, state.toJson());

  Future<void> clear() => area.remove(key);
}

/// Reads what the popup shows, without running a sync.
Future<SyncView> readSyncView(
  SyncSettingsStore settings,
  SyncStateStore state,
) async {
  if (await settings.read() == null) {
    return (on: false, syncedAt: null, error: null, retryAt: null, unsynced: 0);
  }
  final current = await state.read();
  return (
    on: true,
    syncedAt: current.syncedAt,
    error: current.error,
    retryAt: current.retryAt,
    unsynced: current.unsynced.length,
  );
}

/// A short reason for a failed run. It never repeats the error text, which
/// could hold a server message.
String describeSyncError(Object error) => switch (error) {
  // The text comes from the limit, a number (GH40-AC16).
  LinkQuotaExceeded(:final limit) =>
    'the account is full. The server keeps at most ${_grouped(limit)} '
        '${limit == 1 ? 'link' : 'links'}. Delete links to make room',
  ServerpodClientHttpException(statusCode: 401) =>
    'the server refused the token',
  ServerpodClientHttpException(:final statusCode) when statusCode > 0 =>
    'the server answered with error $statusCode',
  FormatException() => 'the server sent a link the extension cannot read',
  InvalidListRequest() => 'the server did not accept the sync position',
  _ => 'could not reach the server',
};

/// [number] with a comma between each group of three digits: 250,000.
String _grouped(int number) =>
    number.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// Pushes the links saved, changed, and deleted here, and pulls the changes
/// made elsewhere (M5-AC3 to M5-AC6, M11-AC15 to M11-AC18). The worker owns
/// it.
final class LinkSyncer {
  LinkSyncer({
    required this.store,
    required this.settings,
    required this.state,
    required this.open,
    DateTime Function()? clock,
    SerialLock? storeLock,
    Timer Function(Duration duration, void Function() callback)? timer,
    Random? random,
    this.retryAlarm,
    this.syncDelay = const Duration(seconds: 2),
    this.maxSyncDelay = const Duration(seconds: 10),
  }) : _clock = clock ?? DateTime.now,
       _storeLock = storeLock ?? SerialLock(),
       _timer = timer ?? Timer.new,
       _random = random ?? Random();

  final LinkStore store;
  final SyncSettingsStore settings;
  final SyncStateStore state;
  final OpenBackend open;
  final DateTime Function() _clock;

  /// The lock that the popup commands also hold while they write the store
  /// and record the change. Each applied state runs inside it (M11-AC17).
  final SerialLock _storeLock;

  final Timer Function(Duration duration, void Function() callback) _timer;

  /// How long a save or a popup change waits for more of them before it
  /// syncs (GH38-AC10). Each one in that time starts the wait again.
  final Duration syncDelay;

  /// The longest a save or a change waits for its sync, from the first one
  /// that is waiting.
  final Duration maxSyncDelay;

  final Random _random;

  /// Sets an alarm that syncs after the given time, for a retry later than
  /// [maxRetryTimer] (GH38-AC8). A Manifest V3 worker can stop after 30 s
  /// with no events, and then its timers are gone. Without it, a timer
  /// waits.
  final void Function(Duration after)? retryAlarm;

  /// The longest retry wait that uses a timer.
  static const maxRetryTimer = Duration(seconds: 25);

  /// The longest wait after a `429`.
  static const maxRetryWait = Duration(minutes: 5);

  /// The limit of the first wait after a `429`. Each `429` in a row
  /// doubles it, up to [maxRetryWait].
  static const firstRetryWait = Duration(seconds: 2);

  Timer? _retryTimer;

  /// Adds [normalizedUrl] to the links to push, then syncs. Never throws.
  Future<void> linkCreated(String normalizedUrl) async {
    try {
      // A new save replaces an unsent delete of the same link: the user
      // wants the link back (M11-AC17).
      await _mutate((s) async {
        final change = s.changes[normalizedUrl];
        final dropDelete = change != null && change.isDelete;
        if (s.pending.contains(normalizedUrl) && !dropDelete) return s;
        return s.copyWith(
          unsynced: _without(s.unsynced, normalizedUrl),
          pending: s.pending.contains(normalizedUrl)
              ? null
              : [...s.pending, normalizedUrl],
          changes: dropDelete
              ? {
                  for (final entry in s.changes.entries)
                    if (entry.key != normalizedUrl) entry.key: entry.value,
                }
              : null,
        );
      });
    } on Object {
      // The next reset or a later save still gets the link to the server.
    }
    await _syncSoon();
  }

  /// Records a change like [recordChange], then syncs and waits for the
  /// sync (M11-AC15). Never throws.
  Future<void> linkChanged(Link before, Link after, DateTime at) async {
    await recordChange(before, after, at, sync: false);
    await _syncSoon();
  }

  /// Records a delete and syncs, like [linkChanged] (M11-AC15).
  Future<void> linkDeleted(Link link, DateTime at) async {
    await recordDelete(link, at, sync: false);
    await _syncSoon();
  }

  /// Records that the user changed [before] to [after] at [at]. Each field
  /// that differs gets the time [at]. It ends when the change is stored,
  /// and with [sync] starts a sync that it does not wait for, so the popup
  /// can call it inside the store lock. Never throws.
  Future<void> recordChange(
    Link before,
    Link after,
    DateTime at, {
    bool sync = true,
  }) async {
    final change = _changedFields(before, after, at.toUtc());
    if (change == const PendingChange()) return;
    await _record(after.normalizedUrl, change, sync: sync);
  }

  /// Records that the user deleted [link] at [at], like [recordChange].
  /// The delete replaces the earlier changes of the link, and the link is
  /// no longer a link to push. Never throws.
  Future<void> recordDelete(Link link, DateTime at, {bool sync = true}) =>
      _record(
        link.normalizedUrl,
        PendingChange.deleted(link, at.toUtc()),
        sync: sync,
      );

  /// Deletes the archived links of [normalizedUrls] and starts a sync that
  /// it does not wait for (GH69-AC1). A key of a live link or of no link
  /// is skipped: a client deletes only archived links. All tombstones go
  /// into the sync state with one write, before the links leave the store,
  /// so a stop in between still sends them. Returns the count of deleted
  /// links. Do not call it while holding the store lock.
  Future<int> deleteArchived(Iterable<String> normalizedUrls) async {
    final wanted = normalizedUrls.toSet();
    final at = _clock().toUtc();
    final deleted = await _storeLock.run(() async {
      final links = [
        for (final link in await store.list(includeArchived: true))
          if (link.isArchived && wanted.contains(link.normalizedUrl)) link,
      ];
      if (links.isEmpty) return links;
      final keys = {for (final link in links) link.normalizedUrl};
      await _mutate((s) async {
        final changes = {...s.changes};
        for (final link in links) {
          final change = PendingChange.deleted(link, at);
          final earlier = changes[link.normalizedUrl];
          changes[link.normalizedUrl] = earlier == null
              ? change
              : earlier.then(change);
        }
        return s.copyWith(
          unsynced: [
            for (final key in s.unsynced)
              if (!keys.contains(key)) key,
          ],
          pending: [
            for (final key in s.pending)
              if (!keys.contains(key)) key,
          ],
          changes: changes,
        );
      });
      final local = store;
      if (local is BatchLinkStore) {
        await local.writeAll(remove: keys);
      } else {
        for (final key in keys) {
          await local.delete(key);
        }
      }
      return links;
    });
    if (deleted.isNotEmpty) unawaited(_syncSoon());
    return deleted.length;
  }

  /// Changes the links of [normalizedUrls] and starts a sync that it does
  /// not wait for (GH126-AC2). A key of no link is skipped, and [change]
  /// can give the same link back. All changes go into the sync state with
  /// one write, before the store has them, so a stop in between still sends
  /// them. Returns the count of changed links. Do not call it while holding
  /// the store lock.
  Future<int> changeAll(
    Iterable<String> normalizedUrls,
    Link Function(Link link, DateTime at) change,
  ) async {
    final at = _clock().toUtc();
    final changed = await _storeLock.run(() async {
      final stored = await _findAll(normalizedUrls.toSet());
      final links = <Link>[];
      final pending = <String, PendingChange>{};
      for (final before in stored.values) {
        final after = change(before, at);
        final fields = _changedFields(before, after, at);
        if (fields == const PendingChange()) continue;
        links.add(after);
        pending[before.normalizedUrl] = fields;
      }
      if (links.isEmpty) return 0;
      await _mutate(
        (s) async => s.copyWith(
          unsynced: [
            for (final key in s.unsynced)
              if (!pending.containsKey(key)) key,
          ],
          changes: {
            ...s.changes,
            for (final MapEntry(:key, :value) in pending.entries)
              key: s.changes[key]?.then(value) ?? value,
          },
        ),
      );
      final local = store;
      if (local is BatchLinkStore) {
        await local.writeAll(put: links);
      } else {
        for (final link in links) {
          await local.update(link);
        }
      }
      return links.length;
    });
    if (changed > 0) unawaited(_syncSoon());
    return changed;
  }

  /// The fields that differ between [before] and [after], with the time
  /// [at].
  static PendingChange _changedFields(Link before, Link after, DateTime at) =>
      PendingChange(
        readChangedAt: before.readAt == after.readAt ? null : at,
        archivedChangedAt: before.archivedAt == after.archivedAt ? null : at,
        tagsChangedAt: _sameTags(before.tags, after.tags) ? null : at,
        favoriteChangedAt: before.favorite == after.favorite ? null : at,
      );

  Future<void> _record(
    String key,
    PendingChange change, {
    required bool sync,
  }) async {
    try {
      await _mutate((s) async {
        final earlier = s.changes[key];
        return s.copyWith(
          unsynced: _without(s.unsynced, key),
          pending: change.isDelete
              ? [
                  for (final k in s.pending)
                    if (k != key) k,
                ]
              : null,
          changes: {
            ...s.changes,
            key: earlier == null ? change : earlier.then(change),
          },
        );
      });
    } on Object {
      // The next reset sends the link as it is stored.
    }
    if (sync) unawaited(_syncSoon());
  }

  /// Resets the state for a new server URL, or clears it when sync is
  /// turned off ([next] is null), then syncs. Never throws.
  ///
  /// Clearing lets the user start over with the same URL: turn sync off,
  /// then save the settings again.
  Future<void> settingsChanged(SyncSettings? next) async {
    try {
      if (next == null) {
        await _serial(state.clear);
      } else {
        await _resetFor(next);
      }
    } on Object {
      // The next run resets again.
    }
    await requestSync();
  }

  Future<SyncView> view() => readSyncView(settings, state);

  Future<void>? _running;
  Future<void>? _queued;
  Timer? _waitTimer;
  DateTime? _waitingSince;
  Completer<void>? _waiting;

  /// Starts a run at once, or one more run after the current one. A save
  /// or a change that waits for its sync joins this run (GH38-AC10). The
  /// future ends when the run that covers this request ends. Never throws.
  Future<void> requestSync() {
    final waiting = _waiting;
    _stopWaiting();
    final run = _request();
    waiting?.complete(run);
    return run;
  }

  /// Syncs after [syncDelay] with no other save or change, but at most
  /// [maxSyncDelay] after the first one that waits (GH38-AC10). The future
  /// ends when the run that covers it ends. Never throws.
  Future<void> _syncSoon() {
    final now = _clock();
    final since = _waitingSince ??= now;
    final left = maxSyncDelay - now.difference(since);
    final wait = left < syncDelay ? left : syncDelay;
    _waitTimer?.cancel();
    _waitTimer = _timer(wait.isNegative ? Duration.zero : wait, requestSync);
    return (_waiting ??= Completer<void>()).future;
  }

  void _stopWaiting() {
    _waitTimer?.cancel();
    _waitTimer = null;
    _waitingSince = null;
    _waiting = null;
  }

  Future<void> _request() {
    final running = _running;
    if (running == null) return _running = _runAndRelease();
    return _queued ??= running.then((_) {
      _queued = null;
      return _request();
    });
  }

  Future<void> _runAndRelease() async {
    try {
      await _run();
    } on Object {
      // _run records its errors. A storage error here has nowhere to go.
    } finally {
      _running = null;
    }
  }

  Future<void> _run() async {
    final current = await settings.read();
    if (current == null) return;
    await _resetFor(current);
    // Each write below checks that the state still belongs to this server.
    // The settings can change while the run waits on the network; then the
    // new server's state must stay as the reset left it (M5-AC4).
    bool ours(SyncState s) => s.serverUrl == current.serverUrl;
    final snapshot = await state.read();
    if (!ours(snapshot)) return;
    final retryAt = snapshot.retryAt;
    final now = _clock();
    // A planned try more than maxRetryWait ahead cannot come from a 429 of
    // this clock: the clock moved back, or the value is not valid. It does
    // not block the sync.
    if (retryAt != null &&
        now.isBefore(retryAt) &&
        retryAt.difference(now) <= maxRetryWait) {
      // Wait for the planned try. Plan it again: a restarted worker lost
      // its timer.
      _planRetry(retryAt.difference(now));
      return;
    }
    ({SyncBackend backend, void Function() close})? opened;
    final created = <String>[];
    try {
      opened = open(current);
      final keys = <String>{...snapshot.pending, ...snapshot.changes.keys};
      // Tombstones go first. A delete that makes room in a full account
      // then reaches the server before, or with, the links that need the
      // room (GH40-AC17).
      final deletes = <LinkState>[];
      final live = <LinkState>[];
      final locals = await _findAll(keys);
      for (final key in keys) {
        final mine = _localState(snapshot.changes[key], locals[key]);
        if (mine != null) (mine.isDeleted ? deletes : live).add(mine);
      }
      final outgoing = [...deletes, ...live];
      final (:merged, :refused) = await _pushAll(opened.backend, outgoing);
      // Sent work is done, unless the user changed the link again meanwhile.
      await _mutate((s) async {
        if (!ours(s)) return s;
        final pending = [
          for (final key in s.pending)
            if (!snapshot.pending.contains(key)) key,
        ];
        final changes = {
          for (final entry in s.changes.entries)
            if (snapshot.changes[entry.key] != entry.value)
              entry.key: entry.value,
        };
        return s.copyWith(
          pending: pending,
          changes: changes,
          // A refused change leaves the queue with the sent work. The link
          // stays here, and the popup counts it (GH38-AC13). A change made
          // meanwhile is still queued, so it is not counted.
          unsynced: [
            ...s.unsynced,
            for (final key in refused)
              if (!s.unsynced.contains(key) &&
                  !pending.contains(key) &&
                  !changes.containsKey(key))
                key,
          ],
        );
      });
      created.addAll(await _applyAll(merged));
      if (!ours(await state.read())) return;
      final pulledCursor = await _pullPages(
        opened.backend,
        snapshot.cursor,
        created,
        ours,
      );
      await _mutate(
        (s) async => ours(s)
            ? s.copyWith(
                cursor: pulledCursor,
                clearCursor: pulledCursor == null,
                syncedAt: _clock().toUtc(),
                clearError: true,
                clearRetry: true,
              )
            // The server changed during the pull: links that came from the
            // old server are new here, so the new server needs them too.
            : s.copyWith(
                pending: [
                  ...s.pending,
                  for (final key in created)
                    if (!s.pending.contains(key)) key,
                ],
              ),
      );
    } on Object catch (error) {
      if (error is ServerpodClientHttpException && error.statusCode == 429) {
        // The exe.dev proxy or the M9 guard: wait, and keep every change.
        Duration? wait;
        await _mutate((s) async {
          if (!ours(s)) return s;
          wait = retryWait(s.retries, _random);
          return s.copyWith(
            clearError: true,
            retryAt: _clock().toUtc().add(wait!),
            retries: s.retries + 1,
          );
        });
        if (wait != null) _planRetry(wait!);
      } else {
        // Not a 429: the error shows, and the 429 count starts again.
        await _mutate(
          (s) async => ours(s)
              ? s.copyWith(error: describeSyncError(error), clearRetry: true)
              : s,
        );
      }
    } finally {
      opened?.close();
    }
  }

  /// Sends [states] in chunks of at most [pushChunk] (GH38-AC12). When
  /// the server refuses a chunk with [InvalidUpdateRequest], each half goes
  /// again, until the refused single states are found. Returns the merged
  /// states, and the keys of the refused ones. Any other error ends the
  /// push and drops nothing (GH38-AC14).
  static Future<({List<LinkState> merged, List<String> refused})> _pushAll(
    SyncBackend backend,
    List<LinkState> states,
  ) async {
    final merged = <LinkState>[];
    final refused = <String>[];
    Future<void> send(List<LinkState> part) async {
      try {
        merged.addAll(await backend.pushStates(part));
      } on InvalidUpdateRequest {
        if (part.length == 1) {
          refused.add(part.single.key);
          return;
        }
        final half = part.length ~/ 2;
        await send(part.sublist(0, half));
        await send(part.sublist(half));
      }
    }

    for (var start = 0; start < states.length; start += pushChunk) {
      await send(states.sublist(start, min(start + pushChunk, states.length)));
    }
    return (merged: merged, refused: refused);
  }

  /// The most states in one chunk of a push: the server's `update` limit.
  static const pushChunk = ServerpodSyncBackend.maxSaveBatch;

  /// The wait after [retries] `429` answers in a row: a random time from 0
  /// to `min(maxRetryWait, firstRetryWait × 2^retries)`, "full jitter"
  /// (GH38-AC8). No client can read `Retry-After`, so every `429` gets it.
  static Duration retryWait(int retries, Random random) {
    final limit = retries >= 8
        ? maxRetryWait
        : firstRetryWait * pow(2, retries).toInt();
    final capped = limit > maxRetryWait ? maxRetryWait : limit;
    return Duration(
      milliseconds: (random.nextDouble() * capped.inMilliseconds).floor(),
    );
  }

  void _planRetry(Duration wait) {
    _retryTimer?.cancel();
    _retryTimer = null;
    final alarm = retryAlarm;
    if (alarm != null && wait > maxRetryTimer) {
      alarm(wait);
    } else {
      _retryTimer = _timer(wait, requestSync);
    }
  }

  /// The most states of one batch of [_applyAll] (GH-76).
  static const applyBatch = 500;

  /// The local links of [keys]: in batches of [applyBatch] with a
  /// [BatchLinkStore] (GH-76), else one find for each key.
  Future<Map<String, Link>> _findAll(Iterable<String> keys) async {
    final all = keys.toList();
    final local = store;
    if (local is! BatchLinkStore) {
      return {for (final key in all) key: ?await local.find(key)};
    }
    final found = <String, Link>{};
    for (var start = 0; start < all.length; start += applyBatch) {
      found.addAll(
        await local.findAll(
          all.sublist(start, min(start + applyBatch, all.length)),
        ),
      );
    }
    return found;
  }

  /// Applies merged or pulled [states] to the local store, and returns the
  /// keys of the links it created. A [BatchLinkStore] gets batches of
  /// [applyBatch] (GH76-AC5): each with one read of the sync state, one
  /// store read, at most one store write, and at most one sync state
  /// write. Each state is applied as [_apply] does (GH76-AC6).
  Future<List<String>> _applyAll(List<LinkState> states) async {
    final local = store;
    final created = <String>[];
    if (local is! BatchLinkStore) {
      for (final result in states) {
        if (await _apply(result)) created.add(result.key);
      }
      return created;
    }
    for (var start = 0; start < states.length; start += applyBatch) {
      final batch = states.sublist(
        start,
        min(start + applyBatch, states.length),
      );
      created.addAll(await _applyBatch(local, batch));
    }
    return created;
  }

  Future<List<String>> _applyBatch(
    BatchLinkStore local,
    List<LinkState> batch,
  ) => _storeLock.run(() async {
    final current = await state.read();
    final links = await local.findAll([for (final s in batch) s.key]);
    final put = <String, Link>{};
    final remove = <String>{};
    final created = <String>[];
    final inSync = <String>{};
    for (final incoming in batch) {
      final key = incoming.key;
      final result = _resultOf(incoming, current, links[key]);
      if (current.unsynced.contains(key)) inSync.add(key);
      if (result.isDeleted) {
        if (links.remove(key) != null) remove.add(key);
        put.remove(key);
        continue;
      }
      if (links[key] == null) created.add(key);
      if (links[key] != result.link) put[key] = result.link;
      links[key] = result.link;
      remove.remove(key);
    }
    if (inSync.isNotEmpty) {
      await _mutate(
        (s) async => s.copyWith(
          unsynced: [
            for (final key in s.unsynced)
              if (!inSync.contains(key)) key,
          ],
        ),
      );
    }
    await local.writeAll(put: put.values, remove: remove);
    return created;
  });

  /// The state that [incoming] leaves on a key whose local link is
  /// [local], as [_apply] decides it.
  LinkState _resultOf(LinkState incoming, SyncState current, Link? local) {
    final key = incoming.key;
    final change = current.changes[key];
    final mine = _localState(change, local);
    if (mine == null) return incoming;
    if (change == null && !current.pending.contains(key)) return incoming;
    return mergeLinkStates(mine, incoming);
  }

  /// Applies a merged or pulled [incoming] state to the local store
  /// (M11-AC17). Returns whether it created a local link.
  ///
  /// A key with no unsent local work takes the server's state. A key with
  /// unsent work merges it with the local state, so a later local change
  /// and a save after a delete are kept.
  ///
  /// It runs inside the store lock, so a popup change is never written
  /// between the read of the local link and the write of the result.
  Future<bool> _apply(LinkState incoming) => _storeLock.run(() async {
    final key = incoming.key;
    final current = await state.read();
    final change = current.changes[key];
    final local = await store.find(key);
    final mine = _localState(change, local);
    final LinkState result;
    if (mine == null) {
      result = incoming;
    } else if (change == null && !current.pending.contains(key)) {
      result = incoming;
    } else {
      result = mergeLinkStates(mine, incoming);
    }
    // The link now holds what the server sent, so it is in sync again: a
    // refused change of it no longer counts (GH38-AC13). For a refused
    // delete, this is the only way back: the deleted link has nothing to
    // change.
    if (current.unsynced.contains(key)) {
      await _mutate(
        (s) async => s.copyWith(unsynced: _without(s.unsynced, key)),
      );
    }
    if (result.isDeleted) {
      if (local != null) await store.delete(key);
      return false;
    }
    if (local == null) {
      return (await store.save(result.link)).created;
    }
    if (local != result.link) await store.update(result.link);
    return false;
  });

  /// The state of the unsent local work on a link: the tombstone of a
  /// delete, or [local] with its change times. A local link saved after
  /// the delete wins over the delete (M11-AC2). Null when there is
  /// nothing local.
  static LinkState? _localState(PendingChange? change, Link? local) {
    if (change != null && change.isDelete) {
      final savedAgain =
          local != null && local.savedAt.isAfter(change.deletedAt!);
      return savedAgain ? LinkState.created(local) : change.tombstone();
    }
    if (local == null) return null;
    return (change ?? const PendingChange()).stateOf(local);
  }

  /// Pulls changes from [cursor]. When the server refuses the cursor, as
  /// after a database reset (M4-AC11), it pulls everything again. Applying
  /// a state twice changes nothing, so this is safe.
  /// Pulls change pages from [since] and applies each page when it comes
  /// (GH76-AC9). After each page that more pages follow, it saves the
  /// cursor of that page, so a worker that stops continues there. Adds the
  /// keys of the links it creates to [created], and returns the last
  /// cursor. A cursor that the server refuses starts over from the start,
  /// as before (M4-AC11). It stops early when the state is no longer
  /// [ours].
  ///
  /// Throws [StateError] when a page says more follow but returns a cursor
  /// the loop already saw, as `pullAllChanges` does.
  Future<String?> _pullPages(
    SyncBackend backend,
    String? since,
    List<String> created,
    bool Function(SyncState) ours,
  ) async {
    var cursor = since;
    final seen = <String?>{since};
    var first = true;
    while (true) {
      final StatePage page;
      try {
        page = await backend.pullChanges(cursor);
      } on InvalidListRequest {
        if (!first || cursor == null) rethrow;
        cursor = null;
        seen
          ..clear()
          ..add(null);
        continue;
      } finally {
        first = false;
      }
      created.addAll(await _applyAll(page.states));
      if (page.hasMore && !seen.add(page.cursor)) {
        throw StateError(
          'The backend says more pages follow, but it returned cursor '
          '${page.cursor} again.',
        );
      }
      cursor = page.cursor;
      if (!page.hasMore) return cursor;
      var stillOurs = true;
      final next = cursor;
      await _mutate((s) async {
        if (!ours(s)) {
          stillOurs = false;
          return s;
        }
        return s.copyWith(cursor: next);
      });
      if (!stillOurs) return cursor;
    }
  }

  /// When the state belongs to another server, starts over: every local
  /// link is to push, and the cursor is gone (M5-AC4). Unsent changes and
  /// deletes stay, so the new server gets them too (M11-AC18).
  ///
  /// A state from before M11 has no changes: those versions kept read and
  /// archive changes only here. Then every local link is to push once, so
  /// the server merges those fields instead of replacing them (M11-AC18).
  Future<void> _resetFor(SyncSettings next) => _mutate((s) async {
    if (s.serverUrl == next.serverUrl) {
      if (s.tracksChanges) return s;
      final links = await store.list(includeArchived: true);
      return s.copyWith(
        tracksChanges: true,
        pending: [
          ...s.pending,
          for (final link in links.reversed)
            if (!s.pending.contains(link.normalizedUrl)) link.normalizedUrl,
        ],
      );
    }
    final links = await store.list(includeArchived: true);
    return SyncState(
      serverUrl: next.serverUrl,
      pending: [for (final link in links.reversed) link.normalizedUrl],
      changes: s.changes,
    );
  });

  /// The end of the chain that runs state changes one at a time.
  Future<void> _tail = Future.value();

  /// Reads, changes, and writes the state as one step, after every earlier
  /// change, so a run never undoes a key that a save added meanwhile.
  Future<SyncState> _mutate(Future<SyncState> Function(SyncState) change) =>
      _serial(() async {
        final next = await change(await state.read());
        await state.write(next);
        return next;
      });

  /// Runs [step] after every earlier state change.
  Future<T> _serial<T>(Future<T> Function() step) {
    final result = _tail.then((_) => step());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}

bool _sameTags(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// [keys] without [key], or null when [key] is not in it.
List<String>? _without(List<String> keys, String key) => keys.contains(key)
    ? [
        for (final k in keys)
          if (k != key) k,
      ]
    : null;
