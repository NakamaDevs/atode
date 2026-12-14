## Evidence

This release uploads the iOS app to TestFlight for the internal group
"Owner" (#21). It also moves the iOS server calls to `URLSession` (#21).
The Android APK is still a file on the release page.

- Release run: https://github.com/NakamaDevs/atode/actions/runs/49362636486
  from `main` at `6596c89`. All five jobs passed.
- TestFlight build: 0.5.0 (5801). The `testflight` job used Xcode 26.6
  (17F113) of the `macos-latest` image.
- Export compliance: the owner answered NO on 2026-12-14.
  `ITSAppUsesNonExemptEncryption` is `false` in
  `apps/mobile/ios/Runner/Info.plist`. The record is
  `docs/mobile-export-compliance.md`.
- The build is for internal TestFlight testers only. It does not go to
  App Review or to external testers.
- No check used the owner's account or a real token (#64 has the smoke
  with the owner account).

| Check | Result | File |
|---|---|---|
| `python3 -m unittest scripts.test_testflight scripts.test_release`: build number, export options, team in the Xcode project, the API token signature, and the release workflow jobs | 75 tests passed | `script-tests-output.txt` |
| Unsigned iOS Release archive of 0.5.0 (`CODE_SIGNING_ALLOWED=NO`) | Runner and ShareExtension compiled, both 0.5.0 | no file |
| `URLSession` change, sync and share E2E on iOS and Android, Swift tests, and the crypto inventory of the unsigned archive | passed | `evidence/mobile-ios-url-session-2026-12-14/` |
| Share E2E on iOS and the iOS gates | passed | `evidence/mobile-ios-gates-2026-12-14/` |
| Export compliance audit | `false` is the answer | `evidence/mobile-export-audit-2026-12-14/` |

After the run:

| Check | Result | File |
|---|---|---|
| Crypto inventory of the signed archive (job log, from "== Crypto inventory of the signed archive" to "== End of the crypto inventory"). The signing name is masked in the log | `ITSAppUsesNonExemptEncryption: false` | `crypto-inventory-signed-archive.txt` |
| Processing state from the App Store Connect API | `processingState=VALID`, `usesNonExemptEncryption=False`, `internalBuildState=IN_BETA_TESTING` | `testflight-status.txt` |
| The TestFlight groups of the build | **not proved**: the API request returned HTTP 400 | `testflight-status.txt` |
| Apple warning ITMS-90725 at upload and in Apple's email: the app was built with the iOS 26.5 SDK. From April 2027, App Store Connect accepts only builds with the iOS 27 SDK (Xcode 27) or later. It does not block this build | warning | #68 |

Not checked: that the build is in the "Owner" group (the group request
failed), and the install from TestFlight on a real device.
