## Evidence

First release of the Atode CLI ([#34](https://github.com/NakamaDevs/atode/issues/34),
spec `docs/specs/gh-34-cli.md`). It has the Linux x64 and Linux arm64
binaries. Sign-in is with a pasted token.

| Criterion | Proof | Result |
|---|---|---|
| GH34-AC1 package in `verify`; `lib/src/sync/` is pure Dart | `mise run verify`; `test/sync/pure_dart_test.dart` | Pass |
| GH34-AC2 `mise run cli:build` | `scripts/test_cli_build.py`; `linux-binaries-output.txt` | Pass |
| GH34-AC5 `login --token` | Unit tests; `e2e-output.txt` | Pass |
| GH34-AC6 Keychain and Secret Service | `dart test --run-skipped --tags keychain` on the owner's Mac (1 test, pass); `cli-secret-service-output.txt`; `e2e-output.txt` | Pass |
| GH34-AC7 `ATODE_TOKEN` | Unit tests; `cli-secret-service-output.txt` (no D-Bus session) | Pass |
| GH34-AC8 `logout` | Unit tests; `e2e-output.txt` | Pass |
| GH34-AC9 file store, modes, lock | `linkStoreContract` on files; unit tests; `e2e-output.txt` | Pass |
| GH34-AC10 save with no network | Unit tests; `e2e-output.txt` | Pass |
| GH34-AC11 batches of 100 | Unit test through `ServerpodSyncBackend`: 120 saves make 2 `update` calls | Pass |
| GH34-AC12 `429` backoff | Unit tests with a fake clock and a seeded random source | Pass |
| GH34-AC13 `list` | Unit test with golden output | Pass |
| GH34-AC14 search under 200 ms for 10,000 links | `e2e-output.txt`: the compiled binary on the owner's Mac, 5 runs | Pass |
| GH34-AC15 `open`, `read`, `unread`, `archive` | Unit tests; `e2e-output.txt` | Pass |
| GH34-AC16 `--json` | Unit tests; `e2e-output.txt` | Pass |
| GH34-AC17 exit codes | Unit tests | Pass |
| GH34-AC23 the binary against a real local server | `e2e-output.txt`, `scenarios/gh34_cli_test.dart` | Pass |

Files:

- `e2e-output.txt`: the CLI scenario of the E2E suite on the owner's Mac.
  It runs the compiled binary against a local server with a new database,
  a random token, and synthetic links only. Search of 10,003 links took 94
  to 95 ms in 5 runs.
- `cli-secret-service-output.txt`: `mise run cli:check:secret-service`. The
  Linux vault stores, reads, replaces, and deletes a synthetic token through
  `secret-tool` and GNOME Keyring in a Debian container.
- `linux-binaries-output.txt`: both Linux binaries from `mise run cli:build`
  run in Debian containers (x64 under emulation, arm64 natively).

Known limits:

- No macOS binary in this release. The release workflow builds on
  `ubuntu-latest`, and Dart cross-compiles only to Linux. The macOS job is
  the next step. Until then, `mise run cli:build` builds the binary on a
  Mac.
- Sign-in is with a pasted token. Sign-in in the browser waits for #27.
  Criteria GH34-AC3, AC4, AC18, and AC19 are not in this release.
- The server lets a token read links but not the name of its account, so
  `login` and `whoami` show the server URL, not the GitHub login.
- `logout` deletes the local token. It cannot revoke the client on the
  server; do that in the web app.
- The macOS binary is not signed. macOS can ask for the login password when
  a new build reads a Keychain entry that an older build stored.

Not checked:

- Production. No test used the deployed server or a real account.
- The Linux binaries with a real desktop keyring. The check used GNOME
  Keyring in a container.
- The other scenarios of `mise run e2e` after this change. `mise run verify`
  passed.
- The Linux x64 binary on a real x64 computer. It ran under emulation on an
  Apple Silicon Mac.
- KWallet, and `xdg-open` for `atode open` on Linux.
