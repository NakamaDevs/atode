## Evidence

This release makes `atode login --token` trade the pasted token for a
device session ([#54](https://github.com/NakamaDevs/atode/issues/54)). The
profile entry in the Keychain or the Secret Service holds an access token
and a refresh token, and each command refreshes them when needed. A profile
of an earlier version trades its token at its next call. With `ATODE_TOKEN`
there is no trade. It needs the server 0.8.0 or later. The spec is `docs/specs/gh-54-refresh-tokens.md`.

| Check | Result | File |
|---|---|---|
| Device session E2E (`e2e/scenarios/gh54_device_session_test.dart`, commit ec73398, local server, synthetic tokens): rotation, reuse detection, the trade of a pasted token, silent refresh in the CLI and in the extension, the 30-day idle rule, revoke through the web app call, the trade of a token that an earlier extension stored, the server's own token, and no token in any output | 6 passed | `gh54-e2e-output.txt` |
| Local E2E (`mise run e2e`, commit ec73398) | 61 passed, 1 skipped | `e2e-output.txt` |

The package tests cover GH54-AC24 to AC37: `DeviceAuth` in
`packages/atode_client` (22 tests), and the store, the lock, the login, and
the migration in `packages/atode_cli` (12 tests in
`test/cli/device_session_test.dart`). `mise run verify` passed on ec73398.

Known limits:

- The E2E moves time by changing the times of rows in its own database.
  No check waited 30 real days or 1 real hour.
- The E2E shows the trade of a stored token (the migration) with the
  extension. For the CLI, unit tests show it (GH54-AC33): a check cannot
  put an old entry in the macOS Keychain without a prompt on the screen.
- When the login trades the token and the secret store then refuses the
  write, the pair is lost. Rotate the token in the web app and sign in
  again.
- The checkpoint of a GoodLinks import that was made before the trade is
  for other credentials. Run the import with `--restart`.
- `atode logout` deletes the tokens of the profile. The session on the
  server ends after 30 idle days or with a revoke in the web app.

Not checked:

- The Linux binaries of this version, and the Secret Service store, in a
  container.
- The E2E used the macOS Keychain of the test machine with synthetic
  profiles, which the run deleted.
