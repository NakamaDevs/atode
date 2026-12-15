import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'batch_link_store.dart';
import 'storage_area.dart';

/// A [LinkStore] that keeps every link under one key of a [StorageArea].
///
/// The stored value maps each normalized url to `Link.toJson`. Calls run one
/// after another in this store, so overlapping saves cannot lose a write.
/// An entry that `Link.fromJson` rejects is left out of reads and kept as it
/// is on writes. A stored value that is not a JSON object makes every call
/// throw [FormatException] without a write.
final class StorageAreaLinkStore implements BatchLinkStore {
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
      // An entry is there but unreadable. Keep it (M3-AC3), so a fix to the
      // reader can still recover it. The caller reports the save as failed.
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

  /// One read for all [normalizedUrls] (GH76-AC4).
  @override
  Future<Map<String, Link>> findAll(Iterable<String> normalizedUrls) =>
      _serial(() async {
        final snapshot = await _read();
        return {for (final key in normalizedUrls) key: ?snapshot.link(key)};
      });

  /// One read and at most one write (GH76-AC4).
  @override
  Future<void> writeAll({
    Iterable<Link> put = const [],
    Iterable<String> remove = const [],
  }) => _serial(() async {
    final puts = put.toList();
    final removes = remove.toList();
    if (puts.isEmpty && removes.isEmpty) return;
    final snapshot = await _read();
    for (final key in removes) {
      snapshot.raw.remove(key);
    }
    for (final link in puts) {
      snapshot.raw[link.normalizedUrl] = link.toJson();
    }
    await _write(snapshot);
  });

  /// Removes the links stored for [normalizedUrls] with one read and at
  /// most one write (GH69-AC1). Returns the keys that had a link. A key
  /// with no readable link is left as it is.
  Future<Set<String>> deleteAll(Iterable<String> normalizedUrls) =>
      _serial(() async {
        final snapshot = await _read();
        final removed = {
          for (final key in normalizedUrls)
            if (snapshot.link(key) != null) key,
        };
        if (removed.isEmpty) return removed;
        for (final key in removed) {
          snapshot.raw.remove(key);
        }
        await _write(snapshot);
        return removed;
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
