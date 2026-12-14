## Evidence

This release adds sync (#20). You paste your server URL and a device token
on the sync screen. The app keeps them in the Keychain on iOS, and on
Android in values that a Keystore key encrypts. It syncs when it starts,
when it comes back, a few seconds after a save, and when you pull the list
down. Sharing works as in 0.2.0.

Read this before you install:

- The APK is **signed with the debug key** of the release runner, as in
  0.2.0. A later release can have a different key: uninstall this one first.
  Uninstall removes the links that did not sync yet, so sync first.
- `atode-mobile-0.3.0-ios-simulator.zip` runs **only on the iOS simulator**
  (debug build, no team). A device build and TestFlight need the owner's
  Apple team (#21).
- The release APK now has the INTERNET permission. 0.1.0 and 0.2.0 did not
  need it.
- Plain `http` works only for a server on the phone itself (`localhost`).
  Use `https` for your server.

| Check | Result | File |
|---|---|---|
| Sync E2E on Android (`mise run mobile:e2e:sync android`, Pixel_9_API_35, Android 15, release APK, local Serverpod server with a new database and a random token) | all checks passed | `mobile-sync-android-output.txt` |
| Sync E2E on iOS (`mise run mobile:e2e:sync ios`, iPhone 18 Pro, iOS 27.2, simulator zip) | all checks passed | `mobile-sync-ios-output.txt` |
| GH20-AC3: a wrong token shows "The server refused the token." | passed on both | `android-1-refused.png`, `ios-1-refused.png` |
| GH20-AC1, GH20-AC3: the run token shows "Connected." and "A token is saved."; no text on the screen holds the token | passed on both | `android-2-connected.png`, `ios-2-connected.png` |
| GH20-AC4, GH20-AC7, V2-AC16: a shared link reaches the server; a link that another client saved shows after a pull, with "Synced at" | passed on both | `android-3-synced.png`, `ios-3-synced.png` |
| V2-AC15: the run token is in no line of logcat (Android), and in no file of the app containers and no line of the app's device log (iOS) | passed | output files |
| GH20-AC6: Disconnect shows "Sync is off." | passed on both | `android-4-disconnected.png`, `ios-4-disconnected.png` |
| GH20-AC3 on https://atode.nakamadevs.com/: a random token that the server never issued is refused over https | passed on both | `android-5-deployed-refused.png`, `ios-5-deployed-refused.png` |
| GH18 and GH19 E2E again (`mise run mobile:e2e`, `mise run mobile:e2e:ios`) on the same commit | all checks passed | `mobile-e2e-output.txt`, `mobile-ios-e2e-output.txt` |
| `mise run mobile:check`: 45 Flutter tests (GH20-AC1 to AC6), the Pigeon drift check, GH19-AC8, and GH20-AC8 (backup rules exclude the secure store) | passed | release job log |

All four E2E runs used commit `adde5ce` with no local changes. Before the
push, that branch was rebased onto main. Main had changed no mobile file,
script, or flow, so the app is the same; only the commit IDs changed.

A hand-made defect proved the GH20-AC8 check: with one exclude line removed
from `backup_rules.xml`, `mise run mobile:check` failed ("must exclude
FlutterSecureKeyStorage.xml").

The deployed check used no real token, so there was no token to create or
revoke. The local runs used a random token of the run's own local server;
the script wrote `<token>` in its place in the output, and the database was
dropped at the end. Maestro typed the token, so its own debug files held it
(3 files in each run). The script deleted that folder at the end.

All data is synthetic: links on `atode-e2e.example`.

Not verified:

- A real device, and a sync with a token for a real account. The deployed
  check proves only https and the refused path.
- On Android, the files of the release app: a release APK does not allow
  `run-as`, so the leak check reads only logcat.
- The leak check looks for the pasted token. The app trades it for a device
  session (GH-54), and the check does not know those tokens.
- On iOS the share in the sync run goes through the inbox file; the Safari
  share sheet is the #19 check.
- Disconnect removes the token from the phone. It does not end the device
  session on the server.
- On iOS, Keychain items stay after an uninstall.
