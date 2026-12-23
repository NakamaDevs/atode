## Evidence

Swipe actions on a saved link in the mobile app (#85, second revision).
Local work only: nothing was pushed, released, or published.

All runs used the base commit `f989dc32` with the changes of this revision
uncommitted in the worktree. The `Commit:` line of each output names that
base commit.

### What the revision does

- A swipe to the right on a saved-link row shows the installed browsers.
  On iOS, Atode asks for Safari (`x-safari-https`), Chrome
  (`googlechromes`), and Brave (`brave://open-url`) with `canOpenURL`. On
  Android, it asks the package manager for each app that opens an `https`
  link. Safari is first on iOS, Chrome is first on Android.
- A swipe to the left shows Share (the share sheet of the system) and
  Copy link.
- A tap still opens the link in the default browser. A long press and a
  pull to sync open no buttons.
- A screen reader gets each button as a custom action of the row, and
  each button that shows is a button.

### The http limit of Safari

iOS has `x-safari-https` and no `x-safari-http`. On the simulator,
`xcrun simctl openurl` with `x-safari-http://example.com/` failed with
`LSApplicationWorkspaceErrorDomain error 115`. With
`x-safari-https://example.com/` it opened Safari
(`simctl-x-safari-https-opens-safari.png`).

A plain `http` URL goes to the default browser, which is not always
Safari. Atode does not change `http` to `https`. So on an `http` link the
Safari button calls no platform API and shows "Safari opens only https
links from Atode". Chrome, Brave, and the Android browsers take `http`
links with no change.

### Results

| Check | Result | Output |
|---|---|---|
| `mise run mobile:check` | Pass: 144 passed, 8 skipped; Pigeon output matches | `mobile-check-output.txt` |
| `mise run mobile:test:ios` (Swift, simulator) | Pass: 9 tests, 5 of them for #85 | `mobile-ios-swift-tests-output.txt` |
| `mise run mobile:package` (Android APK) | Pass: the Kotlin compiles | `mobile-package-output.txt` |
| `mise run mobile:e2e:ios` run 4 | Pass | `mobile-ios-e2e-output.txt` |

The new Dart tests are in `apps/mobile/test/swipe_link_actions_test.dart`
(30 tests). They use fake link actions. They cover the browser order, an
`http` and an `https` link for Safari and Chrome with no URL change, the
failure messages, the share and copy actions, the swipe gestures, and the
screen reader.

### iOS E2E, run 4

Simulator: iPhone 18 Pro, iOS 27.2, headless. All data is synthetic.

- Step 9: a tap on a row opens the `http` page in Safari, the default
  browser of the simulator (`ios-9-link-opened-in-safari.png`).
- Step 10: a swipe to the right shows the Safari button
  (`ios-10-swipe-shows-browsers.png`). On the `http` row, a tap on Safari
  shows the message, the app stays in front, and the `http` server gets
  no request. Maestro saw the message. The message closed before the
  screenshot, so `ios-11-safari-http-refused.png` shows the app only.
- Step 11: the script makes a self-signed certificate and serves an
  `https` page on 127.0.0.1. It puts the link in the share inbox, and the
  store has the `https` URL with no change. A tap on Safari opens Safari
  at that URL: Safari shows "This Connection Is Not Private" for
  127.0.0.1, with the "◀ Atode" back link, and the TLS server counts the
  connection (`ios-12-safari-https-opened.png`). The certificate is not
  trusted on the simulator on purpose: the run changes no keychain.

### Failed runs

- Run 1: timed out at GH19-AC5, the Atode item in the share sheet. This
  step is before the #85 steps. It failed the same way in the first #85
  revision, and the next run passed it with no change.
- Run 2: the Safari button on the `http` row used `x-safari-http`, which
  iOS refuses. This led to the http limit above.
- Run 3: the Maestro pattern for the message did not match the whole
  label of the message (title and description). Run 4 used
  `[\s\S]*` at the end, as the other flows do.

### Not verified

- A real iPhone or Android device.
- Chrome and Brave on iOS: the simulator has neither. The URL forms are
  checked in the Swift tests only. The `brave://open-url` form comes from
  community reports, not from Brave documentation.
- Android discovery, open in a browser, and share on a device or an
  emulator. Only the build ran.
- The share sheet on a device. The E2E did not tap Share or Copy link;
  the widget tests cover them with fakes.
- Dia: The Browser Company has no Dia app for iPhone or Android. Reports
  from November 2026 put the mobile apps in 2027. Atode does not list it.
