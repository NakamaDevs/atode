import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';

/// A [LinkStore] that keeps every link under one key of a [StorageArea].
///
/// The stored value maps each normalized url to `Link.toJson`, under the
/// key of the Chrome extension's store. Calls run one after another in this
/// store, so overlapping saves cannot lose a write. An entry that
/// `Link.fromJson` rejects is left out of reads and kept as it is on writes.
/// A stored value that is not a JSON object makes every call throw
/// [FormatException] without a write.
///
/// [readAll] and [apply] read and write the whole value one time, so a sync
/// of many links does not read the store again for each link.
final class StorageAreaLinkStore implements LinkStore {
  StorageAreaLinkStore(this.area);

  /// The key that holds the map from normalized url to `Link.toJson`.
  static const storageKey = 'atode.links.v1';

  final StorageArea area;

  Future<void> _tail = Future.value();

  /// Runs [operation] after every call that started before it.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<_Snapshot> _read() async {
    final value = await area.get(storageKey);
    if (value == null) return _Snapshot({});
    if (value is! Map) {
      throw FormatException(
        'The stored value of "$storageKey" is not a JSON object.',
      );
    }
    return _Snapshot({
      for (final entry in value.entries) '${entry.key}': entry.value,
    });
  }

  Future<void> _write(_Snapshot snapshot) => area.set(storageKey, snapshot.raw);

  @override
  Future<SaveResult> save(Link link) => _serial(() async {
    final snapshot = await _read();
    final existing = snapshot.link(link.normalizedUrl);
    if (existing != null) return SaveResult(link: existing, created: false);
    if (snapshot.raw.containsKey(link.normalizedUrl)) {
      // An entry is there but unreadable. Keep it, so a fix to the reader
      // can still recover it. The caller reports the save as failed.
      throw FormatException(
        'The stored entry for ${link.normalizedUrl} is unreadable.',
      );
    }
    snapshot.raw[link.normalizedUrl] = link.toJson();
    await _write(snapshot);
    return SaveResult(link: link, created: true);
  });

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) {
    if (limit != null && limit < 0) {
      return Future.error(
        ArgumentError.value(limit, 'limit', 'must not be negative'),
      );
    }
    return _serial(() async {
      final links = [
        for (final link in (await _read()).links())
          if (includeArchived || !link.isArchived) link,
      ]..sort(compareForList);
      return List.unmodifiable(
        limit == null || limit >= links.length ? links : links.take(limit),
      );
    });
  }

  @override
  Future<Link?> find(String normalizedUrl) =>
      _serial(() async => (await _read()).link(normalizedUrl));

  @override
  Future<void> update(Link link) => _serial(() async {
    final snapshot = await _read();
    if (snapshot.link(link.normalizedUrl) == null) {
      throw LinkNotFoundException(link.normalizedUrl);
    }
    snapshot.raw[link.normalizedUrl] = link.toJson();
    await _write(snapshot);
  });

  @override
  Future<bool> delete(String normalizedUrl) => _serial(() async {
    final snapshot = await _read();
    if (snapshot.link(normalizedUrl) == null) return false;
    snapshot.raw.remove(normalizedUrl);
    await _write(snapshot);
    return true;
  });

  /// Every readable link, by normalized url, from one read of the store.
  Future<Map<String, Link>> readAll() => _serial(() async {
    final snapshot = await _read();
    return {for (final link in snapshot.links()) link.normalizedUrl: link};
  });

  /// Stores each link of [put], new or not, and removes each key of
  /// [remove], with one read and at most one write. A key in both is
  /// removed. An unreadable entry is replaced by a link of [put], and kept
  /// otherwise.
  Future<void> apply({
    Iterable<Link> put = const [],
    Iterable<String> remove = const [],
  }) => _serial(() async {
    final snapshot = await _read();
    var changed = false;
    for (final link in put) {
      if (snapshot.link(link.normalizedUrl) == link) continue;
      snapshot.raw[link.normalizedUrl] = link.toJson();
      changed = true;
    }
    for (final key in remove) {
      if (snapshot.link(key) == null) continue;
      snapshot.raw.remove(key);
      changed = true;
    }
    if (changed) await _write(snapshot);
  });
}

/// The stored map, with each readable entry decoded on demand.
final class _Snapshot {
  _Snapshot(this.raw);

  final Map<String, Object?> raw;

  /// Returns the link stored under [key], or null when it is missing or
  /// unreadable.
  Link? link(String key) {
    final value = raw[key];
    if (value is! Map) return null;
    try {
      return Link.fromJson({
        for (final entry in value.entries) '${entry.key}': entry.value,
      });
    } on FormatException {
      return null;
    }
  }

  Iterable<Link> links() sync* {
    for (final key in raw.keys) {
      final link = this.link(key);
      if (link != null) yield link;
    }
  }
}
