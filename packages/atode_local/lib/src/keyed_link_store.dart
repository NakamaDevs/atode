import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'batch_link_store.dart';
import 'link_match.dart';
import 'paged_link_store.dart';
import 'storage_area.dart';
import 'storage_area_link_store.dart';

/// A [LinkStore] that keeps each link under its own key of a
/// [KeyedStorageArea] (GH-76).
///
/// The key is [keyPrefix] and the normalized url, and the value is
/// `Link.toJson`. A change of one link writes only that key, so the store
/// stays fast with 150,000 links. The first call moves the links of the
/// old single value, [StorageAreaLinkStore.storageKey], to their own keys;
/// every other call waits for it. Calls run one after another, so
/// overlapping saves cannot lose a write. An entry that `Link.fromJson`
/// rejects is left out of reads and kept as it is.
final class KeyedLinkStore implements BatchLinkStore, PagedLinkStore {
  /// With [moveOldValue] false, the store never moves the old value: it
  /// reads it too, in [list] and [find]. The popup uses that, so only the
  /// worker writes, and the popup still shows every link before the move.
  KeyedLinkStore(this.area, {this.moveOldValue = true});

  /// Whether this store moves the old single value to its own keys.
  final bool moveOldValue;

  /// The start of the key of each link.
  static const keyPrefix = 'atode.link/';

  /// The most keys of one write while the old value moves.
  static const moveBatch = 500;

  final KeyedStorageArea area;
  Future<void> _tail = Future.value();
  bool _moved = false;

  static String _key(String normalizedUrl) => '$keyPrefix$normalizedUrl';

  /// Runs [operation] after every call that started before it, and after
  /// the move of the old value.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) async {
      if (moveOldValue && !_moved) {
        await _moveOldValue();
        _moved = true;
      }
      return operation();
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Moves the old single value, if there is one, and returns. The worker
  /// calls it when it starts (GH76-AC8).
  Future<void> ready() => _serial(() async {});

  /// The readable links of the old single value, for a store that does not
  /// move it. Empty when it moved.
  Future<Map<String, Link>> _oldLinks() async {
    if (moveOldValue) return {};
    final old = await area.get(StorageAreaLinkStore.storageKey);
    if (old is! Map) return {};
    return {
      for (final entry in old.entries) '${entry.key}': ?_decode(entry.value),
    };
  }

  /// Moves the entries of the old single value to their own keys, in
  /// writes of [moveBatch], then removes the old value (GH76-AC3). If it
  /// stops before the end, the next start moves the rest. An entry whose
  /// link already has its own key does not move.
  Future<void> _moveOldValue() async {
    final old = await area.get(StorageAreaLinkStore.storageKey);
    if (old == null) return;
    if (old is! Map) {
      throw FormatException(
        'The stored value of "${StorageAreaLinkStore.storageKey}" is not a '
        'JSON object.',
      );
    }
    final entries = old.entries.toList();
    for (var start = 0; start < entries.length; start += moveBatch) {
      final end = start + moveBatch < entries.length
          ? start + moveBatch
          : entries.length;
      final batch = {
        for (final entry in entries.sublist(start, end))
          _key('${entry.key}'): entry.value,
      };
      // A link that has its own key is the newer one (GH77-AC49): an
      // earlier move stored it, or an older program wrote the old value
      // again after the move.
      final stored = await area.getMany(batch.keys);
      batch.removeWhere((key, _) => stored[key] != null);
      if (batch.isNotEmpty) await area.setMany(batch);
    }
    await area.remove(StorageAreaLinkStore.storageKey);
  }

  /// The link of a stored [value], or null when it is missing or
  /// unreadable.
  static Link? _decode(Object? value) {
    if (value is! Map) return null;
    try {
      return Link.fromJson({
        for (final entry in value.entries) '${entry.key}': entry.value,
      });
    } on FormatException {
      return null;
    }
  }

