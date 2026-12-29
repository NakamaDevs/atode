## Evidence

This version lets the Android app sign in with a passkey and with GitHub
([#22](https://github.com/NakamaDevs/atode/issues/22)). There is no migration.
The files here are test runs from 2026-12-28, before a deploy.

| Check | Result | File |
|---|---|---|
| The passkey settings tests on the old code | Failed, as expected | `red-unit-output.txt` |
| The passkey sign-in tests on the old code: the new Android tests | Failed, as expected | `red-integration-output.txt` |
| The passkey sign-in tests: 91 passed | Passed | `green-passkey-sign-in-output.txt` |
| The sign-in limits, with refused Android passkeys at the production score: 7 passed | Passed | `green-sign-in-limits-output.txt` |

An Android challenge accepts only the certificates of `ATODE_ANDROID_APPS`.
The tests refuse the web origin, the iOS origin and another certificate. The
Android origin does not work for an iOS or a web challenge.

### Not checked

- The deploy, `mise run smoke` and `mise run e2e:deployed` (GH22-AC17).
- A real passkey from an Android device (GH22-AC1, GH22-AC18). Production lists
  three certificates of Play app signing. It is not confirmed which Android
  version reports which one.
