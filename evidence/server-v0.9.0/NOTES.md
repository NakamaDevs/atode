## Evidence

This release adds sign-in with a passkey and the browser hand-off for
clients ([#53](https://github.com/NakamaDevs/atode/issues/53)). An admin
makes an invite link, and a person makes an account with a passkey. There
is no password. A lost passkey has a second passkey, a linked GitHub
account, one recovery code, or a recovery invite. A client opens
`/oauth/authorize` in a browser and gets a one-time code back (PKCE S256),
which it trades for a device session of #54. The server checks WebAuthn
with its own code. The spec is `docs/specs/gh-53-client-sign-in.md`.

Deployed on 2026-12-10: `0.9.0-119296af22d0` (GitHub deployment 8455221070,
https://atode.nakamadevs.com). The deploy wrote the
`before-0.9.0-119296af22d0.dump` database backup first, and the migration
`20261210202508733` ran at the start of the server. The relying party ID
in production is `atode.nakamadevs.com`. See `deploy-output.txt`.

| Check | Result | File |
|---|---|---|
| Sign-in E2E (`e2e/scenarios/gh53_sign_in_test.dart`, in the local E2E run, commit 119296a, local server, headless Chrome with a virtual authenticator, synthetic accounts): an invite makes an account with a passkey, the invite works one time, sign-out and sign-in with the passkey; the extension signs in with a passkey, saves, syncs, and "Sign out" revokes the device; the extension signs in with GitHub and "Allow", and "Deny" stores nothing; `atode login` signs in through the browser and `atode logout` revokes the device; no URL of the run holds a token | 5 passed | `e2e-output.txt` |
| Local E2E (`mise run e2e`, commit 119296a) | 66 passed, 1 skipped | `e2e-output.txt` |
| Smoke against production (`mise run smoke`), with three new checks: the sign-in metadata names the server as the issuer, an authorize request of an unknown client gets 400 and no redirect, and a made-up passkey answer is refused | passed, 17 checks | `smoke-output.txt` |
| Deployed E2E against production (`mise run e2e:deployed`, commit 05e1d66) | 20 passed, 17 skipped (they need a local server, the local stub GitHub, or the local test proxy) | `e2e-deployed-output.txt` |
| `ssh exe.dev share show atode-hdd`: port 8080 is the one public port | passed | `share-show-output.txt` |

Screenshots of the local E2E, with synthetic data: `gh53-hand-off-sign-in.png`
(the page that a client opens), `gh53-hand-off-consent.png` (Allow or Deny
after GitHub), and `gh53-admin-invites.png` (the invite list of the admin
site).

The server tests prove the rules one by one: 459 tests passed, with the
WebAuthn refusals in `test/webauthn_test.dart` and the routes in
`test/integration/passkey_sign_in_test.dart`. `mise run verify` passed on
119296a. Six local reviews read the branch and found no defect of
priority 0 or 1. Their fixes are in the spec under "What the local review
changed".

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
- When a person cancels at GitHub inside a hand-off window, the window
  shows the web app with "sign-in failed". The client stops at its own
  time limit.
- A rollback to 0.8.0 works for saves and reads. Its log then has "Failed
  to apply database migrations" at each start, and an account that has
  only a passkey cannot sign in to the web app until the next roll
  forward. See `docs/deployment.md`.
- One smoke run now makes 3 refused calls, so four runs in 10 minutes
  reach the failure limit (six before).
- Recovery by email is not in this release. It is
  [#55](https://github.com/NakamaDevs/atode/issues/55).
- The admin app has changes in the image and no release of its own. Its
  first release belongs to #13.

Not checked:

- A sign-in with a real passkey on `https://atode.nakamadevs.com`. It
  needs an invite, and the admin site makes invites. The admin sign-in in
  production needs the "Atode Admin" OAuth App of
  [#13](https://github.com/NakamaDevs/atode/issues/13), which the owner
  makes.
- A passkey on a phone through the QR code, and the recovery code on a
  real device. These moved to
  [#22](https://github.com/NakamaDevs/atode/issues/22).
- The sign-in E2E against production: it needs the stub GitHub and a test
  invite, so it runs against a local server only. In production, the
  smoke check shows that the routes answer and refuse.
- The app files (`/.well-known/apple-app-site-association`,
  `assetlinks.json`) with real app IDs. No app exists yet, so both answer
  404 in production.
