import '../handoff/metadata_fetcher.dart';

/// The environment variable that turns the remote MCP endpoint off, with
/// the value `off`. Any other value, and no value, is on.
const mcpVariable = 'ATODE_MCP';

/// The environment variable of more origins whose pages can call `/mcp`,
/// comma separated, such as `https://app.example`.
const mcpOriginsVariable = 'ATODE_MCP_ORIGINS';

/// The settings of the remote MCP endpoint and of MCP authorization
/// (GH-51).
final class McpSettings {
  McpSettings({MetadataFetcher? fetcher, Set<String> origins = const {}})
    : fetcher = fetcher ?? MetadataFetcher(),
      origins = Set.unmodifiable(origins);

  /// Gets the metadata documents of MCP clients.
  final MetadataFetcher fetcher;

  /// The origins, other than the public origin, whose pages can call
  /// `/mcp` (GH51-AC21).
  final Set<String> origins;
}

/// Reads [mcpVariable] and [mcpOriginsVariable] from [environment].
///
/// Returns null when the endpoint is off. Throws [StateError], naming the
/// variable, on an entry that is not an origin.
McpSettings? readMcpSettings(
  Map<String, String> environment, {
  MetadataFetcher? fetcher,
}) {
  final origins = <String>{};
  for (final part in (environment[mcpOriginsVariable] ?? '').split(',')) {
    final text = part.trim();
    if (text.isEmpty) continue;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.origin != text) {
      throw StateError(
        '$mcpOriginsVariable has a bad entry: "$text". An origin is a '
        'scheme, a host, and an optional port, such as https://app.example.',
      );
    }
    origins.add(text);
  }
  if ((environment[mcpVariable] ?? '').trim().toLowerCase() == 'off') {
    return null;
  }
  return McpSettings(fetcher: fetcher, origins: origins);
}
