## Evidence

First release of the Atode MCP server ([#29](https://github.com/NakamaDevs/atode/issues/29),
spec `docs/specs/gh-29-mcp-server.md`). It is the local server:
`atode mcp serve` in the `atode` binary, over standard input and output.
The archives of this release are the Linux binaries of the Atode CLI 0.2.0.
Set-up: `docs/mcp.md`.

```sh
atode login --token --profile mcp
claude mcp add atode -- atode mcp serve
```

| Criterion | Proof | Result |
|---|---|---|
| GH29-AC1 spike with Claude Code | `docs/research/2026-12-09-mcp-client-spike.md`: stdio and Streamable HTTP both work with `dart_mcp` 0.6.0-beta.0 | Pass |
| GH29-AC2 exactly five tools, each with an input and an output schema | Unit tests on the VM and in Chrome, with the `dart_mcp` client; `e2e-output.txt` | Pass |
| GH29-AC3 `save_link` | Unit tests; `e2e-output.txt` | Pass |
| GH29-AC4 `search_links`, `list_links`, `get_link` | Unit tests; `e2e-output.txt` | Pass |
| GH29-AC5 `set_link_state` | Unit tests; `e2e-output.txt` | Pass |
| GH29-AC6 no stack trace, token, or error text in a result | Unit tests, also with calls that are not well formed | Pass |
| GH29-AC7 `atode mcp serve` on stdio, logs on standard error only | `e2e-output.txt` (the compiled binary); `linux-binaries-output.txt` | Pass |
| GH29-AC8 no token: a tool says how to sign in | Unit tests; `e2e-output.txt`; `linux-binaries-output.txt` | Pass |
| GH29-AC10 `save_link` reaches the server and the extension | `e2e-output.txt`, `scenarios/gh29_mcp_test.dart`; `claude-code-check-output.txt` | Pass |

Files:

- `e2e-output.txt`: `mise run e2e` on the owner's Mac, 39 tests. The MCP
  scenario runs the compiled binary with a `dart_mcp` client against a local
  server with a new database, a random token, and synthetic links. The
  extension popup then shows the link that `save_link` saved.
- `claude-code-check-output.txt`: Claude Code 2.1.341 starts
  `atode mcp serve`, saves one synthetic link, and finds it. The local
  server has the link.
- `linux-binaries-output.txt`: both Linux binaries answer the MCP
  handshake, list the five tools, and return the sign-in error, in Debian
  containers (x64 under emulation).

Known limits:

- No remote server. `/mcp` over Streamable HTTP with MCP authorization is
  [#51](https://github.com/NakamaDevs/atode/issues/51).
- Sign-in is with a pasted token (`atode login --token --profile mcp`).
  Sign-in in the browser waits for #27.
- GH29-AC9, the on and off switch of the desktop app, moves to #30.
- No macOS binary in the release (#50). On a Mac, build it with
  `mise run cli:build`.
- `dart_mcp` 0.6.0-beta.0 is a beta.
- `unread` does not take a link out of the archive, and no tool deletes a
  link.
- After a failed sync, a read tries the server again only after 30 seconds.
- The server ends up to 2 seconds after the client closes, when a sync was
  in flight.
- A link title is data from a web page. The server removes control and
  invisible characters, but an assistant can still read a title as an
  instruction.

Not checked:

- Production. No test used the deployed server, a real account, or a real
  link. The "Done when" line "finds it in the extension" is proved on the
  local stack, not with the owner's extension.
- MCP clients other than Claude Code 2.1.341 and the `dart_mcp` client.
- The Linux binaries with a real desktop keyring, and the x64 binary on a
  real x64 computer.
- Two tool calls and a second `atode` process that write at the same time.
  The file lock covers it by design; no stress test ran.
