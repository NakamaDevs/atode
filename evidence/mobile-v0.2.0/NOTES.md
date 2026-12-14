## Evidence

This release adds iOS (#19), as a simulator build. You share a page from
Safari or another app to Atode. A small Share Extension with no Flutter
writes the share to an inbox in the App Group. The app saves it when it
starts or comes back. Android works as in 0.1.0. Sign-in and sync come
with #20.

Read this before you install:

- **The app ID changed.** The owner chose `com.nakamadevs.atode` as the
  final ID for iOS and Android (2026-12-14). 0.1.0 used the provisional
  `dev.nakamadevs.atode`. On Android they are two different apps:
  **uninstall 0.1.0 first**. Links saved in 0.1.0 stay in the old app.
- The Share Extension is `com.nakamadevs.atode.ShareExtension`, and the App
  Group is `group.com.nakamadevs.atode`.
- The APK is **signed with the debug key** of the release runner, not an
  upload key. A later release can have a different key: uninstall this one
  before you install it.
- `atode-mobile-0.2.0-ios-simulator.zip` runs **only on the iOS
  simulator**. It is a debug build with no team. A device build and
  TestFlight need the owner's Apple team (#21). Install it with
  `xcrun simctl install booted Atode.app`.
- The release job builds the APK on Linux and the simulator zip on macOS.
  The E2E runs below used builds that `mise run mobile:package` and
  `mise run mobile:package:ios` made locally from the same app sources.

| Check | Result | File |
|---|---|---|
| iOS simulator E2E (`mise run mobile:e2e:ios`, iPhone 18 Pro, iOS 27.2, Xcode 27.2, Maestro 2.13.0, headless) | all checks passed | `mobile-ios-e2e-output.txt` |
| GH19-AC7: the integration test calls the Swift host through Pigeon: the inbox is in the App Group container, `takePendingShare` is null, and a file there is saved | passed | `mobile-ios-e2e-output.txt` |
| GH19-AC1: the zipped app installs with no team, and `simctl` lists its App Group container | passed | `mobile-ios-e2e-output.txt` |
| GH19-AC2, V2-AC12: Maestro shares a synthetic page from Safari to Atode; the extension shows "Saved to Atode", closes, and writes one inbox file with the URL, the title, and `v` 1; the extension links no Flutter | passed | `ios-1-share-sheet.png`, `ios-2-after-share.png` |
| GH19-AC3, GH19-AC4, V2-AC13: a cold start saves the file once and deletes it; a bad file moves to `rejected/` | "Saved", one row | `ios-3-app-saved.png` |
| GH19-AC5: a second share while the app is in the background is saved on resume, in the same process | "Saved", two rows | `ios-4-second-share-sheet.png`, `ios-5-app-resumed.png` |
| Android emulator E2E (`mise run mobile:e2e`, Pixel_9_API_35, Android 15, Chrome 124) with the 0.2.0 release APK and the new ID | all checks passed | `mobile-e2e-output.txt` |
| GH18-AC1 to AC3 again: cold and warm shares, rotation, recent apps, and a Chrome share in airplane mode | passed | `mobile-cold.png`, `mobile-warm.png`, `mobile-rotated.png`, `chrome-page-offline.png`, `chrome-share-sheet.png`, `mobile-chrome-saved.png` |
| `mise run mobile:check`: analyze, format check, 32 Flutter tests, the Pigeon drift check, and GH19-AC8 (one Swift file, 110 lines, no Flutter import) | passed | release job log |
| `mise run verify` with no Flutter (V2-AC4) | passed | release job log |

Hand-made defects proved two checks: a Swift file of 125 lines made
`mise run mobile:check` fail, and a wrong App Group in the Swift host made
the integration test fail ("the App Group container is missing").

The Android run used commit `d328eb4`. The iOS run used `d328eb4` with the
change of the next commit, `513a467`, which changes only the E2E script (a
second read of the share sheet and a time limit). Earlier iOS runs on
`d328eb4` with no script change passed the same checks except one, where
the share sheet was read too early.

All data is synthetic: pages that the E2E served on `127.0.0.1` (the
simulator) and through `adb reverse` (the emulator), and links on
`atode-e2e.example`. The app keeps no token in this version.

Not verified:

- A real iPhone or a real Android phone.
- iOS versions other than 27.2, and Android versions other than 15.
- Shares from apps other than Safari, Chrome, and `adb`.
- The iPad layout of the share sheet.
- The Maestro flow taps the Atode item by its position on the pinned
  device, so another device model can need `ATODE_IOS_APP_ROW_Y`.

Files:

- `mobile-ios-e2e-output.txt`, `mobile-e2e-output.txt`
- `ios-1-share-sheet.png`, `ios-2-after-share.png`, `ios-3-app-saved.png`,
  `ios-4-second-share-sheet.png`, `ios-5-app-resumed.png`
- `mobile-cold.png`, `mobile-warm.png`, `mobile-rotated.png`,
  `chrome-page-offline.png`, `chrome-share-sheet.png`,
  `mobile-chrome-saved.png`

No file holds a token. The only IP address is the loopback address
`127.0.0.1`.
