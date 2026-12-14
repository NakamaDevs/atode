## Evidence

This release moves the two screens of the mobile app from Material to
shad, with the Atode theme (#60): zinc with a cyan accent, the luma style,
and the Inter font. The app does the same things as 0.3.0. It shows the
light or the dark theme as the system setting says.

Read this before you install:

- The APK is **signed with the debug key** of the release runner, as in
  0.3.0. A later release can have a different key: uninstall this one first.
  Uninstall removes the links that did not sync yet, so sync first.
- `atode-mobile-0.4.0-ios-simulator.zip` runs **only on the iOS simulator**
  (debug build, no team).

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` (Flutter 3.50.2): the 6 theme tests, analysis, format, 59 mobile tests, and the Pigeon drift check. The 45 tests of 0.3.0 pass with the same keys and texts. | passed | `mobile-check-output.txt` |
| The root is `ShadApp` with the two Atode themes, the app follows the system brightness, and no file of `lib` imports a Material library (GH60-AC12). | passed | `mobile-check-output.txt` |
| Each text on the two screens is in Inter, `google_fonts` reports no font that it could not load, and the test makes no HTTP client (GH60-AC13). | passed | `mobile-check-output.txt` |
| The APK and the iOS simulator app hold `OFL.txt` and the six Inter files. Each build script stops if one is not there (GH60-AC14). | passed in the two local builds | build scripts |
| Behavior kept (GH60-AC15): the labels "Sync settings" and "Back" with a tap action, a row as one node with the title and the host, the name of each field as its label, a tap on the name puts the cursor in the field, one sync for each pull on Android and iOS, the edge swipe on iOS, the system back action, and Save and Disconnect off while a check runs. | passed | `mobile-check-output.txt` |
| Sync E2E on Android (`mise run mobile:e2e:sync android`, Pixel_9_API_35, Android 15, release APK, local server with a new database and a random token) | all checks passed | `mobile-sync-android-output.txt`, `android-*.png` |
| Sync E2E on iOS (`mise run mobile:e2e:sync ios`, iPhone 18 Pro, iOS 27.2, simulator build) | all checks passed | `mobile-sync-ios-output.txt`, `ios-1-refused.png` to `ios-4-disconnected.png` |
| Share E2E on Android (`mise run mobile:e2e`): cold and warm shares, rotation, and a share from Chrome with no network | all checks passed | `mobile-e2e-output.txt`, `mobile-*.png`, `chrome-*.png` |
| Share E2E on iOS (`mise run mobile:e2e:ios`): the Pigeon integration test, a share from Safari, and the inbox on start and on resume | all checks passed | `mobile-ios-e2e-output.txt`, `ios-1-share-sheet.png` to `ios-5-app-resumed.png` |
| The four screens before (Material, 0.3.0) and after (shad), light and dark | 8 before, 8 after | `before-*.png`, `after-*.png` |

The scripts and the Maestro flows of the four E2E runs did not change. They
find the parts of the screen by their accessibility text, as before.

The four E2E runs used commit `584406b` with no local changes. Before the
push, the branch was rebased onto main. Main had changed no mobile file,
script, or flow, so the app is the same; only the changelog, the version,
and the commit IDs changed.

The before and after files come from a widget test
(`apps/mobile/test/screenshots_test.dart`), not from a device. The device
screenshots show the light theme only, because the emulator and the
simulator had the light setting.

Changed for the person who uses the app:

- The list bounces at its top on Android too. A pull of the list starts
  the sync when it reaches the limit, not when the finger leaves the screen.
- The sync screen fades in. On iOS, a swipe from the left edge goes back,
  but the screen does not follow the finger.

Dependencies: `shad` is the NakamaDevs fork of `serverpod/shad` at commit
`f122003f3a4a4056f5cda2141f2eafbeb932c5b0`, which is version 1.0.2 (MIT).
`google_fonts` is 9.0.0. `path_provider_android` stays at 2.2.23, so the
app gets no `jni` plugin.

The local runs used a random token of the run's own local server. The
script wrote `<token>` in its place in the output, and the database was
dropped at the end. Maestro typed the token, so its own debug files held
it. The script deleted that folder at the end. No screenshot shows a
token: the token field is a password field.

All data is synthetic: links on `atode.example` and `atode-e2e.example`,
and pages of a local test server.

Not verified:

- The dark theme on a device. The widget test draws it.
- A real phone. Each run used the emulator or the simulator.
- The app against `https://atode.nakamadevs.com/` with this build. The
  0.3.0 evidence has that check, and this release changes no network code.
- TalkBack and VoiceOver by hand. Tests check the labels and the tap
  actions only.

No file holds a token or an IP address of a real host.
