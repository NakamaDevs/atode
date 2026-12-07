import 'package:atode_client/atode_client.dart' show ServerpodClientException;
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';
import 'sync_settings.dart';

/// What the popup shows about sync (M5-AC7).
typedef SyncView = ({bool on, DateTime? syncedAt, String? error});

/// A backend for [SyncSettings], and how to release it.
typedef OpenBackend = ({SyncBackend backend, void Function() close}) Function(
  SyncSettings settings,
);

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

  /// Resets the state for a new server URL, then syncs. Never throws.
  Future<void> settingsChanged(SyncSettings? next) async {
    if (next != null) {
      try {
        await _resetFor(next);
      } on Object {
        // The next run resets again.
      }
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
    final snapshot = await state.read();
    ({SyncBackend backend, void Function() close})? opened;
    try {
      opened = open(current);
      final links = [
        for (final key in snapshot.pending) ?await store.find(key),
      ];
      if (links.isNotEmpty) await opened.backend.push(links);
      final sent = snapshot.pending.toSet();
      await _mutate(
        (s) async => s.copyWith(
          pending: [
            for (final key in s.pending)
              if (!sent.contains(key)) key,
          ],
        ),
      );
      final pulled = await pullAll(opened.backend, since: snapshot.cursor);
      for (final link in pulled.links) {
        await store.save(link);
      }
      await _mutate(
        (s) async => s.serverUrl != current.serverUrl
            ? s
            : s.copyWith(
                cursor: pulled.cursor,
                clearCursor: pulled.cursor == null,
                syncedAt: _clock().toUtc(),
                clearError: true,
              ),
      );
    } on Object catch (error) {
      await _mutate((s) async => s.copyWith(error: describeSyncError(error)));
    } finally {
      opened?.close();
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
  Future<SyncState> _mutate(Future<SyncState> Function(SyncState) change) {
    final result = _tail.then((_) async {
      final next = await change(await state.read());
      await state.write(next);
      return next;
    });
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
