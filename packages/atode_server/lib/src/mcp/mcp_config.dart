import '../handoff/metadata_fetcher.dart';

/// The environment variable that turns the remote MCP endpoint off, with
/// the value `off`. Any other value, and no value, is on.
const mcpVariable = 'ATODE_MCP';

/// The settings of the remote MCP endpoint and of MCP authorization
/// (GH-51).
final class McpSettings {
  McpSettings({MetadataFetcher? fetcher})
    : fetcher = fetcher ?? MetadataFetcher();

  /// Gets the metadata documents of MCP clients.
  final MetadataFetcher fetcher;
}

/// Reads [mcpVariable] from [environment]. Returns null when the endpoint
/// is off.
McpSettings? readMcpSettings(
  Map<String, String> environment, {
  MetadataFetcher? fetcher,
}) {
  if ((environment[mcpVariable] ?? '').trim().toLowerCase() == 'off') {
    return null;
  }
  return McpSettings(fetcher: fetcher);
}
