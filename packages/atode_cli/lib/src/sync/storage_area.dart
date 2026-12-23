// The storage interfaces and the link store are those of the shared
// package (#17, GH-77 Part 5), so a profile has the format of the other
// clients.
export 'package:atode_local/atode_local.dart'
    show
        KeyListArea,
        KeyedLinkStore,
        KeyedStorageArea,
        LinkSnapshot,
        LinkView,
        SessionLinks,
        StorageArea,
        UrlMatch,
        WordsMatch;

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
