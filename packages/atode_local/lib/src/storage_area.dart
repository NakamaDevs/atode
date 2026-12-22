import 'paged_link_store.dart';

/// A key-value store of JSON values, such as `chrome.storage.local`.
///
/// Values are JSON-like: null, bool, num, String, List, or Map with String
/// keys. Every call is asynchronous.
abstract interface class StorageArea {
  /// Returns the value stored for [key], or null when there is none.
  Future<Object?> get(String key);

  /// Stores [value] for [key], replacing any earlier value.
  Future<void> set(String key, Object? value);

  /// Removes [key] and its value. Removing a missing key does nothing.
  Future<void> remove(String key);
}

/// A [StorageArea] that reads and writes many keys in one call, as
/// `chrome.storage.local` does (GH-76).
abstract interface class KeyedStorageArea implements StorageArea {
  /// The values of the [keys] that are stored. A missing key is left out.
  Future<Map<String, Object?>> getMany(Iterable<String> keys);

  /// Every stored key that starts with [prefix], with its value.
  Future<Map<String, Object?>> getPrefixed(String prefix);

  /// Stores every value of [items] for its key, in one call.
  Future<void> setMany(Map<String, Object?> items);

  /// Removes every key of [keys], in one call.
  Future<void> removeMany(Iterable<String> keys);
}

/// A [KeyedStorageArea] that can page the links under its keys from disk,
/// with no read of the full library (GH-108).
abstract interface class LinkCatalogArea implements KeyedStorageArea {
  /// The view of the links stored now. Each key is a fixed prefix and the
  /// normalized url.
  Future<LinkSnapshot> linkSnapshot(LinkView view);
}

/// A [KeyedStorageArea] that can give its keys with no value, so a caller
/// can read a large library in parts (GH-94).
abstract interface class KeyListArea implements KeyedStorageArea {
  /// Every stored key that starts with [prefix], in no order.
  Future<List<String>> keysWithPrefix(String prefix);
}

/// One read of a partition: its [stamp] at the time of the read, and each
/// key in it with its value.
typedef PartitionRead = ({String? stamp, Map<String, Object?> values});

/// A [KeyedStorageArea] that keeps a set of its keys in a fixed number of
/// partitions, such as bucket files, and can say whether a partition
/// changed (GH-77 decision 45).
///
/// `KeyedLinkStore` uses it to list a large library again without a read
/// of every link.
abstract interface class PartitionedStorageArea implements KeyedStorageArea {
  /// The number of partitions. It never changes.
  int get partitionCount;

  /// A text that changes when the content of [partition] changes, also by
  /// another process, or null when the partition has no content.
  Future<String?> partitionStamp(int partition);

  /// Each key of [partition] with its value, and the stamp that the
  /// partition had then. When the partition changed during the read, the
  /// stamp is one that [partitionStamp] never gives, so the next
  /// comparison reads again.
  Future<PartitionRead> readPartition(int partition);
}
