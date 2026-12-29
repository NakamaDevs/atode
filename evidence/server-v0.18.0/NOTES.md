## Evidence

This version lets the Android app sign in with a passkey and with GitHub
([#22](https://github.com/NakamaDevs/atode/issues/22)). There is no migration.
Production runs this version since December 28, 2026. The deployed build is
`0.18.0-deac69b4778d`, GitHub deployment 8922811027. The tag is on a later commit, which adds
this evidence.

Version 0.17.2 was not deployed or released. This version includes its changes,
with the privacy policy text of
[#169](https://github.com/NakamaDevs/atode/issues/169).

| Check | Result | File |
|---|---|---|
| `mise run deploy` | Passed | `deploy-output.txt` |
| `mise run smoke`, with the Android checks (GH22-AC17) | Passed | `smoke-output.txt` |
| `mise run schema:deployed` | Passed | `schema-deployed-output.txt` |
| `mise run e2e:deployed` (GH22-AC17) | Passed | `e2e-deployed-output.txt` |
| `/privacy` on production shows the date December 28, 2026 | Passed | none |
| `mise run verify` at `deac69b4` | Passed (pre-push hook) | none |
| The passkey settings tests on the old code | Failed, as expected | `red-unit-output.txt` |
| The passkey sign-in tests on the old code: the new Android tests | Failed, as expected | `red-integration-output.txt` |
| The passkey sign-in tests: 91 passed | Passed | `green-passkey-sign-in-output.txt` |
| The sign-in limits, with refused Android passkeys at the production score: 7 passed | Passed | `green-sign-in-limits-output.txt` |

An Android challenge accepts only the certificates of `ATODE_ANDROID_APPS`.
The tests refuse the web origin, the iOS origin and another certificate. The
Android origin does not work for an iOS or a web challenge.

### Not checked

- The web app in a real browser with the owner's account.
- The self-hosting files with this image: they still use server 0.16.1.
- A real passkey from an Android device (GH22-AC1, GH22-AC18). Production lists
  three certificates of Play app signing. It is not confirmed which Android
  version reports which one.
