## Evidence

This release adds "Sign in with a passkey" on iOS
([#22](https://github.com/NakamaDevs/atode/issues/22)). The app has the
associated domain `webcredentials:atode.nakamadevs.com`. It also holds the
Serverpod client 4.2.0 (#63), the `customAttributes` of links (#41), and
the archive changes (#69).

**The passkey sign-in is refused at this stage, on purpose.** The server
`0.13.0-ddb3d5ce1f2f` has an empty `ATODE_IOS_PASSKEY_ORIGINS`. It refuses
each iOS sign-in and logs the origin that the passkey signed (GH22-AC1).
The app then shows "The server refused the passkey." A later server deploy
sets the measured origin.

- The build is for internal TestFlight testers only. It does not go to App
  Review or to external testers.
- No check used the owner's account or a real token.

| Check | Result | File |
|---|---|---|
| Server and app tests written first, before the code: they did not compile | failed first, as expected | `app-tests-fail-first.txt` |
| `mise run mobile:check` on `99646df`: Pigeon output, analyze, and the app tests | 78 passed, 8 skipped | `mobile-check-output.txt` |
| The passkey tests of the app (GH22-AC11, AC12, AC13, AC15) | 13 passed | `passkey-tests-output.txt` |
| `python3 -m unittest scripts.test_testflight`, with the check that the app has only the passkey domain | 9 passed | `testflight-script-tests-output.txt` |
| `flutter build ios --simulator --debug --no-codesign`: the Swift passkey code compiles | built | no file |
| Production serves the Apple file with `SZP43QR59Q.com.nakamadevs.atode`, also from Apple's CDN | 200 | `evidence/server-v0.13.0/` |

Not checked before the release: the passkey sheet on a real iPhone. The
owner does that with this TestFlight build.
