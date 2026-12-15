import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';

// PendingChange, SyncState, and SyncStateStore keep the JSON of the Chrome
// extension's LinkSyncer (apps/chrome_extension/lib/src/link_syncer.dart),
// so the shared package of #17 can read a CLI profile.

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

/// The sync state of one profile, stored under [SyncStateStore.key].
final class SyncState {
  const SyncState({
    this.serverUrl,
    this.cursor,
    this.pending = const [],
    this.changes = const {},
    this.syncedAt,
    this.error,
    this.retryAt,
    this.retries = 0,
    this.attributes = const {},
    this.attributesWait = false,
  });

  /// The server this state belongs to. A different URL resets it.
  final String? serverUrl;

  /// The pull cursor, or null to pull everything.
  final String? cursor;

  /// Normalized urls of local links still to push, oldest first.
  final List<String> pending;

  /// Unsent local changes and deletes, by normalized url (M11-AC15).
  final Map<String, PendingChange> changes;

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

  /// The unsent values of the `atode` namespace, by normalized url: the
  /// last value of each link (GH73-AC17).
  final Map<String, Map<String, Object?>> attributes;

  /// Whether the server did not know `putAttributes` in the last run, so
  /// [attributes] wait for a newer server (GH73-AC20).
  final bool attributesWait;

  SyncState copyWith({
    String? serverUrl,
    String? cursor,
    bool clearCursor = false,
    List<String>? pending,
    Map<String, PendingChange>? changes,
    DateTime? syncedAt,
    String? error,
    bool clearError = false,
    DateTime? retryAt,
    int? retries,
    bool clearRetry = false,
    Map<String, Map<String, Object?>>? attributes,
    bool? attributesWait,
  }) => SyncState(
    serverUrl: serverUrl ?? this.serverUrl,
    cursor: clearCursor ? null : cursor ?? this.cursor,
    pending: pending ?? this.pending,
    changes: changes ?? this.changes,
    syncedAt: syncedAt ?? this.syncedAt,
    error: clearError ? null : error ?? this.error,
    retryAt: clearRetry ? null : retryAt ?? this.retryAt,
    retries: clearRetry ? 0 : retries ?? this.retries,
    attributes: attributes ?? this.attributes,
    attributesWait: attributesWait ?? this.attributesWait,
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
    // Only when set, so the JSON stays that of the extension (GH34-AC9).
    if (attributes.isNotEmpty) 'attributes': attributes,
    if (attributesWait) 'attributesWait': true,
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
    final attributes = json['attributes'];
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
      syncedAt: syncedAt == null ? null : DateTime.tryParse(syncedAt)?.toUtc(),
      error: text('error'),
      retryAt: retryAt == null ? null : DateTime.tryParse(retryAt)?.toUtc(),
      retries: retries is int && retries > 0 ? retries : 0,
      attributes: attributes is Map
          ? Map.unmodifiable({
              for (final entry in attributes.entries)
                if (entry.key is String && entry.value is Map)
                  entry.key as String: Map<String, Object?>.unmodifiable({
                    for (final field in (entry.value as Map).entries)
                      '${field.key}': field.value,
                  }),
            })
          : const <String, Map<String, Object?>>{},
      attributesWait: json['attributesWait'] == true,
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
