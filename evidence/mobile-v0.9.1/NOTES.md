## Evidence

This release corrects a fault on Android: the app lost a shared link when
Android made the activity again before the app read the share
([#169](https://github.com/NakamaDevs/atode/issues/169)). The spec is
`docs/specs/gh-169-android-lost-share.md`.

### Android: the share E2E with Maestro

`mise run mobile:e2e:share` ran on 2026-12-28, on a new Android 15 emulator
for each APK. In the timing case, Android makes the activity again directly
after a share to the closed app. The table shows how many links the app saved.

| Delay | Old code (`b359dbe9`, app 0.9.0) | The fix |
|---|---|---|
| 0.1 s | 0 of 2 | 2 of 2 |
| 0.2 s | 0 of 2 | 2 of 2 |
| 0.3 s | 0 of 2 | 2 of 2 |
| Total | 0 of 6 | 6 of 6 |

One more run on the old code does not count, because Android did not make the
activity again. That run saved its link. `share-old-code-lost.png` shows
the list after run 4: only the link of that uncounted run is there.

These other checks passed one time each on the fix: a share to the closed and
to the open app; two shares, one directly after the other; no old message
after the process ends and the app opens from the recent apps; each link in
one row after a new start.

The APK with the fix came from commit `2aae9468`, with version 0.9.0. A rebase
gave that commit a new SHA. After the runs, only the version and the changelog
of the mobile app changed. All screenshots and notes of these runs are in
`evidence/gh-169/`.

### Checks

The mobile check, the iOS checks, and `mobile:e2e` ran on version 0.9.1.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` (analyze, widget tests, Pigeon output): 221 passed, 26 skipped | Passed | `mobile-check-output.txt` |
| `mise run mobile:e2e:share` on the old code: it must fail, and it lost 6 of 6 links | Failed, as expected | `share-e2e-old-code-output.txt`, `share-old-code-lost.png` |
| `mise run mobile:e2e:share` on the fix | Passed | `share-e2e-fix-output.txt`, `share-fix-saved.png` |
| `mise run mobile:test:ios` on the iOS 27.2 simulator: 9 Swift tests | Passed | `mobile-ios-swift-tests-output.txt` |
| `mise run mobile:e2e:ios` on the iOS 27.2 simulator: share from Safari, cold start, resume, the same page again, new start, tap, and swipe | Passed | `mobile-ios-e2e-output.txt`, `ios-3-app-saved.png` |
| `mise run mobile:e2e` on the Android emulator, first run: all checks of the app passed, but the step with Chrome stopped (see below) | Failed | `mobile-e2e-output-first-run.txt`, `mobile-e2e-first-run-failure.png` |
| `mise run mobile:e2e` again: the same result | Failed | `mobile-e2e-output-second-run.txt`, `mobile-e2e-second-run-failure.png` |

The SHA-256 in the output files is the sum of a local APK, **not of the file
of this release**. The local APK has the debug key of the machine that built
it. In `mobile-check-output.txt`, the paths start at the root of the
repository.

Two earlier runs of `mobile:e2e:ios` have no result. They were stopped because
the load of the computer was too high: one in the build, and one in the share
from Safari. No check had failed. The full run after them passed.

### The two Android runs with Chrome

These checks passed in the two runs of `mobile:e2e`: a share to the closed
app, a share to the open app, the rotation (two links and the message
"Saved"), and a start from the recent apps, which repeats no share.

The last step shares a page from Chrome with no network. The two runs stopped
before that share: the script waited 60 seconds and did not find the test page
in Chrome. The screenshots show the page. Atode was not in front at that step.
The cause is not known. A test of another project ran during the first run,
but none during the second run. Thus the offline share from Chrome has **no
result** for 0.9.1. It passed on 0.9.0.

Known limits:

- A link can still be lost if the process ends before the app writes the
  share to its file, or if that write fails and the activity or the process
  then ends.
- On iOS, Safari opens only `https` links from Atode.

### Not checked

- A real phone or tablet, and an Android version other than 15.
- The build from Google Play, and the update from 0.9.0 to 0.9.1 on a tablet.
  Google Play has the 0.9.0 bundle with version code 900.
- The offline share from Chrome on Android. The two runs stopped before the
  share.
- A share in split screen, and a stop of the app directly after a share.
- The sync on a device.
- That Android backup and device transfer leave out the share file. A check
  of the rules in the XML files passed, but no backup ran.
