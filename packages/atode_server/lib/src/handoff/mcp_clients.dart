/// The rules of MCP clients (GH-51): the `client_id` of a Client ID
/// Metadata Document, the redirect URIs, the registration body, and the
/// forms of the MCP tokens. Nothing here reads the network or the database.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../auth/token.dart' show tokenBytes;

/// The one scope of an MCP token.
const mcpScope = 'links';

/// The `kind` of the client row of an MCP session.
const mcpClientKind = 'mcp';

/// The most redirect URIs of one MCP client.
const maxRedirectUris = 10;

/// The longest `client_id` URL and redirect URI, in characters.
const maxUriLength = 512;

/// The longest client name, in characters.
const maxClientNameLength = 80;

/// The name of a registered client that gave none.
const defaultClientName = 'MCP client';

/// The prefix of an MCP access token.
const mcpAccessTokenPrefix = 'atode_mt_';

/// The prefix of an MCP refresh token.
const mcpRefreshTokenPrefix = 'atode_mr_';

/// The prefix of the `client_id` of a registered client.
const dcrClientIdPrefix = 'atode-dcr-';

/// How an MCP client became known: from its metadata document, or from a
/// registration.
enum McpClientSource { cimd, dcr }

/// What an MCP client says about itself. Nobody checked the name.
typedef McpClientInfo = ({String name, List<String> redirectUris});

/// The registration body breaks a rule. [error] is an RFC 7591 code.
final class RegistrationRefused implements Exception {
  const RegistrationRefused(this.error);

  final String error;
}

// Printable ASCII only: a URL with a space, a control character, or a
// character outside ASCII is refused before it is parsed.
final _printable = RegExp(r'^[\x21-\x7e]+$');

// The control characters, the line separators, the characters that change
// the direction of text, the zero-width characters, and the Unicode tag
// characters. A client name with one of them can draw on the consent page.
final _control = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u061c\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff'
  r'\u{e0000}-\u{e007f}]',
  unicode: true,
);

final _mcpAccessFormat = RegExp(r'^atode_mt_[A-Za-z0-9_-]{43}$');
final _mcpRefreshFormat = RegExp(r'^atode_mr_([0-9a-f]{32})[A-Za-z0-9_-]{43}$');
final _dcrFormat = RegExp(r'^atode-dcr-[A-Za-z0-9_-]{43}$');

const _loopbackHosts = {'localhost', '127.0.0.1', '::1'};

