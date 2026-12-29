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
  /// Gives [item] to Dart. An item with no data tells Dart to read the inbox
  /// (GH-169).
  void onShare(SharedItem item);
}

/// What the app needs from the platform.
@HostApi()
abstract class AppHost {
  /// The app's private data folder, for the file-backed store.
  String dataFolder();

  /// The inbox folder in the App Group container, where the iOS Share
  /// Extension writes one JSON file for each share (V2-AC13). Null when the
  /// App Group container is not available. On Android, the private folder
  /// where MainActivity writes the same files (GH-169).
  String? inboxFolder();
}

/// The answer of the passkey sheet of the system (GH22-AC12). Each value
/// is base64url text without padding, as the server reads it.
class PasskeyAssertion {
  PasskeyAssertion({
    required this.credentialId,
    required this.clientDataJson,
    required this.authenticatorData,
    required this.signature,
    this.userHandle,
  });

  String credentialId;
  String clientDataJson;
  String authenticatorData;
  String signature;
  String? userHandle;
}

/// The passkey sheet of the system (GH-22): `ASAuthorizationController` on
/// iOS, Credential Manager on Android.
@HostApi()
abstract class PasskeyHost {
  /// Shows the sheet for [relyingPartyId] with [challenge], base64url
  /// text. Fails with the code `canceled` when the person closes the
  /// sheet, `unsupported` before iOS 16 or with no passkey provider on
  /// Android, and `failed` otherwise. Android also has `noPasskey`, and
  /// `unverified` when the host does not name this app (GH22-AC21).
  @async
  PasskeyAssertion signIn(String relyingPartyId, String challenge);
}

/// Opens a saved link outside the app (GH-85).
@HostApi()
abstract class LinkHost {
  /// Opens [url], an `http` or `https` URL that Dart checked, in the
  /// default browser: on iOS through `UIApplication.open`, so the browser
  /// setting of the person applies. Returns false when the system did not
  /// open it.
  @async
  bool openExternal(String url);

  /// The installed browsers that can open a web link. iOS asks for each
  /// browser that Atode knows: Safari, Chrome, and Brave. Android asks the
  /// package manager for each app that opens an `https` link.
  List<WebBrowser> browsers();

  /// Opens [url], an `http` or `https` URL that Dart checked, in the
  /// browser with [browserId], an id from [browsers]. Returns false when
  /// the system did not open it.
  @async
  bool openIn(String browserId, String url);

  /// Shows the share sheet of the system for [url]. Returns false when the
  /// sheet did not show.
  bool share(String url);
}

/// A browser that can open a saved link.
class WebBrowser {
  WebBrowser({required this.id, required this.name, required this.opensHttp});

  /// `safari`, `chrome`, or `brave` on iOS. The package name on Android.
  String id;

  /// The name to show.
  String name;

  /// False when the browser can open only `https` links from Atode: Safari
  /// on iOS, which has `x-safari-https` and no `x-safari-http`. Atode never
  /// changes an `http` link to `https`.
  bool opensHttp;
}

/// The browser of the GitHub hand-off (GH22-AC14):
/// `ASWebAuthenticationSession` with an `https` callback on iOS, an Auth Tab
/// or a Custom Tab with a verified App Link on Android.
@HostApi()
abstract class WebAuthHost {
  /// Whether the `https` callback works on this phone: iOS 17.4 or later. On
  /// Android, a browser with Auth Tab, or an App Link that Android 12 or
  /// later verified.
  bool httpsCallbackAvailable();

  /// Opens [url] and returns the URL of the redirect to
  /// `https://[callbackHost][callbackPath]`. Fails with the code
  /// `canceled` when the person closes the browser, `unsupported` before
  /// iOS 17.4 or with no browser, `unverified` when the host does not name
  /// this app (Android), and `failed` otherwise.
  @async
  String open(String url, String callbackHost, String callbackPath);
}
