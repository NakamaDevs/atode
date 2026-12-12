import 'dart:async';

import 'package:atode_desktop/src/sync_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_timers.dart';

void main() {
  late FakeTimers timers;
  late int calls;
  late Completer<void>? gate;
  late SyncScheduler scheduler;

  setUp(() {
    timers = FakeTimers();
    calls = 0;
    gate = null;
    scheduler = SyncScheduler(
      sync: () async {
        calls++;
        await gate?.future;
      },
      startTimer: timers.start,
    );
  });

  tearDown(() => scheduler.stop());

  test('GH30-AC11 syncs at start and then every 5 minutes', () async {
    scheduler.start();
    await settle();
    expect(calls, 1);
    await timers.elapse(const Duration(minutes: 4, seconds: 59));
    expect(calls, 1);
    await timers.elapse(const Duration(seconds: 1));
    expect(calls, 2);
    await timers.elapse(const Duration(minutes: 5));
    expect(calls, 3);
  });

  test('GH30-AC11 syncs when the window gets focus', () async {
    scheduler.start();
    await settle();
    scheduler.focused();
    await settle();
    expect(calls, 2);
  });

  test('GH30-AC11 a change syncs after a 2 s debounce', () async {
    scheduler.start();
    await settle();
    scheduler.changed();
    await timers.elapse(const Duration(seconds: 1));
    scheduler.changed();
    await timers.elapse(const Duration(milliseconds: 1999));
    expect(calls, 1, reason: 'each change starts the 2 s again');
    await timers.elapse(const Duration(milliseconds: 1));
    expect(calls, 2);
  });

  test(
    'GH30-AC11 a request during a sync runs one more sync after it',
    () async {
      gate = Completer<void>();
      scheduler.start();
      await settle();
      scheduler.focused();
      scheduler.focused();
      await settle();
      expect(calls, 1, reason: 'never two syncs at the same time');
      gate!.complete();
      gate = null;
      await settle();
      expect(calls, 2, reason: 'the two requests make one more sync');
    },
  );

  test('GH30-AC11 stop cancels the timers', () async {
    scheduler.start();
    await settle();
    scheduler.changed();
    scheduler.stop();
    expect(timers.waiting, 0);
    await timers.elapse(const Duration(minutes: 10));
    expect(calls, 1);
  });

  test('GH30-AC11 nothing syncs before start', () async {
    scheduler.focused();
    scheduler.changed();
    await timers.elapse(const Duration(minutes: 10));
    expect(calls, 0);
  });
}
