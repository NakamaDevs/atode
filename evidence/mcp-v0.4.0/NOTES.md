## Evidence

The MCP server gets no delete tool
([#69](https://github.com/NakamaDevs/atode/issues/69), spec
`docs/specs/gh-69-archive-delete.md`, decision 7). A delete cannot be
undone, and a tool call has no confirmation that a person sees.
`docs/mcp.md` says so. The CLI has `atode delete` for archived links.

This release also carries the client changes of #41 (links carry
`customAttributes`; the tools do not show or change them yet), #63
(Serverpod client 4.2.0), and #36 (no change to the MCP server).

| Check | Result | File |
|---|---|---|
| GH69-AC10: no tool deletes a link (`packages/atode_mcp/test/tools_test.dart`) | passed | — |
| MCP unit tests on `062c5f54` | 61 passed | — |
| MCP E2E (`e2e/scenarios/gh29_mcp_test.dart`) on `062c5f54`, local server | 7 passed | `e2e-output.txt` |
| Full local E2E (`mise run e2e`) on `b3326425` | 68 passed, 2 skipped | `evidence/chrome-extension-v0.11.0/e2e-output.txt` |

Not checked: the MCP server against the production server. The MCP E2E
runs against a local server only, by design (`gh29_mcp_test.dart`), as in
the earlier MCP releases. The deployed E2E of server image
`0.13.0-ddb3d5ce1f2f` passed (`evidence/chrome-extension-v0.11.0/`).
