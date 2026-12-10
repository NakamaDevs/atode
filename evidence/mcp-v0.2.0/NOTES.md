## Evidence

The MCP server is `atode mcp serve` in the `atode` binary. This release
ships the CLI 0.5.0 code: the profile holds a device session and refreshes
it, also in a server process that runs for days
([#54](https://github.com/NakamaDevs/atode/issues/54)). It needs the server
0.8.0 or later. The spec is `docs/specs/gh-54-refresh-tokens.md`.

| Check | Result | File |
|---|---|---|
| Device session E2E (`e2e/scenarios/gh54_device_session_test.dart`, commit ec73398, local server, synthetic tokens): rotation, reuse detection, the trade of a pasted token, silent refresh in the CLI and in the extension, the 30-day idle rule, revoke through the web app call, the trade of a token that an earlier extension stored, the server's own token, and no token in any output | 6 passed | `gh54-e2e-output.txt` |
| Local E2E (`mise run e2e`, commit ec73398) | 61 passed, 1 skipped | `e2e-output.txt` |

The MCP check in the local E2E (`scenarios/gh29_mcp_test.dart`) passed with
this code. See `evidence/cli-v0.5.0/` for the CLI notes.

Known limits:

- The E2E moves time by changing the times of rows in its own database.
  No check waited 30 real days or 1 real hour.
- The E2E shows the trade of a stored token (the migration) with the
  extension. For the CLI, unit tests show it (GH54-AC33): a check cannot
  put an old entry in the macOS Keychain without a prompt on the screen.

Not checked:

- A refresh inside an MCP server process that ran for more than 1 hour.
  The unit tests of `DeviceAuth` cover a refresh in one long-lived object.
- The real Claude Code or Claude Desktop with this version.
