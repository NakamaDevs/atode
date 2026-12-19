import 'popup_controller.dart';
import 'session_service.dart';

/// One row of the list of sessions.
typedef SessionRow = ({String tag, String name, int count});

/// What the sessions part of the popup shows.
typedef SessionsState = ({
  /// True while the worker saves, reads, or opens a session.
  bool busy,

  /// The text of the name field.
  String name,
  String? notice,

  /// The sessions of the server, or null before the person asks.
  List<SessionRow>? sessions,

  /// The tag of the last save, for "Open session", or null.
  String? savedTag,
});

/// The behavior of the sessions part of the popup (GH-109), without any
/// rendering. The worker does the work, so it goes on when Chrome closes
/// the popup.
final class SessionsController {
  SessionsController(this.backend, {this.onSaved});

  final PopupBackend backend;

  /// Called after a save, so the popup can read its list again.
  final void Function()? onSaved;

  /// Called after every change of [state].
  void Function()? onChange;

  SessionsState state = _empty;

  static const SessionsState _empty = (
    busy: false,
    name: '',
    notice: null,
    sessions: null,
    savedTag: null,
  );

  /// Counts the calls of [clear], so an older answer is dropped.
  var _cleared = 0;

  /// Removes the data of the account after a sign-out (GH110-AC11).
  void clear() {
    _cleared++;
    _set(_empty);
  }

  static const _noAnswer = 'The extension did not answer.';

  /// Saves each tab of the window of the popup. The options say if the
  /// saved tabs close.
  Future<void> save({required String name}) => _run(name, () async {
    final reply = await backend.send({
      'type': 'saveSession',
      'windowId': await backend.windowId(),
      'name': name,
    });
    final tag = reply['tag'];
    if (tag is! String) return _failed(reply, name);
    int count(String key) => (reply[key] as num?)?.toInt() ?? 0;
    final saved = count('saved');
    final skipped = count('skipped');
    final failed = count('failed');
    final closed = count('closed');
    final sessionName = _nameOf(tag);
    final notice = [
      saved == 0
          ? 'No tab was saved.'
          : 'Saved ${_tabs(saved)} as "$sessionName".',
      if (closed > 0) 'Closed ${_tabs(closed)}.',
      if (skipped > 0) 'Skipped ${_tabs(skipped)} that cannot be saved.',
      if (failed == 1) '1 tab is not saved and stays open.',
      if (failed > 1) '$failed tabs are not saved and stay open.',
      if (reply['error'] case final String error) error,
    ].join(' ');
    if (saved > 0) onSaved?.call();
    return (
      busy: false,
      // A second save with the same name saves the rest.
      name: failed > 0 ? sessionName : '',
      notice: notice,
      // The list is old after a save.
      sessions: null,
      savedTag: saved > 0 ? tag : null,
    );
  });

  /// Reads the sessions from the server.
  Future<void> load() => _run(state.name, () async {
    final reply = await backend.send({'type': 'sessions'});
    final rows = reply['sessions'];
    if (rows is! List || reply['error'] is String) {
      return _failed(reply, state.name);
    }
    return (
      busy: false,
      name: state.name,
      notice: reply['complete'] == true
          ? null
          : 'Older sessions can be missing, and a count can be too low.',
      sessions: [
        for (final row in rows)
          if (row case {'tag': final String tag, 'count': final num count})
            (tag: tag, name: _nameOf(tag), count: count.toInt()),
      ],
      savedTag: state.savedTag,
    );
  });

  /// Opens each link of [row] in a new window.
  Future<void> open(SessionRow row) => _run(state.name, () async {
    final reply = await backend.send({'type': 'openSession', 'tag': row.tag});
    if (reply['error'] is String) return _failed(reply, state.name);
    return (
      busy: false,
      name: state.name,
      notice: 'Opened ${_tabs((reply['opened'] as num?)?.toInt() ?? 0)}.',
      sessions: state.sessions,
      savedTag: state.savedTag,
    );
  });

  /// Shows the web app: its sessions page, or the session [tag].
  Future<void> openWeb({String? tag}) => _run(state.name, () async {
    final reply = await backend.send({'type': 'openWeb', 'tag': ?tag});
    if (reply['error'] is String) return _failed(reply, state.name);
    return (
      busy: false,
      name: state.name,
      notice: null,
      sessions: state.sessions,
      savedTag: state.savedTag,
    );
  });

  /// Runs [step] unless one runs already. Never throws: an error shows as
  /// the notice.
  Future<void> _run(String name, Future<SessionsState> Function() step) async {
    if (state.busy) return;
    _set((
      busy: true,
      name: name,
      notice: null,
      sessions: state.sessions,
      savedTag: state.savedTag,
    ));
    final cleared = _cleared;
    SessionsState next;
    try {
      next = await step();
    } on Object {
      next = _failed(const {}, name);
    }
    if (cleared == _cleared) _set(next);
  }

  void _set(SessionsState next) {
    state = next;
    onChange?.call();
  }

  SessionsState _failed(Map<String, Object?> reply, String name) => (
    busy: false,
    name: name,
    notice: '${reply['error'] ?? _noAnswer}',
    sessions: state.sessions,
    savedTag: state.savedTag,
  );

  static String _nameOf(String tag) =>
      tag.startsWith(sessionPrefix) ? tag.substring(sessionPrefix.length) : tag;

  static String _tabs(int count) => count == 1 ? '1 tab' : '$count tabs';
}
