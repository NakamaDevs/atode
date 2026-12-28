import 'dart:io';

import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const takeChannel =
    'dev.flutter.pigeon.atode_mobile.ShareHost.takePendingShare';
const shareChannel = 'dev.flutter.pigeon.atode_mobile.ShareReceiver.onShare';

/// A controller on [area], with its secrets in [secrets] (a new area in
/// memory when null), [server] as the sync server, and [check] as the
/// connection check.
MobileController controllerFor(
  KeyedStorageArea area, {
  StorageArea? secrets,
  FakeServer? server,
  CheckServer? check,
  DateTime Function()? clock,
}) => MobileController.open(
  area,
  secrets: secrets ?? FakeStorageArea(),
  clock: clock ?? () => DateTime.utc(2026, 12, 13, 9),
  open: (_) => (backend: server ?? FakeServer(), close: () {}),
  check: check ?? (_) async => ServerCheck.connected,
);

/// A server in memory that merges states as the real one does. When
/// [failure] is set, every call throws it.
final class FakeServer implements SyncBackend {
  final states = <String, LinkState>{};
  final _log = <String>[];
  Object? failure;

  /// How many times a client asked for changes.
  var pulls = 0;

  void put(LinkState state) {
    final stored = states[state.key];
    states[state.key] = stored == null ? state : mergeLinkStates(stored, state);
    _log.add(state.key);
  }

  @override
  Future<List<LinkState>> pushStates(Iterable<LinkState> incoming) async {
    if (failure case final error?) throw error;
    return [
      for (final state in incoming.toList())
        () {
          put(state);
          return states[state.key]!;
        }(),
    ];
  }

  @override
  Future<StatePage> pullChanges(String? cursor) async {
    pulls++;
    if (failure case final error?) throw error;
    final from = cursor == null ? 0 : int.parse(cursor);
    return StatePage(
      states: [
        for (final key in <String>{..._log.skip(from)}) states[key]!,
      ],
      cursor: '${_log.length}',
      hasMore: false,
    );
  }

  @override
  Future<void> push(Iterable<Object?> links) =>
      throw const SocketException('push');

  @override
  Future<SyncPage> pull(String? cursor) => throw const SocketException('pull');
}

/// Answers `ShareHost.takePendingShare` like MainActivity: [pending] once,
/// then null. Returns how many times Dart asked.
int Function() answerPendingShare(WidgetTester tester, SharedItem? pending) {
  var calls = 0;
  var left = pending;
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(takeChannel, (
    message,
  ) async {
    calls++;
    final reply = left;
    left = null;
    return ShareHost.pigeonChannelCodec.encodeMessage(<Object?>[reply]);
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      takeChannel,
      null,
    ),
  );
  return () => calls;
}

/// Sends [item] to Dart the way MainActivity.onNewIntent does.
Future<void> sendShare(WidgetTester tester, SharedItem item) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    shareChannel,
    ShareReceiver.pigeonChannelCodec.encodeMessage(<Object?>[item]),
    (_) {},
  );
}

FakeStorageArea memoryArea() => FakeStorageArea();

/// Lets the sync that a save starts run to its end. The syncer waits two
/// seconds for more saves first (GH38-AC10).
Future<void> settleSync(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// Shows [app] and waits for it, with the fonts as in the real app.
Future<void> pumpApp(WidgetTester tester, Widget app) async {
  useBundledFonts();
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
  await settleFonts(tester);
}

/// google_fonts loads Inter from the assets in real time. This waits for
/// each load, so that none ends after the test.
Future<void> settleFonts(WidgetTester tester) async {
  for (var round = 0; round < 2; round++) {
    var done = false;
    void finish([Object? _]) => done = true;
    GoogleFonts.pendingFonts().then(finish, onError: finish);
    for (var i = 0; i < 400 && !done; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }
}

/// Taps the widget with the key [key].
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Selects a destination, `links`, `sessions`, or `settings`: from the menu
/// on a narrow screen, else from the tabs (GH-136).
Future<void> goTo(WidgetTester tester, String destination) async {
  if (find.byKey(const ValueKey('open-menu')).evaluate().isNotEmpty) {
    await tapKey(tester, 'open-menu');
  }
  await tapKey(tester, 'open-$destination');
}

/// Sets the size of the screen in logical pixels, as a rotation does.
Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpAndSettle();
}

/// The Back of Android.
Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}
