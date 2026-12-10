// The spike of GH29-AC1 for Streamable HTTP: one tool on a loopback port,
// with no authentication. It records each HTTP request and its status.
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/server.dart';
import 'package:dart_mcp/streamable_http.dart';

void main() async {
  final log = File(Platform.environment['SPIKE_LOG']!)
      .openSync(mode: FileMode.append);
  final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  print('http://127.0.0.1:${http.port}/mcp');
  http.listen((request) async {
    final headers = {
      for (final name in [
        'mcp-protocol-version',
        'mcp-method',
        'mcp-name',
        'mcp-session-id',
        'accept',
        'authorization',
      ])
        if (request.headers.value(name) case final value?)
          name: name == 'authorization' ? '<present>' : value,
    };
    final line = '${request.method} ${request.uri.path} ${jsonEncode(headers)}';
    if (request.uri.path != '/mcp') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      log.writeStringSync('$line -> 404\n');
      return;
    }
    try {
      await handleStreamableHttpRequest(request, SpikeServer.new);
    } on Object catch (error) {
      log.writeStringSync('handler error: ${error.runtimeType}\n');
    }
    log.writeStringSync('$line -> ${request.response.statusCode}\n');
  });
}

base class SpikeServer extends MCPServer with ToolsSupport {
  SpikeServer(super.channel)
    : super.fromStreamChannel(
        implementation: Implementation(name: 'atode-spike', version: '0.0.0'),
      ) {
    registerTool(
      Tool(
        name: 'echo',
        description: 'Returns the text that it gets.',
        inputSchema: Schema.object(
          properties: {'text': Schema.string()},
          required: ['text'],
        ),
      ),
      (request) => CallToolResult(
        content: [TextContent(text: request.arguments!['text'] as String)],
      ),
    );
  }
}
