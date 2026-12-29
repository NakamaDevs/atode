## Evidence

This release adds the sign-in with a passkey and with GitHub to the Android
app ([#22](https://github.com/NakamaDevs/atode/issues/22)). The spec is
`docs/specs/gh-22-mobile-sign-in.md`. All runs are from 2026-12-28, with a
local server, a stub GitHub, and synthetic data.

### Sign in with GitHub on the Android emulator

| Way | Emulator | Result | File |
|---|---|---|---|
| App Link in a Custom Tab, `mise run mobile:e2e:sign-in` | Android 15, Chrome 124 | Passed | `sign-in-e2e-output.txt`, `sign-in-*.png` |
| Auth Tab, a script that ran one time and is not in the repository | Android 15, Chrome 159 | Passed, but only for a cancel and a refused redirect | `auth-tab-output.txt`, `auth-tab-*.png` |

The first run proves GH22-AC16 on Android: the sign-in, one shared link on the
server, one "Android app" in the device list, and Revoke. The check of the list
and Revoke use the account calls of the web app, not its page. After Revoke, the
app says "Sync failed: the server refused the token." It does not say "sign in
again".

The first run also proves these points:

- With no Auth Tab and no verified App Link, the app shows no GitHub button.
- A closed browser stores nothing.
- The state, the code, the PKCE verifier and the tokens of the run are in no
  line of the Android log. The test reads their values from the traffic.

A test build names `127.0.0.1` in its App Link, and `pm set-app-links` sets the
state that Android gives a verified host. The app code of that run is the app
code of this release. The run was before its commit, so the output names an
earlier commit "with local changes". A rebase then changed all SHAs in these
files. After that run, one part of the test
changed: how it reads the traffic. The Auth Tab run used the changed part.

The Auth Tab run shows the GitHub button with no verified App Link. Chrome
then refused the redirect, because `127.0.0.1` has no `assetlinks.json`, and
the app said why. A sign-in that **works** through the Auth Tab needs the app
from Google Play and the deployed server.

### What Android does with no passkey

On the Android 15 emulator, Android showed only the bar "Sign in another way"
when no passkey was there. A closed bar gives the app a cancel. So the message
of a cancel names the missing passkey too.

### Checks

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` and the release APK: 231 passed, 26 skipped | Passed | `mobile-check-output.txt` |
| The share E2E on the release APK: 6 of 6 timing runs saved | Passed | `share-e2e-output.txt` |
| `mise run mobile:e2e`: all checks of the app passed, but the step with Chrome stopped | Failed | `mobile-e2e-output.txt`, `mobile-e2e-chrome-failure.png` |

The failure of `mobile:e2e` is
[#172](https://github.com/NakamaDevs/atode/issues/172): the page is on the
screen, but the script does not find it. So the offline share from Chrome has
**no result** for 0.10.0.

The release builds now read the App Link host in the finished file. They stop
when it is a local host. The release APK passed, and the test APK was refused.

### Known limits

- The APK of the GitHub release has a debug key, so it signs in with a token
  only.
- With a self-hosted server, only the token is promised.

### Not checked

- A real passkey on Android, and the certificate that the device reports
  (GH22-AC1, GH22-AC18).
- A complete GitHub sign-in through the Auth Tab with the app from Google Play.
- A real phone or tablet, and an Android version other than 15.
- The GitHub sign-in end to end on iOS, and a new iOS build. The Dart tests of
  iOS passed.
- The App Bundle for Google Play. It needs the upload key.
- The app data folder of Android, in a search for the token.
