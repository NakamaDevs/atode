## Evidence

The web app has no change but its generated client. This release records the change of its
session on the server ([#54](https://github.com/NakamaDevs/atode/issues/54)):
the session cookie now slides. It lasts 30 days from the last use, and the
server sends a new cookie about once a day. It ships in the server image
`0.8.0-ec733983d6b2`. See `evidence/server-v0.8.0/`. The spec is `docs/specs/gh-54-refresh-tokens.md`.

| Check | Result | File |
|---|---|---|
| Device session E2E (`e2e/scenarios/gh54_device_session_test.dart`, commit ec73398, local server, synthetic tokens): rotation, reuse detection, the trade of a pasted token, silent refresh in the CLI and in the extension, the 30-day idle rule, revoke through the web app call, the trade of a token that an earlier extension stored, the server's own token, and no token in any output | 6 passed | `gh54-e2e-output.txt` |
| Local E2E (`mise run e2e`, commit ec73398) | 61 passed, 1 skipped | `e2e-output.txt` |

The server tests GH54-AC19 to AC22 prove the sliding session, the cookie
that is set again, and the idle end at 30 days. The web app checks in the
local E2E passed with the new session.

Known limits:

- The device list shows a device that the cleanup signed out as revoked.
- No check waited 30 real days.

Not checked:

- A real GitHub sign-in in production after the deploy. The smoke check
  shows that sign-in redirects to GitHub.
