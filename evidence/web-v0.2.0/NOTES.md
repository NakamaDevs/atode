## Evidence

This release adds the passkey to the web app
([#53](https://github.com/NakamaDevs/atode/issues/53)): "Sign in with a
passkey", the invite page (`/invite`), the recovery page (`/recover`), and
a "Sign-in" section to add, rename, and delete passkeys, to make a new
recovery code, and to add GitHub sign-in. The device list shows how each
device signed in. It ships in the server image `0.9.0-119296af22d0`. See
`evidence/server-v0.9.0/`. The spec is `docs/specs/gh-53-client-sign-in.md`.

| Check | Result | File |
|---|---|---|
| Sign-in E2E (`e2e/scenarios/gh53_sign_in_test.dart`, in the local E2E run, commit 119296a, local server, headless Chrome with a virtual authenticator, synthetic accounts): an invite makes an account with a passkey, the invite works one time, sign-out and sign-in with the passkey; the extension signs in with a passkey, saves, syncs, and "Sign out" revokes the device; the extension signs in with GitHub and "Allow", and "Deny" stores nothing; `atode login` signs in through the browser and `atode logout` revokes the device; no URL of the run holds a token | 5 passed | `e2e-output.txt` |
| Local E2E (`mise run e2e`, commit 119296a) | 66 passed, 1 skipped | `e2e-output.txt` |

Screenshots of the local E2E, with synthetic data: `gh53-web-sign-in.png`,
`gh53-web-invite.png`, `gh53-web-signed-up.png` (after the recovery code
panel was closed), and `gh53-web-device.png` (a device that signed in with
a passkey). No screenshot shows a recovery code or an invite code.

The web app tests (55) passed in `mise run verify` on 119296a.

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
- The recovery code shows one time. A person who closes the panel
  without a copy makes a new code in the "Sign-in" section.

Not checked:

- A sign-in with a real passkey on `https://atode.nakamadevs.com`. It
  needs an invite, and the admin site makes invites. The admin sign-in in
  production needs the "Atode Admin" OAuth App of
  [#13](https://github.com/NakamaDevs/atode/issues/13), which the owner
  makes.
- A passkey on a phone through the QR code, and the recovery code on a
  real device. These moved to
  [#22](https://github.com/NakamaDevs/atode/issues/22).
