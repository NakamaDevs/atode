/// The clients that may sign in through the browser hand-off, and the
/// redirect URIs of each (GH53-AC19).
library;

/// The environment variable of the extension IDs that may sign in, comma
/// separated. Each is 32 letters from `a` to `p`.
const extensionIdsVariable = 'ATODE_EXTENSION_IDS';

/// How a client gets its one-time code back.
enum RedirectKind {
  /// `https://<extension id>.chromiumapp.org/oauth`, which Chrome gives to
  /// the extension with that ID.
  extension,

  /// `http://127.0.0.1:<port>/callback` or `http://[::1]:<port>/callback`
  /// (RFC 8252 section 7.3).
  loopback,

  /// A redirect URI from the registration of an MCP client (GH-51). The
  /// registry does not check it.
  mcp,

  /// `https://<public host>/app/oauth/ios` or `/app/oauth/android`, which
  /// the system or the browser gives to our app only (GH22-AC8).
  app,
}

/// One kind of client.
typedef ClientKind = ({String id, RedirectKind redirect, String name});

const _kinds = <ClientKind>[
  (
    id: 'atode-chrome-extension',
    redirect: RedirectKind.extension,
    name: 'Chrome extension',
  ),
  (id: 'atode-cli', redirect: RedirectKind.loopback, name: 'Command line'),
  (id: 'atode-alfred', redirect: RedirectKind.loopback, name: 'Alfred'),
  (id: 'atode-desktop', redirect: RedirectKind.loopback, name: 'Desktop app'),
  (id: 'atode-mcp-local', redirect: RedirectKind.loopback, name: 'MCP server'),
  (id: 'atode-ios', redirect: RedirectKind.app, name: 'iPhone app'),
  (id: 'atode-android', redirect: RedirectKind.app, name: 'Android app'),
];

/// The redirect path of each app kind (GH22-AC8).
const appRedirectPaths = {
  'atode-ios': '/app/oauth/ios',
  'atode-android': '/app/oauth/android',
};

final _extensionId = RegExp(r'^[a-p]{32}$');
final _extensionRedirect = RegExp(
  r'^https://([a-p]{32})\.chromiumapp\.org/oauth$',
);
final _loopbackRedirect = RegExp(
  r'^http://(127\.0\.0\.1|\[::1\]):([1-9][0-9]{0,4})/callback$',
);

/// The clients of the hand-off.
final class ClientRegistry {
  ClientRegistry({Iterable<String> extensionIds = const []})
    : extensionIds = Set.unmodifiable(extensionIds);

  /// Reads `ATODE_EXTENSION_IDS` from [environment].
  ///
  /// Throws [StateError], naming the variable, on a bad entry.
  factory ClientRegistry.fromEnvironment(Map<String, String> environment) {
    final ids = <String>{};
    for (final part in (environment[extensionIdsVariable] ?? '').split(',')) {
      final id = part.trim();
      if (id.isEmpty) continue;
      if (!_extensionId.hasMatch(id)) {
        throw StateError(
          '$extensionIdsVariable has a bad entry: "$id". An extension ID '
          'is 32 letters from a to p.',
        );
      }
      ids.add(id);
    }
    return ClientRegistry(extensionIds: ids);
  }

  /// The extension IDs that may sign in.
  final Set<String> extensionIds;

  /// The kind with the `client_id` [id], or null.
  ClientKind? kind(String? id) {
    for (final kind in _kinds) {
      if (kind.id == id) return kind;
    }
    return null;
  }

  /// Whether [redirectUri] is a redirect URI of [kind].
  ///
  /// The whole text must match: no query, fragment, user info, other path,
  /// or trailing slash. A loopback port is 1 to 65535 with no leading
  /// zero, and the host is the literal `127.0.0.1` or `[::1]`. An app
  /// redirect is `https://[appHost]<path>` with no port, and nothing
  /// without [appHost], the host of the public origin.
  bool allows(ClientKind kind, String redirectUri, {String? appHost}) {
    switch (kind.redirect) {
      case RedirectKind.extension:
        final id = _extensionRedirect.firstMatch(redirectUri)?.group(1);
        return id != null && extensionIds.contains(id);
      case RedirectKind.loopback:
        final port = _loopbackRedirect.firstMatch(redirectUri)?.group(2);
        return port != null && int.parse(port) <= 65535;
      case RedirectKind.mcp:
        return false;
      case RedirectKind.app:
        final path = appRedirectPaths[kind.id];
        return appHost != null &&
            appHost.isNotEmpty &&
            path != null &&
            redirectUri == 'https://$appHost$path';
    }
  }

  /// What the sign-in page shows for [redirectUri]: the extension ID, or
  /// the loopback address and port.
  String describe(ClientKind kind, String redirectUri) {
    final uri = Uri.parse(redirectUri);
    return switch (kind.redirect) {
      RedirectKind.extension => 'extension ${uri.host.split('.').first}',
      RedirectKind.loopback ||
      RedirectKind.mcp => '${uri.host} port ${uri.port}',
      RedirectKind.app =>
        kind.id == 'atode-android' ? 'this Android device' : 'this iPhone',
    };
  }
}