  @override
  Future<SaveResult> save(Link link) => _serial(() async {
    final key = _key(link.normalizedUrl);
    final value = await area.get(key);
    final existing = _decode(value);
    if (existing != null) return SaveResult(link: existing, created: false);
    if (value != null) {
      // Keep an unreadable entry (M3-AC3). The caller reports the save as
      // failed.
      throw FormatException(
        'The stored entry for ${link.normalizedUrl} is unreadable.',
      );
    }
    await area.set(key, link.toJson());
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
      final area = this.area;
      if (area is PartitionedStorageArea && moveOldValue) {
        final all = await _cachedList(area);
        final links = includeArchived
            ? all
            : [
                for (final link in all)
                  if (!link.isArchived) link,
              ];
        return List.unmodifiable(
          limit == null || limit >= links.length ? links : links.take(limit),
        );
      }
      final byKey = await _oldLinks();
      for (final entry in (await area.getPrefixed(keyPrefix)).entries) {
        if (_decode(entry.value) case final link?) {
          byKey[entry.key.substring(keyPrefix.length)] = link;
        }
      }
      final links = [
        for (final link in byKey.values)
          if (includeArchived || !link.isArchived) link,
      ]..sort(compareForList);
      return List.unmodifiable(
        limit == null || limit >= links.length ? links : links.take(limit),
      );
    });
  }

  /// A view of the links, from the index of the area when it has one
  /// (GH-108). Another area, such as one in memory, reads every link.
  @override
  Future<LinkSnapshot> snapshot(LinkView view) async {
    final area = this.area;
    if (area is LinkCatalogArea && moveOldValue) {
      return _serial(() => area.linkSnapshot(view));
    }
    return MemoryLinkSnapshot([
      for (final link in await list(includeArchived: true))
        if (view.has(isRead: link.isRead, isArchived: link.isArchived)) link,
    ]);
  }

  /// The links of [view] that [match] accepts (GH-95). With the index of the
  /// area, it decodes no link: [LinkSnapshot.read] decodes the links of its
  /// page.
  Future<LinkSnapshot> matching(LinkView view, LinkMatch match) async =>
      (await snapshot(view)).matching(match);

  /// The readable links of each partition, with the stamp that the
  /// partition had when the store read it (GH77-AC56).
  final _partitions = <int, ({String? stamp, List<Link> links})>{};

  /// Every readable link in list order, from [_partitions].
  List<Link>? _sorted;

  /// Every readable link in list order. It reads only the partitions that
  /// changed since the last list, also when another process changed them
  /// (GH77-AC57). The first call reads each partition.
  Future<List<Link>> _cachedList(PartitionedStorageArea area) async {
    var changed = _sorted == null;
    for (var partition = 0; partition < area.partitionCount; partition++) {
      final known = _partitions[partition];
      // The first list reads each partition with no check before it.
      if (known != null) {
        final stamp = await area.partitionStamp(partition);
        if (known.stamp == stamp) continue;
        if (stamp == null) {
          _partitions[partition] = (stamp: null, links: const []);
          changed = changed || known.links.isNotEmpty;
          continue;
        }
      }
      final read = await area.readPartition(partition);
      _partitions[partition] = (
        stamp: read.stamp,
        links: [
          for (final entry in read.values.entries)
            if (entry.key.startsWith(keyPrefix)) ?_decode(entry.value),
        ],
      );
      changed = true;
    }
    if (changed) {
      _sorted = [for (final partition in _partitions.values) ...partition.links]
        ..sort(compareForList);
    }
    return _sorted!;
  }

  @override
  Future<Link?> find(String normalizedUrl) => _serial(
    () async =>
        _decode(await area.get(_key(normalizedUrl))) ??
        (await _oldLinks())[normalizedUrl],
  );

  @override
  Future<void> update(Link link) => _serial(() async {
    final key = _key(link.normalizedUrl);
    if (_decode(await area.get(key)) == null) {
      throw LinkNotFoundException(link.normalizedUrl);
    }
    await area.set(key, link.toJson());
  });

  @override
  Future<bool> delete(String normalizedUrl) => _serial(() async {
    final key = _key(normalizedUrl);
    if (_decode(await area.get(key)) == null) return false;
    await area.remove(key);
    return true;
  });

  /// Removes the links stored for [normalizedUrls] with one read and at
  /// most one write (GH69-AC1). Returns the keys that had a link.
  Future<Set<String>> deleteAll(Iterable<String> normalizedUrls) =>
      _serial(() async {
        final found = await _findAll(normalizedUrls);
        if (found.isNotEmpty) {
          await area.removeMany([for (final key in found.keys) _key(key)]);
        }
        return found.keys.toSet();
      });

  @override
  Future<Map<String, Link>> findAll(Iterable<String> normalizedUrls) =>
      _serial(() => _findAll(normalizedUrls));

  Future<Map<String, Link>> _findAll(Iterable<String> normalizedUrls) async {
    final keys = normalizedUrls.toList();
    if (keys.isEmpty) return {};
    final values = await area.getMany([for (final key in keys) _key(key)]);
    return {for (final key in keys) key: ?_decode(values[_key(key)])};
  }

  @override
  Future<void> writeAll({
    Iterable<Link> put = const [],
    Iterable<String> remove = const [],
  }) => _serial(() async {
    final puts = {
      for (final link in put) _key(link.normalizedUrl): link.toJson(),
    };
    final removes = [for (final key in remove) _key(key)];
    if (puts.isNotEmpty) await area.setMany(puts);
    if (removes.isNotEmpty) await area.removeMany(removes);
  });
}
