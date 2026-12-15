import 'pigeon/share_api.g.dart';

/// The path of the redirect of the iOS app on the server (GH22-AC8).
const iosRedirectPath = '/app/oauth/ios';

/// The browser of the GitHub hand-off (GH22-AC14).
abstract interface class HandoffBrowser {
  /// Whether this phone can give the `https` redirect to the app: iOS 17.4
  /// or later.
  Future<bool> available();

  /// Opens [url] and returns the redirect to
  /// `https://[callbackHost][callbackPath]`. Throws a [PlatformException]
  /// with the code `canceled`, `unsupported`, or `failed`.
  Future<String> open(String url, String callbackHost, String callbackPath);
}

/// The browser through Pigeon to `ASWebAuthenticationSession` (iOS).
final class PigeonBrowser implements HandoffBrowser {
  PigeonBrowser([WebAuthHost? host]) : _host = host ?? WebAuthHost();

  final WebAuthHost _host;

  @override
  Future<bool> available() async {
    try {
      return await _host.httpsCallbackAvailable();
    } on Object {
      // No host on this platform, for example Android before #67.
      return false;
    }
  }

  @override
  Future<String> open(String url, String callbackHost, String callbackPath) =>
      _host.open(url, callbackHost, callbackPath);
}