String _secret(Random? random) {
  final source = random ?? Random.secure();
  final bytes = [for (var i = 0; i < tokenBytes; i++) source.nextInt(256)];
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Returns a new MCP access token.
String generateMcpAccessToken({Random? random}) =>
    '$mcpAccessTokenPrefix${_secret(random)}';

/// Returns a new MCP refresh token of the session [sessionId], a UUID.
String generateMcpRefreshToken(String sessionId, {Random? random}) =>
    '$mcpRefreshTokenPrefix${sessionId.replaceAll('-', '')}${_secret(random)}';

/// Whether [value] has the form of an MCP access token.
bool looksLikeMcpAccessToken(String value) => _mcpAccessFormat.hasMatch(value);

/// The session id in the MCP refresh token [value], as a UUID with
/// hyphens, or null when [value] is not an MCP refresh token.
String? mcpRefreshTokenSessionId(String value) {
  final hex = _mcpRefreshFormat.firstMatch(value)?.group(1);
  if (hex == null) return null;
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Returns the `client_id` of a new registered client.
String newDcrClientId({Random? random}) =>
    '$dcrClientIdPrefix${_secret(random)}';

/// Whether [clientId] has the form of a registered client.
bool isDcrClientId(String clientId) => _dcrFormat.hasMatch(clientId);

/// The MCP resource of the server at [origin]: its `/mcp` URL, with no
/// trailing slash.
String mcpResource(Uri origin) => '${origin.origin}/mcp';

/// Whether the `scope` parameter [scope] asks for nothing but [mcpScope].
bool scopeAllowed(String? scope) {
  if (scope == null) return true;
  return scope.split(' ').every((part) => part.isEmpty || part == mcpScope);
}

Uri? _parse(String text) {
  if (text.length > maxUriLength || !_printable.hasMatch(text)) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
  if (uri.hasFragment || uri.userInfo.isNotEmpty) return null;
  // The text must be the URL as it is, with no part that a parser changes.
  if (text.contains('#') || text.contains('@') || text.contains(r'\')) {
    return null;
  }
  return uri;
}

/// The URL of the metadata document that [clientId] names, or null when
/// [clientId] is not a URL that the server fetches (GH51-AC5).
///
/// The URL is `https` on port 443, with a path other than `/`, and with no
/// query, fragment, user info, or dot segment.
Uri? readClientIdUrl(String clientId) {
  final uri = _parse(clientId);
  if (uri == null ||
      uri.scheme != 'https' ||
      !clientId.startsWith('https://')) {
    return null;
  }
  if (uri.hasQuery || clientId.contains('?')) return null;
  if (uri.hasPort && uri.port != 443) return null;
  final path = clientId.substring(
    clientId.indexOf('/', 'https://'.length) < 0
        ? clientId.length
        : clientId.indexOf('/', 'https://'.length),
  );
  if (path.isEmpty || path == '/') return null;
  if (path.split('/').any((segment) => segment == '.' || segment == '..')) {
    return null;
  }
  return uri;
}

bool _privateV4(List<int> b) =>
    b[0] == 0 ||
    b[0] == 10 ||
    b[0] == 127 ||
    (b[0] == 100 && (b[1] & 0xc0) == 64) ||
    (b[0] == 169 && b[1] == 254) ||
    (b[0] == 172 && (b[1] & 0xf0) == 16) ||
    (b[0] == 192 && b[1] == 0 && b[2] == 0) ||
    (b[0] == 192 && b[1] == 0 && b[2] == 2) ||
    (b[0] == 192 && b[1] == 88 && b[2] == 99) ||
    (b[0] == 192 && b[1] == 168) ||
    (b[0] == 198 && (b[1] & 0xfe) == 18) ||
    (b[0] == 198 && b[1] == 51 && b[2] == 100) ||
    (b[0] == 203 && b[1] == 0 && b[2] == 113) ||
    b[0] >= 224;

/// Whether [address] is an address of the public internet (GH51-AC6).
///
/// Loopback, private, link-local, unique local, carrier-grade NAT,
/// multicast, documentation, and reserved ranges are not public. An IPv6
/// address is public only in `2000::/3`, without the ranges that hold an
/// IPv4 address or are for documentation.
bool isPublicAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (b.length == 4) return !_privateV4(b);
  if (b.length != 16) return false;
  // An IPv4 address in IPv6 form.
  if (b.take(10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff) {
    return !_privateV4(b.sublist(12));
  }
  if ((b[0] & 0xe0) != 0x20) return false;
  // 2001::/23 (Teredo and other special use), 2001:db8::/32, 2002::/16.
  if (b[0] == 0x20 && b[1] == 0x01 && (b[2] & 0xfe) == 0) return false;
  if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8) {
    return false;
  }
  if (b[0] == 0x20 && b[1] == 0x02) return false;
  return true;
}

bool _isLoopbackRedirect(Uri uri) =>
    uri.scheme == 'http' && _loopbackHosts.contains(uri.host);

Uri? _redirect(String text) {
  final uri = _parse(text);
  if (uri == null || uri.hasQuery || text.contains('?')) return null;
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
  if (RegExp(r':0+(/|$)').hasMatch(text.substring(text.indexOf('://') + 3))) {
    return null;
  }
  if (uri.scheme == 'https' && text.startsWith('https://')) return uri;
  if (_isLoopbackRedirect(uri) && text.startsWith('http://')) return uri;
  return null;
}

/// Whether [uri] is a redirect URI that an MCP client can have: an `https`
/// URL, or an `http` URL on `localhost`, `127.0.0.1`, or `[::1]`, with no
/// query, fragment, or user info.
bool isRedirectUri(String uri) => _redirect(uri) != null;

/// Whether the redirect URI [requested] of an authorize request is one of
/// the [registered] URIs of its client (GH51-AC11).
///
/// An `https` URI must be the same text. A loopback URI can have another
/// port (RFC 8252 section 7.3), with the same host and path.
bool redirectAllowed(List<String> registered, String requested) {
  final uri = _redirect(requested);
  if (uri == null) return false;
  for (final known in registered) {
    if (known == requested) return true;
    if (!_isLoopbackRedirect(uri)) continue;
    final other = _redirect(known);
    if (other != null &&
        _isLoopbackRedirect(other) &&
        other.host == uri.host &&
        other.path == uri.path) {
      return true;
    }
  }
  return false;
}

/// [value] as a client name, or null when it is not one: text of 1 to
/// [maxClientNameLength] characters with no control character.
String? _name(Object? value) {
  if (value is! String) return null;
  final name = value.trim();
  if (name.isEmpty || name.runes.length > maxClientNameLength) return null;
  if (_control.hasMatch(name)) return null;
  return name;
}

/// What the metadata document [json] of the `client_id` URL [url] says, or
/// null when the document breaks a rule (GH51-AC7).
///
/// A redirect URI that the server does not support, such as one with an
/// application scheme, is left out. A document with none that the server
/// supports is refused.
McpClientInfo? readClientDocument(Uri url, Object? json) {
  if (json is! Map<String, Object?>) return null;
  if (json['client_id'] != url.toString()) return null;
  final name = _name(json['client_name']);
  if (name == null) return null;
  final method = json['token_endpoint_auth_method'];
  if (method != null && method != 'none') return null;
  if (json.containsKey('client_secret')) return null;
  final uris = json['redirect_uris'];
  if (uris is! List<Object?> || uris.length > maxRedirectUris) return null;
  if (uris.any((uri) => uri is! String)) return null;
  final usable = [
    for (final uri in uris.cast<String>())
      if (isRedirectUri(uri)) uri,
  ];
  if (usable.isEmpty) return null;
  return (name: name, redirectUris: usable);
}

/// What the registration body [json] says (RFC 7591, GH51-AC9).
///
/// Throws [RegistrationRefused].
McpClientInfo readRegistration(Object? json) {
  const metadata = RegistrationRefused('invalid_client_metadata');
  const redirect = RegistrationRefused('invalid_redirect_uri');
  if (json is! Map<String, Object?>) throw metadata;
  final uris = json['redirect_uris'];
  if (uris is! List<Object?> ||
      uris.isEmpty ||
      uris.length > maxRedirectUris ||
      uris.any((uri) => uri is! String || !isRedirectUri(uri))) {
    throw redirect;
  }
  final String name;
  if (json['client_name'] == null) {
    name = defaultClientName;
  } else {
    name = _name(json['client_name']) ?? (throw metadata);
  }
  final method = json['token_endpoint_auth_method'];
  if (method != null && method != 'none') throw metadata;
  bool only(Object? value, Set<String> allowed) =>
      value == null ||
      (value is List<Object?> && value.every(allowed.contains));
  if (!only(json['grant_types'], const {
        'authorization_code',
        'refresh_token',
      }) ||
      !only(json['response_types'], const {'code'})) {
    throw metadata;
  }
  return (name: name, redirectUris: uris.cast<String>().toList());
}

/// Whether [clientId] is the `client_id` of an MCP client: a registered
/// client, or the URL of a metadata document. A fixed client of GH-53,
/// such as `atode-cli`, is not.
bool isMcpClientId(String clientId) =>
    isDcrClientId(clientId) || readClientIdUrl(clientId) != null;
