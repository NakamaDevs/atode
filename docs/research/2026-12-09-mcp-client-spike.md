# MCP client spike: Claude Code with `dart_mcp` 0.6.0-beta.0

Date: 2026-12-09. Issue: [#29](https://github.com/NakamaDevs/atode/issues/29),
criterion GH29-AC1. Spec: [gh-29-mcp-server.md](../specs/gh-29-mcp-server.md).

## Result

The spike passes. `dart_mcp` 0.6.0-beta.0 is pinned for the local server.

| Transport | Revision that Claude Code and the server use | Tool list | Tool call |
|---|---|---|---|
| stdio | 2025-11-25, after a `server/discover` probe that the server refuses | works | works |
| Streamable HTTP | 2026-07-28 | works | works |

Not measured: the client registration that Claude Code uses. The HTTP spike
server had no authorization, so Claude Code asked for none. The remote
server ([#51](https://github.com/NakamaDevs/atode/issues/51)) must measure
it.

## What ran

- Claude Code 2.1.341 on macOS, with `claude -p`, `--mcp-config <file>`, and
  `--strict-mcp-config`, so no other MCP server of the computer was in the
  run.
- Dart SDK 3.14.1 and `dart_mcp` 0.6.0-beta.0 (published 2026-11-18, 21
  days before the spike). It brings one new package, `json_rpc_2` 4.1.0
  (published 2026-02-18).
- Two servers with one tool, `echo`. They are in
  `packages/atode_mcp/tool/spike_server.dart` and
  `packages/atode_mcp/tool/spike_http_server.dart`. Each records what it
  receives.
- No Atode data: the tool returns its input, `atode-spike-1` or
  `atode-spike-2`.

## stdio

Claude Code answered `atode-spike-1`. The messages, with the echo of the
request removed from the error and the tool-use id replaced:

```text
<- {"jsonrpc":"2.0","id":"server-discover-probe-1","method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"claude-code","title":"Claude Code","version":"2.1.341","description":"Anthropic's agentic coding tool","websiteUrl":"https://claude.com/claude-code"},"io.modelcontextprotocol/clientCapabilities":{"roots":{"listChanged":true},"elicitation":{"form":{},"url":{}},"extensions":{"io.modelcontextprotocol/tasks":{}}}}}}
-> {"jsonrpc":"2.0","error":{"code":-32601,"message":"Unknown method \"server/discover\"."},"id":"server-discover-probe-1"}
<- {"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{"roots":{"listChanged":true},"elicitation":{"form":{},"url":{}}},"clientInfo":{"name":"claude-code","title":"Claude Code","version":"2.1.341","description":"Anthropic's agentic coding tool","websiteUrl":"https://claude.com/claude-code"}},"jsonrpc":"2.0","id":0}
-> {"jsonrpc":"2.0","result":{"protocolVersion":"2025-11-25","capabilities":{"tools":{"listChanged":true}},"serverInfo":{"name":"atode-spike","version":"0.0.0"}},"id":0}
<- {"jsonrpc":"2.0","method":"notifications/initialized"}
<- {"method":"tools/list","jsonrpc":"2.0","id":1}
-> {"jsonrpc":"2.0","result":{"tools":[{"name":"echo","description":"Returns the text that it gets.","inputSchema":{"type":"object","properties":{"text":{"type":"string"}},"required":["text"]},"outputSchema":{"type":"object","properties":{"text":{"type":"string"}},"required":["text"]}}]},"id":1}
<- {"method":"tools/call","params":{"name":"echo","arguments":{"text":"atode-spike-1"},"_meta":{"claudecode/toolUseId":"<id>","progressToken":2}},"jsonrpc":"2.0","id":2}
-> {"jsonrpc":"2.0","result":{"content":[{"text":"atode-spike-1","type":"text"}],"structuredContent":{"text":"atode-spike-1"}},"id":2}
```

What this shows:

- Claude Code first sends `server/discover` with revision 2026-07-28.
- A stdio server of the SDK answers `-32601` to that call.
- Claude Code then sends `initialize` with 2025-11-25, and the server
  agrees.
- The tool has an `outputSchema`, and the result has `structuredContent`.
  Claude Code accepts both.
- The `-32601` answer of `json_rpc_2` holds a copy of the request in
  `error.data.request`. A request never holds an Atode token, because the
  token does not go through MCP. The tools must still not put a secret in a
  request.

## Streamable HTTP

Claude Code answered `atode-spike-2`. The server was on a loopback port.
Each line is one HTTP request, its MCP headers, and the status:

```text
POST /mcp {"mcp-protocol-version":"2026-07-28","mcp-method":"server/discover","accept":"application/json, text/event-stream"} -> 200
POST /mcp {"mcp-protocol-version":"2026-07-28","mcp-method":"tools/list","accept":"application/json, text/event-stream"} -> 200
POST /mcp {"mcp-protocol-version":"2026-07-28","mcp-method":"tools/call","mcp-name":"echo","accept":"application/json, text/event-stream"} -> 200
```

What this shows:

- Claude Code speaks 2026-07-28 over HTTP: `server/discover`, then
  `tools/list`, then `tools/call`, each as one POST with no session id.
- `handleStreamableHttpRequest` of the SDK serves all three.
- So the risk "a client that speaks only 2025-11-25 cannot use the remote
  server" does not apply to Claude Code 2.1.341.

## Facts about the SDK that the code must respect

- `ToolsSupport.callTool` turns any error that is not an `RpcException`
  into a tool error whose text is the error **and its stack trace**. A tool
  handler must catch every error itself (GH29-AC6).
- `registerTool` checks the arguments against the input schema and answers
  with a tool error when they do not match.
- On stdio, standard output is the protocol. Logs go to standard error.

## How to run it again

```sh
dart compile exe -o /tmp/spike_server packages/atode_mcp/tool/spike_server.dart
# mcp.json: {"mcpServers":{"spike":{"command":"/tmp/spike_server","env":{"SPIKE_LOG":"/tmp/spike.log"}}}}
claude -p 'Call the tool mcp__spike__echo with text "atode-spike-1".' \
  --mcp-config mcp.json --strict-mcp-config --allowedTools mcp__spike__echo
```
