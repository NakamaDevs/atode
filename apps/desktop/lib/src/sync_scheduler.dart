import 'dart:async';

/// Starts a timer. Tests pass fake timers.
typedef StartTimer = Timer Function(
  Duration duration,
  void Function() callback,
);

/// Decides when the app syncs (GH30-AC11): at [start], when the window gets
/// focus, [debounce] after the last change, and every [interval].
///
/// Only one sync runs at a time. A request during a sync runs one more sync
/// after it, so a change made during a sync is not left in the queue.
final class SyncScheduler {
  SyncScheduler({
    required this.sync,
    StartTimer? startTimer,
    this.debounce = const Duration(seconds: 2),
    this.interval = const Duration(minutes: 5),
  }) : _startTimer = startTimer ?? Timer.new;

  /// One sync run.
  final Future<void> Function() sync;
  final StartTimer _startTimer;
  final Duration debounce;
  final Duration interval;

  var _started = false;
  var _running = false;
  var _again = false;
  Timer? _periodic;
  Timer? _debounced;

  /// Syncs now, and every [interval] from now on.
  void start() {
    if (_started) return;
    _started = true;
    _armPeriodic();
    _request();
  }

  /// The window got focus.
  void focused() => _request();

  /// The person changed a link: sync [debounce] after the last change.
  void changed() {
    if (!_started) return;
    _debounced?.cancel();
    _debounced = _startTimer(debounce, () {
      _debounced = null;
      _request();
    });
  }

  /// Syncs now, as the sync button does.
  void now() => _request();

  /// Cancels every timer. A sync that runs ends as usual.
  void stop() {
    _started = false;
    _again = false;
    _periodic?.cancel();
    _periodic = null;
    _debounced?.cancel();
    _debounced = null;
  }

  void _armPeriodic() {
    _periodic = _startTimer(interval, () {
      _periodic = null;
      if (!_started) return;
      _armPeriodic();
      _request();
    });
  }

  void _request() {
    if (!_started) return;
    if (_running) {
      _again = true;
      return;
    }
    unawaited(_run());
  }

  Future<void> _run() async {
    _running = true;
    try {
      do {
        _again = false;
        try {
          await sync();
        } on Object {
          // DesktopController.syncNow shows its own errors. Anything else
          // must not stop the timers.
        }
      } while (_again && _started);
    } finally {
      _running = false;
    }
  }
}
