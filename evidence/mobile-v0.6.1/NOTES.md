## Evidence

This release changes the Sync screen on iOS and Android
([#22](https://github.com/NakamaDevs/atode/issues/22)). It follows the
owner's first passkey test on TestFlight build 0.6.0 (6301).

- The screen starts with one line about the connection: "Sync is off.",
  "Connected to `<host>` with a saved token.", or "Signed in with a passkey
  as `<name>`, on `<host>`." (GH22-AC19).
- When the iOS passkey sheet stops, the message names the passkey host
  (GH22-AC20). iOS gives `ASAuthorizationError.canceled` both for a cancel
  and for a sheet with no passkey, so the message names both causes. The
  spec records what iOS allows, under "What iOS tells the app".

The server still refuses iOS passkey sign-ins on purpose, until a deploy
sets `ATODE_IOS_PASSKEY_ORIGINS`. The owner's account has no passkey in
production yet. The owner makes one in the web app first.

| Check | Result | File |
|---|---|---|
| Spec and tests written first, before the code | 6 tests failed, as expected | `app-tests-fail-first.txt` |
| `mise run mobile:check` on `51fa34f8`: Pigeon output, analyze, and the app tests | 80 passed, 8 skipped | `mobile-check-output.txt` |
| The passkey and sync tests (GH20, GH22-AC11 to AC13, AC15, AC19, AC20) | 26 passed | `passkey-and-sync-tests-output.txt` |

The Swift code did not change in this release. Not checked before the
release: the new screen on a real iPhone. The owner sees it in this
TestFlight build.
