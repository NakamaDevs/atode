## Evidence

The Atode MCP server 0.1.1 adds the binary for an Apple Silicon Mac to the
release. The local server is `atode mcp serve` in the `atode` 0.4.1 binary:
`atode-cli-0.4.1-macos-arm64.tar.gz`
([#50](https://github.com/NakamaDevs/atode/issues/50), spec
`docs/specs/gh-50-macos-cli-binary.md`). The tools do not change.

**The macOS binary is not signed with a Developer ID, and Apple did not
notarize it.** It has only the ad hoc signature of the Dart compiler. If a
browser downloaded the archive, macOS refuses to open `atode`. Check the
download first, then remove the quarantine flag:

```sh
shasum -a 256 --check --ignore-missing SHA256SUMS
tar -xzf atode-cli-0.4.1-macos-arm64.tar.gz
xattr -d com.apple.quarantine atode
```

A download with `curl` or `gh` has no flag. After a new version, macOS can
ask for your login password one time when `atode` reads the token that the
old version stored. Install: `docs/cli.md`. Set-up: `docs/mcp.md`.

| Check | Proof | Result |
|---|---|---|
| The build makes one archive with one executable, `atode` (GH50-AC1) | `macos-build-output.txt`; `scripts/test_cli_build.py` | Pass |
| `SHA256SUMS` has a correct line for each of the three archives (GH50-AC4) | `macos-build-output.txt`; `scripts/test_release.py` | Pass |
| The macOS job runs only in the release workflow, never for a pull request (GH50-AC3, GH50-AC5) | `scripts/test_release.py` | Pass |
| The binary from the archive does every CLI check, and `login --token` stores the token in the Keychain (GH34-AC23) | `e2e-output.txt`, `scenarios/gh34_cli_test.dart` | Pass |
| `atode mcp serve` answers an MCP client, and a save reaches the server and the extension (GH29-AC7, GH29-AC10) | `e2e-output.txt`, `scenarios/gh29_mcp_test.dart` | Pass |

Files:

- `macos-build-output.txt`: `mise run cli:build:macos` and
  `release.py sums` on the owner's Mac, with the archive list, the file
  type, the version, and the signature.
- `e2e-output.txt`: `mise run e2e` on the owner's Mac, 54 tests, with a
  local server and synthetic links only. The CLI scenario used the binary
  from the macOS archive (`ATODE_E2E_CLI_BINARY`).

Known limits:

- Both files show a build on the owner's Mac, not the archive of this
  release. The macOS job runs for the first time in the workflow that makes
  this release. The check of the released archive is in the comment on #50.
- The two files name commit `dd10616`. After that run, the work moved onto
  the changelog commit of `alfred-v0.1.0`, and one changelog line moved
  back to `Unreleased`. No code changed, so the checks did not run again.
- No binary for an Intel Mac or for Windows.
- This release also has the switch of the desktop app from #30 and the
  Alfred commands from #28, because it ships the `atode` binary. Their
  proof is in their own issues and in `cli-v0.4.0`. This evidence adds
  only the E2E run.
- The MCP scenario compiles its own binary from the same commit. It did
  not use the binary from the archive.
- The check with the real Claude Code did not run again. The server code
  did not change.

Not checked:

- The Gatekeeper prompt. No test downloaded the archive in a browser.
- Production. No test used the deployed server or a real account.
- The Linux binaries did not run again in containers. Their code changed
  only in the version number.
