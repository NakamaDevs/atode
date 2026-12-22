/// Query parameter names that only track where a click came from.
///
/// Any name that starts with `utm_` is also dropped.
const trackingParameters = {
  'fbclid',
  'gclid',
  'dclid',
  'gbraid',
  'wbraid',
  'msclkid',
  'mc_cid',
  'mc_eid',
  'igshid',
  'yclid',
  '_hsenc',
  '_hsmi',
};

/// Query parameter names of YouTube that name a share, a click, or the
/// channel of a video, and never the page (GH-102).
const youTubeVolatileParameters = {'si', 'pp', 'feature', 'ab_channel'};

/// Returns the duplicate key for [url].
///
/// Two URLs with the same key are the same saved item. The key has a
/// lower-case scheme and host, no default port, no fragment, no tracking
/// parameters, and the other query parameters sorted by name. Repeated names
/// keep their order. A YouTube address also loses the parameters that do not
/// select its page (GH-102).
///
/// Throws [FormatException] when [url] is not an absolute http or https URL.
String normalizeUrl(String url) {
  final input = url.trim();
  if (input.isEmpty) {
    throw const FormatException('A URL is required.');
  }
  final uri = Uri.parse(input);
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    throw FormatException('Only http and https URLs can be saved.', url);
  }
  if (uri.host.isEmpty) {
    throw FormatException('The URL has no host.', url);
  }
  // Uri.parse percent-encodes a space in the host instead of rejecting it.
  // Unicode hosts are encoded the same way and stay valid.
  final host = Uri.decodeComponent(uri.host);
  if (_forbiddenInHost.hasMatch(host)) {
    throw FormatException('The URL host is not valid.', url);
  }
  final query = _cleanQuery(uri.query, _volatileParameters(host, uri.path));
  return Uri(
    scheme: scheme,
    userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
    host: host.toLowerCase(),
    port: uri.hasPort ? uri.port : null,
    path: uri.path.isEmpty ? '/' : uri.path,
    query: query.isEmpty ? null : query,
  ).toString();
}

final _forbiddenInHost = RegExp(r'[\s\x00-\x1f\x7f<>^|\\"`{}]');

/// The parameters that do not select the page at [host] and [path].
///
/// YouTube puts a new `ybp` in the address of a plan page such as
/// `/premium/student`, where the path selects the plan. On `/premium` alone,
/// `ybp` can select the plan, so it stays there (GH102-AC2).
Set<String> _volatileParameters(String host, String path) {
  final name = host.toLowerCase();
  if (name != 'youtu.be' &&
      name != 'youtube.com' &&
      !name.endsWith('.youtube.com')) {
    return const {};
  }
  return _youTubePlanPage.hasMatch(path)
      ? const {...youTubeVolatileParameters, 'ybp'}
      : youTubeVolatileParameters;
}

final _youTubePlanPage = RegExp('^/premium/[^/]');

String _cleanQuery(String query, Set<String> volatile) {
  final parameters = <(int, String, String)>[];
  var index = 0;
  for (final part in query.split('&')) {
    if (part.isEmpty) continue;
    final name = part.split('=').first;
    if (_isTracking(name, volatile)) continue;
    parameters.add((index++, name, part));
  }
  // List.sort is not stable, so the original index breaks ties.
  parameters.sort((a, b) {
    final byName = a.$2.compareTo(b.$2);
    return byName != 0 ? byName : a.$1.compareTo(b.$1);
  });
  return parameters.map((parameter) => parameter.$3).join('&');
}

bool _isTracking(String rawName, Set<String> volatile) {
  String name;
  try {
    name = Uri.decodeQueryComponent(rawName).toLowerCase();
  } on FormatException {
    // Not valid UTF-8 (legacy-charset sites). Match on the raw name instead.
    name = rawName.toLowerCase();
  }
  return name.startsWith('utm_') ||
      trackingParameters.contains(name) ||
      volatile.contains(name);
}
