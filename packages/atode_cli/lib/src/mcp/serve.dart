import 'dart:async';

import 'package:atode_mcp/atode_mcp.dart';
import 'package:dart_mcp/stdio.dart';

import '../atode_service.dart';
import 'local_port.dart';

/// The profile of `atode mcp serve` when no `--profile` is given. The MCP
/// server has its own token, so the person can revoke it alone.
const mcpProfile = 'mcp';

/// Serves the Atode MCP tools for [service] on [input] and [output], as
/// lines of JSON (GH29-AC7). It completes when the client closes [input].
///
/// [output] carries only the protocol. The one note goes to [err]. Nothing
/// here reads or prints the token.
Future<void> serveMcp({
  required AtodeService service,
  required Stream<List<int>> input,
  required StreamSink<List<int>> output,
  required StringSink err,
  DateTime Function()? clock,
}) async {
  err.writeln('atode mcp: serving the profile "${service.profile}".');
  final server = AtodeMcpServer(
    stdioChannel(input: input, output: output),
    port: LocalLinkPort(service, clock: clock),
  );
  await server.done;
}
