import 'dart:async';

/// Timers that run only when the test moves the clock with [elapse].
final class FakeTimers {
  var now = Duration.zero;
  final _timers = <_FakeTimer>[];

  Timer start(Duration duration, void Function() callback) {
    final timer = _FakeTimer(now + duration, callback, _timers.remove);
    _timers.add(timer);
    return timer;
  }

  /// The timers that are still waiting.
  int get waiting => _timers.length;

  /// Moves the clock by [step] and runs each timer that comes due, in
  /// order of time. Callbacks can start new timers.
  Future<void> elapse(Duration step) async {
    final end = now + step;
    while (true) {
      final due = _timers.where((t) => t.at <= end).toList()
        ..sort((a, b) => a.at.compareTo(b.at));
      if (due.isEmpty) break;
      final next = due.first;
      now = next.at;
      _timers.remove(next);
      next.callback();
      await settle();
    }
    now = end;
    await settle();
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(this.at, this.callback, this._cancel);

  final Duration at;
  final void Function() callback;
  final bool Function(_FakeTimer) _cancel;
  var _active = true;

  @override
  void cancel() {
    _active = false;
    _cancel(this);
  }

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// Lets the pending microtasks run. It starts no timer, so it also works
/// inside the fake time of a widget test.
Future<void> settle() async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.value();
  }
}
