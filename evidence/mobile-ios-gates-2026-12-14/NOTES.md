# iOS simulator gates before the first TestFlight upload (2026-12-14)

Issue: [#21](https://github.com/NakamaDevs/atode/issues/21). Spec:
`docs/specs/gh-21-testflight.md`, criteria GH21-AC8 to GH21-AC11.

These are simulator results. They are not evidence of a TestFlight build,
of signing, or of an install on a real device. No upload ran.

## What ran

| Item | Value |
|---|---|
| Commit | `5310739`, branch `test/GH-21-ios-release-gates`, local only |
| Base | `db8bffe` on `main` (mobile 0.5.0, not released) |
| Product code | The same as `db8bffe`: no change under `apps/mobile/lib`, `ios/Runner`, or `ios/ShareExtension` |
| Build | `atode-mobile-0.5.0-ios-simulator.zip`, a debug simulator build with no team |
| Device | Simulator "Atode gates iPhone 18 Pro" (iPhone 18 Pro), iOS 27.2, `E393864D-0984-4F19-B3C1-CF4CBBBB2700` |
| Tools | Xcode 27.2 (27B52), Flutter 3.50.2, Maestro 2.13.0 |
| Data | Synthetic pages that the script serves on `127.0.0.1`. No account, no token, no server |

The device is a new simulator with the device type of the pinned
`iPhone 18 Pro`. A separate device keeps these runs away from the
simulators of the other agents.

## Commands and results

Each command ran in the worktree with
`ATODE_IOS_DEVICE="Atode gates iPhone 18 Pro"`.

| Command | Result | Output |
|---|---|---|
| `mise run mobile:check` | Pass. 59 Dart tests passed and 8 skipped, and 6 theme tests passed | Not saved here |
| `mise run mobile:test:ios` | Pass. 4 Swift tests in 1 suite | `mobile-ios-swift-tests-output.txt` |
| `mise run mobile:e2e:ios` | Pass. GH19-AC1 to AC7 and GH21-AC9 to AC11 | `mobile-ios-e2e-output.txt`, `ios-*.png` |
| `mise run verify` | Pass | Not saved here |

The same `mobile:check` and `mobile:e2e:ios` also passed on `db8bffe`
before the new checks existed.

## What the new checks prove

| Criterion | Check | Screenshot |
|---|---|---|
| GH21-AC8 | Swift tests of `AtodeHost`: the data folder, the inbox folder, and no pending share | none |
| GH21-AC9 | A new install starts and shows "No saved links yet."; the store has no link | `ios-0-first-start.png` |
| GH21-AC11 | A second share of the same page from Safari shows "Already saved"; the list has one row for each page; the store did not change | `ios-6-same-page-share-sheet.png`, `ios-7-already-saved.png` |
| GH21-AC10 | The app stops and starts in a new process; the list has one row for each page; the store is the same; the inbox is empty | `ios-8-app-reopened.png` |

## Test-first record

- No defect was found, so no fix was made, and no regression test went
  from fail to pass. The new tests passed on their first run against the
  code of `db8bffe`.
- The one-row Maestro check was checked against a changed copy. A copy of
  `ios_app_one_row.yaml` with `index: 0` failed (exit 1) while the row was
  on the screen. The real flow, with `index: 1`, passed (exit 0). So the
  check fails when a second row exists.
- `RunnerTests` had no test before this work. The file was the template
  of Xcode, and no task ran the target.

## Share sheet: what Maestro covers

Maestro opens the Safari menu and the share sheet by element id. It taps
the Atode item at a point, because the share sheet is a remote view
(GH-19 spec, decision 9). The inbox file and the "Saved to Atode" text
prove that the tap hit the Atode item. No native UI test (XCUITest)
drives the share sheet. No such test was necessary: the Maestro flow
passed in each run.

## Not covered

- **The Share Extension has no Swift unit test.** Its code is one view
  controller. "Nothing to save", "Too long to save", a text with no URL,
  and a URL as data have no automated test. A test needs the record logic
  as a separate function. That is a product change, and it did not seem
  right before the first upload.
- **A real device.** Signing, the App Group with the team `SZP43QR59Q`,
  and an install from TestFlight are not tested. Only a release run can
  test them.
- **A release build.** The simulator cannot run a release build, so each
  run used a debug build.
- **Sync.** `mise run mobile:e2e:sync ios` did not run in this work. The
  last saved result is in `evidence/mobile-v0.4.0/`.
- **Android.** No Android check ran in this work. Play internal testing
  is #67.
- **Smoke.** `mise run smoke` did not run. It saves a link with the
  owner's token (#64).
- **Other devices and iOS versions.** One device type, one iOS version.
- **The 0.4.0 evidence.** `evidence/mobile-v0.4.0/mobile-ios-e2e-output.txt`
  names the 0.3.0 simulator zip and the commit `584406b`. So that run was
  not on the 0.4.0 build.

## Blocks before a TestFlight build

1. The owner's answer on export compliance. No agent gives this answer.
2. The first signed release run. One known risk: Apple can refuse a
   development profile when the team has no registered device.
3. App Store Connect must finish processing, with the state VALID.
4. An install on a real device from TestFlight, by the owner.
