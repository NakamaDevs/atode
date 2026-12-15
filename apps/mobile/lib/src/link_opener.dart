/// Opens a saved link outside the app (GH-85).
library;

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
