## Evidence

This release builds the iOS app with Xcode 27.2 (27B52) and the iOS 27.2
SDK ([#68](https://github.com/NakamaDevs/atode/issues/68)). It also
carries the faster link list of #77 (542b03ec), which landed before the
release. Mobile 0.7.2 and older were built on `macos-latest` with
Xcode 26.6 (17F113) and the iOS 26.5 SDK, and App Store Connect gave the
warning ITMS-90725. From April 2027 it accepts only builds made with the
iOS 27 SDK.

The `macos` and `testflight` jobs of `release.yml` run on the
GitHub-hosted `xcode-27` image and select Xcode 27.2 with `DEVELOPER_DIR`.
Their first step, `scripts/xcode_check.py`, stops the job on another
Xcode, an SDK older than 27, or an image less than 7 days old
(`docs/specs/gh-68-xcode-27.md`).

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` after the bump, on top of 542b03ec, with `lib/src/version.dart` at `0.7.3` | 113 passed, 8 skipped | `mobile-check-output.txt` |
| `flutter build ios --simulator --debug --no-codesign` with Xcode 27.2 (27B52), iOS SDK 27.2, Flutter 3.50.2 | built | `simulator-build-output.txt` |
| `mise run release:check` before `NOTES.md` existed | stopped, as expected | `release-check-output.txt` |

The release run, the `xcode_check.py` line of the `testflight` job, and the
Apple processing email are recorded on #68.

### Not checked

- The look of the app on a real iPhone with iOS 27. The owner checks it
  with this TestFlight build.
- Android (after #67).
