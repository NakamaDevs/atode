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
