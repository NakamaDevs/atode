// The Pigeon definitions of the calls between Dart and the platform (V2
// spec, "The save path"): Kotlin on Android, Swift on iOS. Generate with `mise run mobile:pigeon`; mobile:check
// fails when the committed output differs (GH18-AC5).
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/pigeon/share_api.g.dart',
    dartPackageName: 'atode_mobile',
    kotlinOut: 'android/app/src/main/kotlin/com/nakamadevs/atode/ShareApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.nakamadevs.atode'),
    swiftOut: 'ios/Runner/ShareApi.g.swift',
  ),
)
/// One item that another app shared to Atode.
class SharedItem {
  SharedItem({this.text, this.url, this.subject});

  /// The shared text: `EXTRA_TEXT` on Android, the plain text item on iOS.
  String? text;

  /// The shared URL, when the platform gives one apart from the text. Null
  /// on Android: Dart finds the URL in [text]. The URL item on iOS.
  String? url;

  /// The title of the shared item: `EXTRA_SUBJECT` on Android, the item's
  /// title or content text on iOS.
  String? subject;
}

/// The share that started the app (cold start, V2-AC9).
@HostApi()
abstract class ShareHost {
  /// Returns the share that started the activity once, then null. Always
  /// null on iOS: the Share Extension writes to the inbox instead.
  SharedItem? takePendingShare();
}

/// Each later share while the app runs (warm start, V2-AC10).
@FlutterApi()
abstract class ShareReceiver {
  void onShare(SharedItem item);
}

/// What the app needs from the platform.
@HostApi()
abstract class AppHost {
  /// The app's private data folder, for the file-backed store.
  String dataFolder();

  /// The inbox folder in the App Group container, where the iOS Share
  /// Extension writes one JSON file for each share (V2-AC13). Null on
  /// Android, and null when the App Group container is not available.
  String? inboxFolder();
}
