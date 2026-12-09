/// A key-value store of JSON values, such as `chrome.storage.local` or a
/// folder of JSON files.
///
/// Values are JSON-like: null, bool, num, String, List, or Map with String
/// keys. Every call is asynchronous.
///
/// This is the interface of the Chrome extension, so the shared package of
/// #17 can replace this folder with no change to the stored data.
abstract interface class StorageArea {
  /// Returns the value stored for [key], or null when there is none.
  Future<Object?> get(String key);

  /// Stores [value] for [key], replacing any earlier value.
  Future<void> set(String key, Object? value);

  /// Removes [key] and its value. Removing a missing key does nothing.
  Future<void> remove(String key);
}

/// Runs steps one at a time, in the order they arrive.
///
/// The sync run and the commands share one lock, so a state from the server
/// never overwrites a change that a command is writing. The CLI gives a lock
/// that also holds a file lock, so two `atode` processes take turns.
abstract interface class StepLock {
  /// Runs [step] after every earlier step has ended. A failed step does not
  /// stop later steps. A step must not call [run] again.
  Future<T> run<T>(Future<T> Function() step);
}

/// A [StepLock] inside one process.
final class SerialLock implements StepLock {
  Future<void> _tail = Future.value();

  @override
  Future<T> run<T>(Future<T> Function() step) {
    final result = _tail.then((_) => step());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
