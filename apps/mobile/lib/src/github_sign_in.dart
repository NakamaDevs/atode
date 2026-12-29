import 'pigeon/share_api.g.dart';

/// The browser of the GitHub hand-off (GH22-AC14).
abstract interface class HandoffBrowser {
  /// Whether this phone can give the `https` redirect to our app only: iOS
  /// 17.4 or later. On Android, a browser with Auth Tab, or an App Link that
  /// Android 12 or later verified.
  Future<bool> available();

  /// Opens [url] and returns the redirect to
  /// `https://[callbackHost][callbackPath]`. Throws a [PlatformException]
  /// with the code `canceled`, `unsupported`, `unverified`, or `failed`.
  Future<String> open(String url, String callbackHost, String callbackPath);
}

/// The browser through Pigeon to `ASWebAuthenticationSession` on iOS, and
/// the Auth Tab on Android.
final class PigeonBrowser implements HandoffBrowser {
  PigeonBrowser([WebAuthHost? host]) : _host = host ?? WebAuthHost();

  final WebAuthHost _host;

  @override
  Future<bool> available() async {
    try {
      return await _host.httpsCallbackAvailable();
    } on Object {
      // No host on this platform.
      return false;
    }
  }

  @override
  Future<String> open(String url, String callbackHost, String callbackPath) =>
      _host.open(url, callbackHost, callbackPath);
}
