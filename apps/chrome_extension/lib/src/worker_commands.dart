import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

import 'settings_commands.dart';
import 'sign_in_commands.dart';
import 'tab_saver.dart';

/// Handles the messages the popup sends to the worker.
///
/// A message is a JSON map with a `type`:
///
/// - `save` with `tab` (`id`, `url`, `title`): replies `{outcome: name}`.
/// - `markRead`, `markUnread`, `archive`, `delete` with `normalizedUrl`:
///   replies `{ok: true}`. `delete` takes only an archived link; the popup
///   does not send it (GH69-AC13, GH69-AC14).
/// - `saveSettings` with `serverUrl` and `token`, and `clearSettings`: see
///   [SettingsCommands].
/// - `beginSignIn`, `finishSignIn`, and `account`: see [SignInCommands].
/// - `sync`: runs a sync and replies `{ok: true}` when it ends.
///
/// A message the worker cannot handle replies `{error: text}`.
final class WorkerCommands {
  WorkerCommands(
    this.store,
    this.saver, {
    this.settings,
    this.signIn,
    this.sync,
    this.onChanged,
    this.onDeleted,
    SerialLock? lock,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _lock = lock ?? SerialLock();

  /// Called after a change of a link with the time of the change, for the
  /// sync (M11-AC15). The reply waits for it, inside the lock, so it must
  /// only record the change and not wait for a sync. An error in it does
  /// not change the reply.
  final FutureOr<void> Function(Link before, Link after, DateTime at)?
  onChanged;

  /// Called after a delete of a link with the time of the delete, for the
  /// sync (M11-AC15). Like [onChanged], it must only record the delete.
  final FutureOr<void> Function(Link link, DateTime at)? onDeleted;

  final LinkStore store;
  final TabSaver saver;

  /// Handles the options page messages. Null refuses them.
  final SettingsCommands? settings;

  /// Handles the sign-in messages of the options page. Null refuses them.
  final SignInCommands? signIn;

  /// Runs a sync and ends when it ends. Null refuses the `sync` message.
  final Future<void> Function()? sync;
  final DateTime Function() _clock;

  Future<Map<String, Object?>> handle(Object? message) async {
    if (message is! Map) return _error('The message is not an object.');
    try {
      switch (message['type']) {
        case 'save':
          final tab = message['tab'];
          if (tab is! Map) return _error('A save needs a tab object.');
          final id = tab['id'];
          final outcome = await saver.saveTab(
            tabId: id is num ? id.toInt() : null,
            url: tab['url'] is String ? tab['url'] as String : null,
            title: tab['title'] is String ? tab['title'] as String : null,
          );
          return {'outcome': outcome.name};
        case 'markRead':
          return await _change(message, (link, at) => link.markRead(at));
        case 'markUnread':
          return await _change(message, (link, _) => link.markUnread());
        case 'archive':
          return await _change(message, (link, at) => link.archive(at));
        case 'delete':
          final key = message['normalizedUrl'];
          if (key is! String) return _error('A delete needs normalizedUrl.');
          return await _oneAtATime(() async {
            final link = await store.find(key);
            if (link == null) return _error('No link for $key.');
            // A client deletes only archived links (GH69-AC14).
            if (!link.isArchived) return _error('Archive the link first.');
            if (!await store.delete(key)) return _error('No link for $key.');
            await _tell(() => onDeleted?.call(link, _clock()));
            return {'ok': true};
          });
        case 'saveSettings':
          return await settings?.save(message) ?? _noSettings;
        case 'beginSignIn':
          return await signIn?.begin(message) ?? _noSettings;
        case 'finishSignIn':
          return await signIn?.finish(message) ?? _noSettings;
        case 'account':
          return await signIn?.account() ?? const {};
        case 'sync':
          final run = sync;
          if (run == null) return _error('This worker does not sync.');
          await run();
          return {'ok': true};
        case 'clearSettings':
          return await settings?.clear() ?? _noSettings;
        default:
          return _error('Unknown message type ${message['type']}.');
      }
    } on Object catch (error) {
      return _error('$error');
    }
  }

  /// Runs changes and deletes one at a time. The sync shares it, so a
  /// state from the server is never applied between a store write and its
  /// record (M11-AC17).
  final SerialLock _lock;

  /// Runs [step] after every earlier change, delete, or applied state.
  ///
  /// The store queues each call, but not a find and its update together.
  /// Without this lock an overlapping change could read a link before an
  /// earlier one writes it, and its update would undo that write.
  Future<Map<String, Object?>> _oneAtATime(
    Future<Map<String, Object?>> Function() step,
  ) => _lock.run(step);

  /// Finds, changes, and updates one link as one step.
  Future<Map<String, Object?>> _change(
    Map<dynamic, dynamic> message,
    Link Function(Link link, DateTime at) change,
  ) async {
    final key = message['normalizedUrl'];
    if (key is! String) return _error('A change needs normalizedUrl.');
    return _oneAtATime(() async {
      final link = await store.find(key);
      if (link == null) return _error('No link for $key.');
      final at = _clock();
      final changed = change(link, at);
      await store.update(changed);
      await _tell(() => onChanged?.call(link, changed, at));
      return {'ok': true};
    });
  }

  /// Runs a sync callback inside the lock, after the store write. Sync is
  /// best effort: an error in it must not change the reply, because the
  /// store already has the change.
  static Future<void> _tell(FutureOr<void> Function() callback) async {
    try {
      await callback();
    } on Object {
      // The next reset sends the link as it is stored.
    }
  }

  static final _noSettings = _error('This worker has no sync settings.');

  static Map<String, Object?> _error(String text) => {'error': text};
}
