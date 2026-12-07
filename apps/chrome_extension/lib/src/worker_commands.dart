import 'package:atode_sync/atode_sync.dart';

import 'link_saver.dart';

/// Handles the messages the popup sends to the worker.
///
/// A message is a JSON map with a `type`:
///
/// - `save` with `tab` (`id`, `url`, `title`): replies `{outcome: name}`.
/// - `markRead`, `markUnread`, `archive`, `delete` with `normalizedUrl`:
///   replies `{ok: true}`.
///
/// A message the worker cannot handle replies `{error: text}`.
final class WorkerCommands {
  WorkerCommands(this.store, this.saver, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final LinkStore store;
  final LinkSaver saver;
  final DateTime Function() _clock;

  Future<Map<String, Object?>> handle(Object? message) =>
      throw UnimplementedError();
}
