# A tap on a saved link opens it in the default browser (2026-12-15)

Issue: [#85](https://github.com/NakamaDevs/atode/issues/85).

These are unit, widget, and simulator results. They are not evidence of a
TestFlight build or of a test on a real iPhone. No upload ran.

## The defect

The saved-link row in `apps/mobile/lib/src/ui/atode_app.dart` had no tap
handler. A tap did nothing, and the app showed no message.

## The change

- `lib/src/link_opener.dart`: Dart accepts only `http` and `https` URLs
  with a host. It never gives a `javascript:`, `file:`, `mailto:`, or
  other URL to the system.
- A new Pigeon `LinkHost.openExternal`. On iOS it calls
  `UIApplication.open`, which opens the URL in the default browser that the
  person set in Settings. On the simulator, and when it is the default, that
  browser is Safari. On Android it starts `ACTION_VIEW`.
- The whole row takes the tap: the title, the host line, and the space
  around them. The row is a link node with a tap action for VoiceOver and
  Maestro.
- A URL that is not valid, a refused open, or a failed call shows the toast
  "Could not open the link". A tap is never silent.
- A long press, a scroll, and a pull to sync do not open the link. The
  archive screen and its rows do not change.

## What ran

| Item | Value |
|---|---|
| Commits | `8803a2f3` (the fix), `ae27a4fe` (the E2E store reader), branch `fix/GH-85-open-saved-links` |
| Base | `921fb118` on `main` (mobile 0.7.0) |
| Build | `atode-mobile-0.7.0-ios-simulator.zip`, a debug simulator build with no team |
| Device | Simulator iPhone 18 Pro, iOS 27.2, `0AE8F534-031B-432A-933E-774B284A1C79`, booted headless |
| Tools | Xcode 27.2 (27B52), Flutter 3.50.2, Maestro 2.13.0 |
| Data | Synthetic pages that the script serves on `127.0.0.1`. No account, no token, no server |

| Command | Result | Output |
|---|---|---|
| `flutter test test/open_link_test.dart` | Pass. 15 tests | in `mobile-check-output.txt` |
| `mise run mobile:check` | Pass. 97 Dart tests passed and 8 skipped, 6 theme tests passed, the Pigeon output matches | `mobile-check-output.txt` |
| `mise run mobile:package` | Pass. The Android release APK builds, so the Kotlin change compiles | not saved |
| `mise run mobile:e2e:ios` | Pass on run 4. GH19-AC1 to AC7, GH21-AC9 to AC11, and the GH-85 step | `mobile-ios-e2e-output.txt`, `ios-8-*.png`, `ios-9-*.png` |

`mobile:e2e:ios` ran on `8803a2f3` with the change of `ae27a4fe` in the
work tree, before that commit. The run output names `8803a2f3`.

## Tests with a mock launcher (`test/open_link_test.dart`)

| Case | Check |
|---|---|
| Valid `http` and `https` URLs | `openableUrl` accepts them, and the launcher gets the URL of the row |
| URL not valid or not supported | 11 inputs (`ftp:`, `javascript:`, `mailto:`, `file:`, `tel:`, no scheme, no host, a space in the host, and others) return null. The launcher is not called |
| Launch failure | The launcher returns false: the toast shows |
| Launcher error | The launcher throws `PlatformException`: the toast shows |
| Tap surfaces | Title, host line, and the empty right end of the row |
| Screen reader | The row node is a link with a tap action, and a semantics tap opens it |
| Other actions | A long press and a drag down (pull to sync) do not open the link. The archive screen still opens |

The tests were written before the code. The first run failed because
`link_opener.dart` and the `openLink` parameter did not exist.

## The iOS E2E step (`maestro/ios_open_link.yaml`)

After the app restarts with the two synthetic links, Maestro taps the row of
the first page. The script then checks three things:

1. Safari asked the script for the page again. The server sends
   `Cache-Control: no-store`, so each load is a new request.
2. The screen shows "Synthetic page for the Atode iOS E2E.". That text is
   only in the page body, never in the app.
3. The app store did not change.

`ios-9-link-opened-in-safari.png` shows Safari with the page and the
"◀ Atode" back link in the status bar. iOS shows that link when one app
opens another.

## Runs that failed

- Run 1 failed at GH19-AC3, "the store has the page one time". The E2E read
  `atode.links.v1.json`, but since `db0d744` the app keeps links in
  `bucket-*.jsonl` files. This defect was on `main` before #85. `ae27a4fe`
  fixes the reader.
- Run 2 did not start: zsh refused to overwrite its output file.
- Run 3 failed at GH19-AC5: "timed out after 20s: the Atode item in the
  share sheet". The screenshot shows Atode in the sheet. The script reads
  the Maestro hierarchy to find the item, and that read timed out. Run 4
  passed with no change. Output: `mobile-ios-e2e-run3-failed-output.txt`.

## Not verified

- A real iPhone, and an iPhone with a browser other than Safari as the
  default. The simulator has only Safari. The behavior with another default
  browser comes from `UIApplication.open`, not from a test.
- Android on a device or emulator. `mise run mobile:package` built the
  release APK, so the Kotlin `openExternal` compiles. No Android test ran.
- The TestFlight build. Its number goes here when the release coordinator
  ships it.
