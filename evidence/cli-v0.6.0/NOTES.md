## Evidence

This release makes `atode login` sign in through the browser
([#53](https://github.com/NakamaDevs/atode/issues/53)). The CLI listens on
`127.0.0.1` on a free port, opens the sign-in page of the server, and gets
a one-time code back (PKCE S256). The person signs in with a passkey, or
with GitHub and then "Allow", and copies no token. `--no-browser` prints
the address. `--token` and `ATODE_TOKEN` work as before. `atode logout`
ends the device session on the server. It needs the server 0.9.0 or
later. The spec is `docs/specs/gh-53-client-sign-in.md`.

| Check | Result | File |
|---|---|---|
| Sign-in E2E (`e2e/scenarios/gh53_sign_in_test.dart`, in the local E2E run, commit 119296a, local server, headless Chrome with a virtual authenticator, synthetic accounts): an invite makes an account with a passkey, the invite works one time, sign-out and sign-in with the passkey; the extension signs in with a passkey, saves, syncs, and "Sign out" revokes the device; the extension signs in with GitHub and "Allow", and "Deny" stores nothing; `atode login` signs in through the browser and `atode logout` revokes the device; no URL of the run holds a token | 5 passed | `e2e-output.txt` |
| Local E2E (`mise run e2e`, commit 119296a) | 66 passed, 1 skipped | `e2e-output.txt` |

The E2E ran `dart bin/atode.dart login --no-browser` on macOS with a
Keychain profile of its own, opened the printed address in headless
Chrome, and then ran `atode logout`. The CLI tests (306) passed in
`mise run verify` on 119296a.

Known limits:

- The E2E uses the virtual authenticator of Chrome DevTools in headless
  Chrome. No check used a real authenticator, Touch ID, a security key,
  or a phone with a QR code. Those are steps for the owner (see "Not
  checked").
- Most tests were written together with the code, not before it. The
  spike and the WebAuthn check had their tests first.
- A client that still has the old server address
  (`https://atode-hdd.exe.xyz/`) cannot sign in through the browser: the
  answer names the new host as the issuer, and the client refuses it. Set
  `https://atode.nakamadevs.com/` first. The token sign-in still works on
  the old address.
- The address of `--no-browser` works in a browser on the same computer
  only. A computer with no browser uses `atode login --token`.
- The opener gets 15 seconds. After that, the CLI prints the address and
  keeps waiting, 5 minutes in total.

Not checked:

- A sign-in with a real passkey on `https://atode.nakamadevs.com`. It
  needs an invite, and the admin site makes invites. The admin sign-in in
  production needs the "Atode Admin" OAuth App of
  [#13](https://github.com/NakamaDevs/atode/issues/13), which the owner
  makes.
- A passkey on a phone through the QR code, and the recovery code on a
  real device. These moved to
  [#22](https://github.com/NakamaDevs/atode/issues/22).
- The release binary on Linux with a real browser. The unit tests cover
  the opener and the listener with fakes, and the E2E ran on macOS.
