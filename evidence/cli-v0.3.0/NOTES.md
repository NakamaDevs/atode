## Evidence

The Atode CLI 0.3.0 adds `atode mcp serve`, the local Atode MCP server
([#29](https://github.com/NakamaDevs/atode/issues/29), spec
`docs/specs/gh-29-mcp-server.md`). The release `mcp-v0.1.0` has the full
criterion table. Set-up: `docs/mcp.md`.

| Check | Proof | Result |
|---|---|---|
| `atode mcp serve` answers an MCP client on stdio (GH29-AC7) | `e2e-output.txt`, `scenarios/gh29_mcp_test.dart` | Pass |
| A save through MCP reaches the server and the extension (GH29-AC10) | `e2e-output.txt`; `claude-code-check-output.txt` | Pass |
| The commands of 0.2.0 still work (GH34-AC23, GH34-AC14) | `e2e-output.txt`, `scenarios/gh34_cli_test.dart` | Pass |
| Both Linux binaries run and serve MCP | `linux-binaries-output.txt` | Pass |

Files:

- `e2e-output.txt`: `mise run e2e` on the owner's Mac, 46 tests, with the
  compiled binary, a local server, and synthetic links only.
- `claude-code-check-output.txt`: Claude Code 2.1.341 saves and finds one
  synthetic link through `atode mcp serve`.
- `linux-binaries-output.txt`: both Linux binaries from
  `mise run cli:build` in Debian containers (x64 under emulation).

Known limits:

- No macOS binary in the release (#50).
- Sign-in is with a pasted token. Sign-in in the browser waits for #27.
- `atode` now waits at most 2 seconds for its output when it ends.

Not checked:

- Production. No test used the deployed server or a real account.
- `mise run cli:check:secret-service` did not run again for this release.
  The vault code did not change.
