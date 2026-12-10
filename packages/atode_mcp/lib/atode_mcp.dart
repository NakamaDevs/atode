/// The Atode MCP server: five tools over a [LinkPort].
///
/// The package is pure Dart. The `atode` binary gives a port on the local
/// copy of a profile (`atode mcp serve`); the Atode server gives one on its
/// database (#51).
library;

export 'src/link_port.dart';
export 'src/server.dart';
export 'src/version.dart';
