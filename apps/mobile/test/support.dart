import 'package:atode_local/atode_local.dart';
import 'package:atode_local/testing.dart';
import 'package:atode_mobile/src/mobile_controller.dart';
import 'package:atode_mobile/src/pigeon/share_api.g.dart';
import 'package:flutter_test/flutter_test.dart';

const takeChannel =
    'dev.flutter.pigeon.atode_mobile.ShareHost.takePendingShare';
const shareChannel = 'dev.flutter.pigeon.atode_mobile.ShareReceiver.onShare';

/// A store area in memory, and a controller on it.
MobileController controllerFor(StorageArea area) =>
    MobileController.open(area, clock: () => DateTime.utc(2026, 12, 13, 9));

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
