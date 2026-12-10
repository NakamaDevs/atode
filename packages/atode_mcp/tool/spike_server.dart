// The spike of GH29-AC1: a stdio MCP server with one tool, which records
// every message that it receives and sends.
import 'dart:convert';
import 'dart:io';

import 'package:async/async.dart';
import 'package:dart_mcp/server.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:stream_channel/stream_channel.dart';

void main() {
  final log = File(Platform.environment['SPIKE_LOG']!)
      .openSync(mode: FileMode.append);
  void record(String way, Map<String, Object?> message) =>
      log.writeStringSync('$way ${jsonEncode(message)}\n');
  final raw = stdioChannel(input: stdin, output: stdout);
  final channel =
      StreamChannel<Map<String, Object?>>(
        raw.stream.map((m) {
          record('<-', m);
          return m;
        }),
        raw.sink,
      ).transformSink(
        StreamSinkTransformer<
          Map<String, Object?>,
          Map<String, Object?>
        >.fromHandlers(
          handleData: (message, sink) {
            record('->', message);
            sink.add(message);
          },
        ),
      );
  SpikeServer(channel);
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
        outputSchema: Schema.object(
          properties: {'text': Schema.string()},
          required: ['text'],
        ),
      ),
      (request) {
        final text = request.arguments!['text'] as String;
        return CallToolResult(
          content: [TextContent(text: text)],
          structuredContent: {'text': text},
        );
      },
    );
  }
}
