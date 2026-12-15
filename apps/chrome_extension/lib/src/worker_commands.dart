import 'dart:async';

import 'link_service.dart';
import 'settings_commands.dart';
import 'sign_in_commands.dart';
import 'tab_saver.dart';

/// Handles the messages the popup sends to the worker.
///
/// A message is a JSON map with a `type`:
///
/// - `save` with `tab` (`id`, `url`, `title`): replies `{outcome: name}`,
///   with `error` when the server refused the link.
/// - `list` with an optional `cursor`, and `search` with `query` and an
///   optional `cursor`: reply one page of link states from the server
///   (GH77-AC35, AC36). See [listToJson].
/// - `markRead`, `markUnread`, `archive` with the `state` of the link:
///   reply `{ok: true}` after the server took the change (GH77-AC41).
/// - `saveSettings` with `serverUrl` and `token`, and `clearSettings`: see
///   [SettingsCommands].
/// - `beginSignIn`, `finishSignIn`, and `account`: see [SignInCommands].
///
/// A message the worker cannot handle replies `{error: text}`.
final class WorkerCommands {
  WorkerCommands(this.links, this.saver, {this.settings, this.signIn});

  final LinkService links;
  final TabSaver saver;

  /// Handles the options page messages. Null refuses them.
  final SettingsCommands? settings;

  /// Handles the sign-in messages of the options page. Null refuses them.
  final SignInCommands? signIn;

  Future<Map<String, Object?>> handle(Object? message) async {
    if (message is! Map) return _error('The message is not an object.');
    try {
      switch (message['type']) {
        case 'save':
          final tab = message['tab'];
          if (tab is! Map) return _error('The message has no tab.');
          final result = await saver.saveTab(
            tabId: tab['id'] is num ? (tab['id'] as num).toInt() : null,
            url: tab['url'] is String ? tab['url'] as String : null,
            title: tab['title'] is String ? tab['title'] as String : null,
          );
          return {'outcome': result.outcome.name, 'error': ?result.error};
        case 'list':
          return listToJson(await links.list(cursor: _cursor(message)));
        case 'search':
          final query = message['query'];
          if (query is! String) return _error('The message has no query.');
          return listToJson(
            await links.search(query, cursor: _cursor(message)),
          );
        case 'markRead' || 'markUnread' || 'archive':
          final state = stateFromJson(message['state']);
          if (state == null) return _error('The message has no link state.');
          await links.change(message['type'] as String, state);
          return {'ok': true};
        case 'saveSettings':
          return await settings?.save(message) ?? _noSettings;
        case 'beginSignIn':
          return await signIn?.begin(message) ?? _noSettings;
        case 'finishSignIn':
          return await signIn?.finish(message) ?? _noSettings;
        case 'account':
          return await signIn?.account() ?? const {};
        case 'clearSettings':
          return await settings?.clear() ?? _noSettings;
        default:
          return _error('Unknown message type ${message['type']}.');
      }
    } on Object catch (error) {
      return _error('$error');
    }
  }

  static String? _cursor(Map<dynamic, dynamic> message) =>
      message['cursor'] is String ? message['cursor'] as String : null;

  static const _noSettings = {'error': 'This worker has no settings.'};

  static Map<String, Object?> _error(String text) => {'error': text};
}

/// The reply of a `list` or a `search` message.
Map<String, Object?> listToJson(LinkList list) => {
  'states': [for (final state in list.states) stateToJson(state)],
  'cursor': list.cursor,
  'waiting': [for (final state in list.waiting) stateToJson(state)],
  'on': list.on,
  'fromCache': list.fromCache,
  'error': list.error,
};
