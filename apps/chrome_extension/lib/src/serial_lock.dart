/// Runs steps one at a time, in the order they arrive (M11-AC17).
///
/// The worker shares one lock between the popup commands and the sync, so a
/// state from the server never overwrites a change the popup is writing.
final class SerialLock {
  Future<void> _tail = Future.value();

  /// Runs [step] after every earlier step has ended. A failed step does not
  /// stop later steps.
  Future<T> run<T>(Future<T> Function() step) {
    final result = _tail.then((_) => step());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
