import 'package:atode_sync/atode_sync.dart';

/// A [SyncBackend] in memory that merges states as the server does and keeps
/// them in change order.
final class FakeServer implements SyncBackend {
  final states = <String, LinkState>{};

  /// The keys in the order they last changed.
  final log = <String>[];

  /// Each `pushStates` call, as the keys it carried.
  final pushes = <List<String>>[];

  /// Each `pullChanges` call, as its cursor.
  final pulls = <String?>[];

  /// Errors that the next calls throw, first one first.
  final failures = <Object>[];

  /// A cursor that `pullChanges` refuses with [refusal].
  /// Runs one time, after the next push is stored and before its answer
  /// returns: the place where another process can do its work.
  Future<void> Function()? afterPush;

  String? refusedCursor;
  Object? refusal;

  /// The most states of one `pullChanges` answer, or null for all.
  int? pageSize;

  int get calls => pushes.length + pulls.length;

  /// Stores [state] as another client would.
  void put(LinkState state) {
    final stored = states[state.key];
    states[state.key] = stored == null ? state : mergeLinkStates(stored, state);
    log.add(state.key);
  }

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> incoming) async {
    final list = incoming.toList();
    pushes.add([for (final state in list) state.key]);
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final answer = [
      for (final state in list)
        () {
          put(state);
          return states[state.key]!;
        }(),
    ];
    final hook = afterPush;
    afterPush = null;
    if (hook != null) await hook();
    return answer;
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    pulls.add(cursor);
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (cursor != null && cursor == refusedCursor) throw refusal!;
    final from = cursor == null ? 0 : int.parse(cursor);
    final size = pageSize;
    final entries = size == null
        ? log.skip(from).toList()
        : log.skip(from).take(size).toList();
    final keys = <String>{...entries};
    final next = from + entries.length;
    return StatePage(
      states: [for (final key in keys) states[key]!],
      cursor: '$next',
      hasMore: next < log.length,
    );
  }

  @override
  Future<void> push(Iterable<Object?> links) =>
      throw UnsupportedError('The CLI sends states.');

  @override
  Future<SyncPage> pull(String? cursor) =>
      throw UnsupportedError('The CLI pulls changes.');
}
