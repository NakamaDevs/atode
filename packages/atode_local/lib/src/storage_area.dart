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
