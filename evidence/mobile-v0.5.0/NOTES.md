## Evidence

This release uploads the iOS app to TestFlight for the internal group
"Owner" (#21). It also moves the iOS server calls to `URLSession` (#21).
The Android APK is still a file on the release page.

- Release commit: the `main` commit of the release run. The run link is
  below after the run.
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

Not checked before the run: the signed archive, the upload, and the
processing in App Store Connect. The run makes these. Not checked at all:
the install from TestFlight on a real device.
