/// Opens a saved link outside the app (GH-85).
library;

import 'pigeon/share_api.g.dart';

export 'pigeon/share_api.g.dart' show WebBrowser;

/// Opens [url] outside the app and returns true when the system did it.
/// On iOS the platform side calls `UIApplication.open`, so the link opens
/// in the default browser of the person (Safari unless they chose another).
typedef LinkLauncher = Future<bool> Function(Uri url);

/// What happened after a tap on a saved link.
enum OpenLinkResult {
  /// The system opened the link.
  opened,

  /// The URL is not valid, or it is not `http` or `https`. The launcher was
  /// not called.
  notSupported,

  /// The system could not open the link, or the call failed.
  failed,

  /// The link is `http` and the chosen browser opens only `https` links
  /// from Atode (Safari on iOS). The platform was not called: Atode does
  /// not change the link to `https`, and it does not give the link to the
  /// default browser under the name of another browser.
  httpsOnly,
}

/// The URL of [text] when the app may open it: an `http` or `https` URL
/// with a host. Null otherwise, so the app never gives the system a
/// `javascript:`, `file:`, or other URL.
Uri? openableUrl(String text) {
  final trimmed = text.trim();
  // Uri.tryParse encodes a space: a URL with one is not valid.
  if (trimmed.contains(RegExp(r'\s'))) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.host.isEmpty) return null;
  return uri;
}

/// Opens [url] with [launch] and says what happened. It never throws.
Future<OpenLinkResult> openSavedLink(String url, LinkLauncher launch) async {
  final uri = openableUrl(url);
  if (uri == null) return OpenLinkResult.notSupported;
  try {
    return await launch(uri) ? OpenLinkResult.opened : OpenLinkResult.failed;
  } on Object {
    return OpenLinkResult.failed;
  }
}

/// The browsers, the share sheet, and the other ways to open a saved link
/// from a swipe on its row. The real one is [PlatformLinkActions]; a test
/// gives a fake.
abstract interface class LinkActions {
  /// The installed browsers that can open a web link.
  Future<List<WebBrowser>> browsers();

  /// Opens [url] in the browser with [browserId]. True when it opened.
  Future<bool> openIn(String browserId, Uri url);

  /// Shows the share sheet for [url]. True when it showed.
  Future<bool> share(Uri url);
}

/// [LinkActions] through the Pigeon channel of the platform.
class PlatformLinkActions implements LinkActions {
  PlatformLinkActions([LinkHost? host]) : _host = host ?? LinkHost();

  final LinkHost _host;

  @override
  Future<List<WebBrowser>> browsers() => _host.browsers();

  @override
  Future<bool> openIn(String browserId, Uri url) =>
      _host.openIn(browserId, url.toString());

  @override
  Future<bool> share(Uri url) => _host.share(url.toString());
}

/// The browser that comes first on each platform: Safari on iOS, Chrome
/// on Android.
const defaultBrowserIds = {'safari', 'com.android.chrome'};

/// The order of the known browsers: the default first, then Chrome and
/// Brave.
const _knownOrder = [
  'safari',
  'com.android.chrome',
  'chrome',
  'brave',
  'com.brave.browser',
];

/// [browsers] in the order of the swipe actions: Safari or Chrome first,
/// then Chrome and Brave, then the others by name. Each id shows once.
List<WebBrowser> orderBrowsers(Iterable<WebBrowser> browsers) {
  final unique = <String, WebBrowser>{
    for (final browser in browsers)
      if (browser.id.isNotEmpty) browser.id: browser,
  };
  int rank(WebBrowser browser) {
    final index = _knownOrder.indexOf(browser.id);
    return index < 0 ? _knownOrder.length : index;
  }

  return unique.values.toList()..sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0
        ? byRank
        : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}

/// Opens [url] in [browser] with [actions] and says what happened. It
/// never throws.
Future<OpenLinkResult> openSavedLinkIn(
  String url,
  WebBrowser browser,
  LinkActions actions,
) async {
  final uri = openableUrl(url);
  if (uri == null) return OpenLinkResult.notSupported;
  if (uri.scheme == 'http' && !browser.opensHttp) {
    return OpenLinkResult.httpsOnly;
  }
  return openSavedLink(url, (uri) => actions.openIn(browser.id, uri));
}

/// Shows the share sheet for [url] and says what happened. It never throws.
Future<OpenLinkResult> shareSavedLink(String url, LinkActions actions) =>
    openSavedLink(url, actions.share);
