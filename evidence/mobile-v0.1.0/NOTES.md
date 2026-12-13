## Evidence

This is the first release of the Atode mobile app (#18): an Android app
that saves a link shared from another app, with no network. It has no
sign-in and no sync yet (#20). iOS comes with #19.

Read this before you install:

- The APK is **signed with the debug key** of the release runner, not an
  upload key. The owner has not given an upload key yet. A later release
  can have a different key: uninstall this one before you install it.
- The application ID `dev.nakamadevs.atode` is **provisional**. The owner
  confirms it before the first Play upload (#21).
- The release job builds the APK on Linux. The E2E below ran on an APK that
  `mise run mobile:package` built locally from the same commit.

| Check | Result | File |
|---|---|---|
| Emulator E2E (`mise run mobile:e2e`, local commit `f2a0d25`, which became `b2741a9` on main with no change to the app files, Pixel_9_API_35, Android 15, arm64, Chrome 124) with the release APK | all checks passed | `mobile-e2e-output.txt` |
| GH18-AC1, V2-AC9: a cold `ACTION_SEND` from `adb` saves the link once | one row, "Saved", one cold-start share in the log | `mobile-cold.png` |
| GH18-AC2, V2-AC10: a warm `ACTION_SEND` arrives through `onNewIntent` and saves once | two rows, "Saved", one `onNewIntent` share in the log | `mobile-warm.png` |
| GH18-AC2: a rotation saves nothing more | two rows, "Saved" | `mobile-rotated.png` |
| GH18-AC2: after Back, a start from the recent apps does not take the old share again | two rows, no share result | `mobile-e2e-output.txt` |
| GH18-AC3, V2-AC8, V2-AC11: Chrome shows a synthetic page, the emulator goes to airplane mode, and the page is shared to Atode from the Chrome share sheet | "Saved", the page is the newest row, airplane mode still on | `chrome-page-offline.png`, `chrome-share-sheet.png`, `mobile-chrome-saved.png` |
| `mise run mobile:check`: analyze, format check, 22 Flutter tests, and the Pigeon drift check | passed | release job log |
| `mise run verify` with no Flutter on the `PATH` (V2-AC4) | passed | release job log |

A hand-made defect proved the recent-apps check: without the
`FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY` guard in `MainActivity`, the E2E
failed at "still two rows". A hand edit of a generated Pigeon file made
`mise run mobile:check` fail.

All data is synthetic: links on `atode-e2e.example`, and a page that the
E2E served on `localhost` through `adb reverse`. The app keeps no token in
this version, and its log lines name the share path, never the shared text.

Not verified:

- A real phone. Only the emulator ran.
- Android versions other than 15.
- A share from an app other than Chrome and `adb`.
- Sync and sign-in: not in this version.

Files:

- `mobile-e2e-output.txt`
- `mobile-cold.png`, `mobile-warm.png`, `mobile-rotated.png`
- `chrome-page-offline.png`, `chrome-share-sheet.png`,
  `mobile-chrome-saved.png`

No file holds a token or an IP address.
