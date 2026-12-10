## Evidence

This release makes the extension trade its token for a device session
([#54](https://github.com/NakamaDevs/atode/issues/54)). The refresh token
replaces the pasted token in `chrome.storage.local`, and the access token
is only in `chrome.storage.session`. An extension that already has a token
trades it at its next sync. The options page no longer shows the stored
token: the field is empty, and a save with the empty field keeps the
sign-in. It needs the server 0.8.0 or later. The spec is `docs/specs/gh-54-refresh-tokens.md`.

| Check | Result | File |
|---|---|---|
| Device session E2E (`e2e/scenarios/gh54_device_session_test.dart`, commit ec73398, local server, synthetic tokens): rotation, reuse detection, the trade of a pasted token, silent refresh in the CLI and in the extension, the 30-day idle rule, revoke through the web app call, the trade of a token that an earlier extension stored, the server's own token, and no token in any output | 6 passed | `gh54-e2e-output.txt` |
| Local E2E (`mise run e2e`, commit ec73398) | 61 passed, 1 skipped | `e2e-output.txt` |

The device session E2E ran the built extension in Chrome (GH54-AC44). The
extension tests (65) and the tests of the store in `packages/atode_local`
passed in `mise run verify` on ec73398.

Known limits:

- The E2E moves time by changing the times of rows in its own database.
  No check waited 30 real days or 1 real hour.
- The E2E shows the trade of a stored token (the migration) with the
  extension. For the CLI, unit tests show it (GH54-AC33): a check cannot
  put an old entry in the macOS Keychain without a prompt on the screen.
- A browser that makes no sync for 30 days is signed out. Paste a new
  token from the web app.

Not checked:

- The desktop acceptance by a person in the owner's Chrome profile.
- An update from 0.6.1 through the Chrome update path. The E2E put a
  token of the old form in the storage of the new build.
