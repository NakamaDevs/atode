## Evidence

This release adds device sessions
([#54](https://github.com/NakamaDevs/atode/issues/54)). A client trades its
`atode_` token one time for an access token (1 hour) and a rotating refresh
token. Every token and every web session ends after 30 days with no use. A
cleanup at start and once a day deletes the idle and revoked rows. The spec is `docs/specs/gh-54-refresh-tokens.md`.

Deployed on 2026-12-10: `0.8.0-ec733983d6b2` (GitHub deployment 8434911740,
https://atode.nakamadevs.com). The deploy wrote the
`before-0.8.0-ec733983d6b2.dump` database backup first, and the migration
`20261210072226948` ran at the start of the server. See
`deploy-output.txt`.

| Check | Result | File |
|---|---|---|
| Device session E2E (`e2e/scenarios/gh54_device_session_test.dart`, commit ec73398, local server, synthetic tokens): rotation, reuse detection, the trade of a pasted token, silent refresh in the CLI and in the extension, the 30-day idle rule, revoke through the web app call, the trade of a token that an earlier extension stored, the server's own token, and no token in any output | 6 passed | `gh54-e2e-output.txt` |
| Local E2E (`mise run e2e`, commit ec73398) | 61 passed, 1 skipped | `e2e-output.txt` |
| Smoke against production (`mise run smoke`), with the two new device checks | passed, 12 checks | `smoke-output.txt` |
| Deployed E2E against production (`mise run e2e:deployed`) | 20 passed, 12 skipped (they need a local server, the local stub GitHub, or the local test proxy) | `e2e-deployed-output.txt` |
| `ssh exe.dev share show atode-hdd`: port 8080 is the one public port | passed | `share-show-output.txt` |

The server integration tests prove the rules one by one (GH54-AC1 to AC23
in `test/integration/device_sessions_test.dart`, 35 tests): idle rejection
at 30 days, the cleanup, revoke and rotate delete the rows, and reuse
detection after the cleanup. `mise run verify` passed on ec73398.

Known limits:

- The E2E moves time by changing the times of rows in its own database.
  No check waited 30 real days or 1 real hour.
- The E2E shows the trade of a stored token (the migration) with the
  extension. For the CLI, unit tests show it (GH54-AC33): a check cannot
  put an old entry in the macOS Keychain without a prompt on the screen.
- The server's own token (`atodeApiToken`) is not traded and has no idle
  limit, because the smoke check and the deployed E2E use it. This is an
  exception to the 30-day rule.
- A client that saved a link is not deleted by the cleanup, because the
  link refers to it. The cleanup marks it revoked.
- The admin session keeps its fixed 7 days.
- A web session row from before this release counts its 30 days from its
  creation, so a session that had ended can work again until then.
- A rollback to 0.7.0 after this migration breaks the web sign-in. Roll
  forward, or restore the backup.

Not checked:

- The device session E2E against production: it changes row times, so it
  runs against a local server only. In production, the smoke check shows
  that the `device` endpoint answers and does not trade the token of the
  check.
- The cleanup after one day of run time. The cleanup at start ran.
