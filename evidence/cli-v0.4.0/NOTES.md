## Evidence

This release adds the commands that the Alfred workflow calls
([#28](https://github.com/NakamaDevs/atode/issues/28)): `atode alfred
search`, `atode alfred save`, and `atode alfred sync`. The workflow is the
release `alfred-v0.1.0`.

| Criteria | Proof | Result |
|---|---|---|
| GH28-AC3, AC4, AC6, AC8: the Script Filter JSON, the signed-out item, the sync rule, and the save texts | `alfred-unit-test-output.txt` | Pass, 24 tests |
| GH28-AC5, AC10, AC12: the compiled binary under the script of the workflow, with a local server | `alfred-e2e-output.txt` | Pass, 8 of 8 |

The release also holds the change of #30 that was on main: `atode mcp
serve` stops when the desktop app turned the MCP server off. Its tests are
in the package, and `mise run verify` passed before the push.

Known limits:

- The commands are for the workflow. Their output is the Script Filter
  JSON of Alfred and the text of a notification, not the `--json` format
  of the other commands.
- The archives hold the Linux binaries. The workflow needs the macOS
  binary, which a person builds with `mise run cli:build` (#50).

Not checked:

- The commands under a real Alfred.
- The Linux binaries of this version in a container.
