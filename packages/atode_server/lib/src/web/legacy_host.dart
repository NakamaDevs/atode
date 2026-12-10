import 'package:serverpod/serverpod.dart';

/// The environment variable that lists the old public host names, comma
/// separated, such as `atode-hdd.exe.xyz` (GH-31).
const legacyHostsVariable = 'ATODE_LEGACY_HOSTS';

/// The host names in [value]: lower case, with no port and no blanks.
Set<String> parseLegacyHosts(String? value) => {
  for (final part in (value ?? '').split(','))
    if (_hostOnly(part).isNotEmpty) _hostOnly(part),
};

String _hostOnly(String host) {
  final trimmed = host.trim().toLowerCase();
  final colon = trimmed.lastIndexOf(':');
  // An IPv6 literal has colons too, but it is never a legacy host name.
  return colon < 0 || trimmed.contains(']')
      ? trimmed
      : trimmed.substring(0, colon);
}

/// Where a request to an old host name goes on the public [origin], or null
/// when it stays (GH31-AC2 to AC5).
///
/// Browser paths move, because their cookies belong to one host: every `GET`
/// and `HEAD` except `/livez` and the websocket paths, and a `POST` under
/// `/auth/` (sign-out). Endpoint calls stay, so a client that still has the
/// old URL keeps working.
///
/// [host] is the `Host` header. Through the exe.dev proxy it is the name the
/// client used; a process on the VM can send any value, and the worst result
/// is a redirect to [origin]. The target host never comes from the request.
Uri? legacyRedirect({
  required String method,
  required String path,
  required String query,
  required String? host,
  required Set<String> legacyHosts,
  required Uri origin,
}) {
  if (host == null || legacyHosts.isEmpty) return null;
  if (!legacyHosts.contains(_hostOnly(host))) return null;
  final browserRead =
      (method == 'GET' || method == 'HEAD') &&
      path != '/livez' &&
      path != '/websocket' &&
      path != '/v1/websocket';
  // A passkey works only on the page of its own host, and Apple and
  // Google read the two app files with no redirect (GH53-AC18).
  if (path.startsWith('/auth/passkey/') ||
      path == '/.well-known/apple-app-site-association' ||
      path == '/.well-known/assetlinks.json') {
    return null;
  }
  final authPost = method == 'POST' && path.startsWith('/auth/');
  if (!browserRead && !authPost) return null;
  return origin.replace(path: path, query: query.isEmpty ? null : query);
}

/// The GH-31 middleware: a `308` from an old host name to the public origin
/// for browser paths. `308` keeps the method and the body (RFC 9110
/// section 15.4.9). The answer is not cached, so the redirect can go later.
Middleware legacyHostRedirect(Set<String> legacyHosts, Uri Function() origin) =>
    (next) => (request) async {
      final target = legacyRedirect(
        method: request.method.value,
        path: request.url.path,
        query: request.url.query,
        host: request.headers['host']?.firstOrNull,
        legacyHosts: legacyHosts,
        origin: origin(),
      );
      if (target == null) return next(request);
      return Response(
        308,
        headers: Headers.build((h) {
          h['location'] = [target.toString()];
          h['cache-control'] = ['no-store'];
        }),
      );
    };
