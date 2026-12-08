import 'package:atode_client/atode_client.dart'
    show InvalidListRequest, ServerpodClientException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';
import 'sync_settings.dart';

/// What the popup shows about sync (M5-AC7).
typedef SyncView = ({bool on, DateTime? syncedAt, String? error});

/// A backend for [SyncSettings], and how to release it.
typedef OpenBackend = ({SyncBackend backend, void Function() close}) Function(
  SyncSettings settings,
);

/// An unsent local change of one link (M11). Not built yet.
final class PendingChange {
  const PendingChange();

  DateTime? get readChangedAt => throw UnimplementedError();
  DateTime? get archivedChangedAt => throw UnimplementedError();
  DateTime? get deletedAt => throw UnimplementedError();
  Link? get link => throw UnimplementedError();
}

/// The worker's sync state, stored under [SyncStateStore.key].
final class SyncState {
  const SyncState({
    this.serverUrl,
    this.cursor,
    this.pending = const [],
    this.syncedAt,
    this.error,
  });

  /// The server this state belongs to. A different URL resets it.
  final String? serverUrl;

  /// The pull cursor, or null to pull everything.
  final String? cursor;

  /// Unsent local changes by normalized url (M11). Not built yet.
  Map<String, PendingChange> get changes => throw UnimplementedError();

  /// Normalized urls of local links still to push, oldest first.
  final List<String> pending;

  /// When the last good run ended, in UTC.
  final DateTime? syncedAt;

  /// Why the last run failed, or null after a good run. Never holds the
  /// token or a server message.
  final String? error;

  SyncState copyWith({
    String? serverUrl,
    String? cursor,
    bool clearCursor = false,
    List<String>? pending,
    DateTime? syncedAt,
    String? error,
    bool clearError = false,
  }) => SyncState(
    serverUrl: serverUrl ?? this.serverUrl,
    cursor: clearCursor ? null : cursor ?? this.cursor,
    pending: pending ?? this.pending,
    syncedAt: syncedAt ?? this.syncedAt,
    error: clearError ? null : error ?? this.error,
  );

  Map<String, Object?> toJson() => {
    'serverUrl': serverUrl,
    'cursor': cursor,
    'pending': pending,
    'syncedAt': syncedAt?.toIso8601String(),
    'error': error,
  };

  /// Reads [json], or returns an empty state when it is not valid.
  factory SyncState.fromJson(Object? json) {
    if (json is! Map) return const SyncState();
    String? text(String key) =>
        json[key] is String ? json[key] as String : null;
    final pending = json['pending'];
    final syncedAt = text('syncedAt');
    return SyncState(
      serverUrl: text('serverUrl'),
      cursor: text('cursor'),
      pending: pending is List
          ? List.unmodifiable(pending.whereType<String>())
          : const [],
      syncedAt: syncedAt == null ? null : DateTime.tryParse(syncedAt)?.toUtc(),
      error: text('error'),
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
    return (on: false, syncedAt: null, error: null);
  }
  final current = await state.read();
  return (on: true, syncedAt: current.syncedAt, error: current.error);
}

/// A short reason for a failed run. It never repeats the error text, which
/// could hold a server message.
String describeSyncError(Object error) => switch (error) {
  ServerpodClientException(statusCode: 401) => 'the server refused the token',
  ServerpodClientException(:final statusCode) when statusCode > 0 =>
    'the server answered with error $statusCode',
  FormatException() => 'the server sent a link the extension cannot read',
  InvalidListRequest() => 'the server did not accept the sync position',
  _ => 'could not reach the server',
};

/// Pushes the links saved here and pulls the links saved elsewhere
/// (M5-AC3 to M5-AC6). The worker owns it.
final class LinkSyncer {
  LinkSyncer({
    required this.store,
    required this.settings,
    required this.state,
    required this.open,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LinkStore store;
  final SyncSettingsStore settings;
  final SyncStateStore state;
  final OpenBackend open;
  final DateTime Function() _clock;

  /// Adds [normalizedUrl] to the links to push, then syncs. Never throws.
  Future<void> linkCreated(String normalizedUrl) async {
    try {
      await _mutate(
        (s) async => s.pending.contains(normalizedUrl)
            ? s
            : s.copyWith(pending: [...s.pending, normalizedUrl]),
      );
    } on Object {
      // The next reset or a later save still gets the link to the server.
    }
    await requestSync();
  }

  /// Records a local change of a link (M11). Not built yet.
  Future<void> linkChanged(Link before, Link after, DateTime at) =>
      throw UnimplementedError();

  /// Records a local delete of a link (M11). Not built yet.
  Future<void> linkDeleted(Link link, DateTime at) =>
      throw UnimplementedError();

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

  /// Starts a run, or one more run after the current one. The future ends
  /// when the run that covers this request ends. Never throws.
  Future<void> requestSync() {
    final running = _running;
    if (running == null) return _running = _runAndRelease();
    return _queued ??= running.then((_) {
      _queued = null;
      return requestSync();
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
    ({SyncBackend backend, void Function() close})? opened;
    try {
      opened = open(current);
      final links = [
        for (final key in snapshot.pending) ?await store.find(key),
      ];
      if (links.isNotEmpty) await opened.backend.push(links);
      final sent = snapshot.pending.toSet();
      await _mutate(
        (s) async => !ours(s)
            ? s
            : s.copyWith(
                pending: [
                  for (final key in s.pending)
                    if (!sent.contains(key)) key,
                ],
              ),
      );
      if (!ours(await state.read())) return;
      final pulled = await _pull(opened.backend, snapshot.cursor);
      final created = <String>[];
      for (final link in pulled.links) {
        if ((await store.save(link)).created) created.add(link.normalizedUrl);
      }
      await _mutate(
        (s) async => ours(s)
            ? s.copyWith(
                cursor: pulled.cursor,
                clearCursor: pulled.cursor == null,
                syncedAt: _clock().toUtc(),
                clearError: true,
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
      await _mutate(
        (s) async => ours(s) ? s.copyWith(error: describeSyncError(error)) : s,
      );
    } finally {
      opened?.close();
    }
  }

  /// Pulls from [cursor]. When the server refuses the cursor, as after a
  /// database reset (M4-AC11), it pulls everything again. Saving a pulled
  /// link that is already stored changes nothing, so this is safe.
  Future<PullResult> _pull(SyncBackend backend, String? cursor) async {
    if (cursor == null) return pullAll(backend);
    try {
      return await pullAll(backend, since: cursor);
    } on InvalidListRequest {
      return pullAll(backend);
    }
  }

  /// When the state belongs to another server, starts over: every local
  /// link is to push, and the cursor is gone (M5-AC4).
  Future<void> _resetFor(SyncSettings next) => _mutate((s) async {
    if (s.serverUrl == next.serverUrl) return s;
    final links = await store.list(includeArchived: true);
    return SyncState(
      serverUrl: next.serverUrl,
      pending: [for (final link in links.reversed) link.normalizedUrl],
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
