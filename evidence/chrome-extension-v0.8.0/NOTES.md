## Evidence

This release adds "Sign in" to the options page
([#53](https://github.com/NakamaDevs/atode/issues/53)). It opens the
sign-in page of the server in a browser window
(`chrome.identity.launchWebAuthFlow`). The person signs in with a passkey,
or with GitHub and then "Allow", and copies no token. The page shows
"Signed in as <name> (Chrome on <system>)", and "Sign out" ends the device
on the server. The token field stays under "Use a token instead". It needs
the server 0.9.0 or later. The spec is `docs/specs/gh-53-client-sign-in.md`.

The manifest now has a `key`, so the extension ID is
`hcmmleoimidfhekojfiemiehkocohfod` on every computer. The server accepts
the redirect of this ID only. **The ID of an unpacked install changes with
this version.** Chrome keeps the settings and the local links by ID, so
the new build starts empty. Before the update, let the old build sync.
Then remove the old entry in `chrome://extensions`, load the new build,
and sign in again.

| Check | Result | File |
|---|---|---|
| Sign-in E2E (`e2e/scenarios/gh53_sign_in_test.dart`, in the local E2E run, commit 119296a, local server, headless Chrome with a virtual authenticator, synthetic accounts): an invite makes an account with a passkey, the invite works one time, sign-out and sign-in with the passkey; the extension signs in with a passkey, saves, syncs, and "Sign out" revokes the device; the extension signs in with GitHub and "Allow", and "Deny" stores nothing; `atode login` signs in through the browser and `atode logout` revokes the device; no URL of the run holds a token | 5 passed | `e2e-output.txt` |
| Local E2E (`mise run e2e`, commit 119296a) | 66 passed, 1 skipped | `e2e-output.txt` |

Screenshots of the local E2E, with synthetic data:
`gh53-options-signed-out.png`, `gh53-hand-off-sign-in.png` (the window of
the server), and `gh53-options-signed-in.png`.

The sign-in E2E ran the built extension in headless Chrome. The extension
tests (91) passed in `mise run verify` on 119296a.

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
- The private key of the manifest `key` was deleted. Nothing in the
  project can sign a package for this ID outside the Chrome Web Store.
- The new permission is `identity`. Chrome shows no warning for it.

Not checked:

- A sign-in with a real passkey on `https://atode.nakamadevs.com`. It
  needs an invite, and the admin site makes invites. The admin sign-in in
  production needs the "Atode Admin" OAuth App of
  [#13](https://github.com/NakamaDevs/atode/issues/13), which the owner
  makes.
- A passkey on a phone through the QR code, and the recovery code on a
  real device. These moved to
  [#22](https://github.com/NakamaDevs/atode/issues/22).
- The Chrome Web Store with a manifest that has a `key`. The extension is
  not in the store.
- The update of an existing unpacked install by hand, as described above.
