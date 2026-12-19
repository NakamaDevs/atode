## Evidence

Each client has "Sign out", and the popup of the extension shows the account
([#110](https://github.com/NakamaDevs/atode/issues/110), spec
`docs/specs/gh-110-handoff-sign-up.md`, GH110-AC11 and GH110-AC12).

| Check | Result | File |
|---|---|---|
| Local E2E (`mise run e2e`) on `ee50a03e`, headless Chrome | 97 passed, 3 skipped | `e2e-output.txt` |
| GH110-AC11 in that run: the popup has the account, "Options", and "Sign out" | passed | `gh110-popup.png` |
| GH110-AC11 in that run: "Sign out" in the popup ends the client in the database | passed | `gh110-popup-signed-out.png` |
| Unit tests of the extension | 164 passed | none |
| Unit tests of the desktop app, with 4 new sign-out tests | 153 passed, 23 skipped | none |
| Unit tests of the mobile app | 117 passed, 8 skipped | none |
| Unit tests of the CLI | 366 passed, 2 skipped | none |

The E2E ran before the rebase onto `c3219ea8`, the Sessions page of the web
app, and before `popup.css` changed `white-space` to `text-wrap`. The GH110 E2E
ran again after both. On `main` the commit has another SHA than `ee50a03e`. The desktop,
mobile, and CLI tests ran before the rebase onto `64133790`. `mise run
verify` ran again in the push.

Known limit: the server can trade a pasted token for a device session. The
extension, the desktop app, and the CLI end that session at sign-out. The
phone apps delete it and do not end it on the server.

Not checked:

- The sync E2E of the phone apps with the new label "Sign out".
- The desktop E2E with a real server. The revoke call has unit tests with a
  fake server.
- The desktop acceptance of the extension. It opens a visible Chrome window.
