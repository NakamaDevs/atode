// The Pigeon definitions of the calls between Dart and Android (V2 spec,
// "The save path"). Generate with `mise run mobile:pigeon`; mobile:check
// fails when the committed output differs (GH18-AC5).
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/pigeon/share_api.g.dart',
    dartPackageName: 'atode_mobile',
    kotlinOut: 'android/app/src/main/kotlin/dev/nakamadevs/atode/ShareApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.nakamadevs.atode'),
  ),
)
/// One item that another app shared to Atode.
class SharedItem {
  SharedItem({this.text, this.url, this.subject});

  /// The shared text: `EXTRA_TEXT` on Android.
  String? text;

  /// The shared URL, when the platform gives one apart from the text. Null
  /// on Android: Dart finds the URL in [text].
  String? url;

  /// The title of the shared item: `EXTRA_SUBJECT` on Android.
  String? subject;
}

/// The share that started the app (cold start, V2-AC9).
@HostApi()
abstract class ShareHost {
  /// Returns the share that started the activity once, then null.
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
}
