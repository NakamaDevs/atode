# The Atode mobile app

The app saves a link that you share to Atode from another app, with or
without a network. Version 0.1.0 is for Android only (#18). Version 0.2.0
adds iOS as a simulator build (#19). Version 0.3.0 syncs with your Atode
server through a token that you paste (#20).

## Install on Android

1. Download `atode-mobile-<version>.apk` and `SHA256SUMS` from the
   `mobile-v<version>` release.
2. Check the download: `sha256sum -c SHA256SUMS` (or
   `shasum -a 256 -c SHA256SUMS` on a Mac).
3. Open the APK on the phone, and let the phone install apps from that
   source. Or install it from a computer: `adb install atode-mobile-<version>.apk`.

The APK is **signed with a debug key**, not an upload key. The upload key
signs only the Play App Bundle of `mise run mobile:bundle`, which needs
`ATODE_ANDROID_KEYSTORE` and `ATODE_ANDROID_KEYSTORE_PASSWORD` (#67). Fastlane
uploads it to the Play internal track: see
[Upload to Play internal testing](#upload-to-play-internal-testing). Each release can have a different debug key. To install
a later release, uninstall the earlier one first. That removes the links
saved on the phone, because 0.1.0 does not sync.

In this APK, sign in with a token. **Sign in with a passkey** and **Sign in
with GitHub** need the app from Google Play: Android and the browser check
the signing certificate of the app, and a debug key is not on the list of
the server. The app says so when you try.

The application ID is `com.nakamadevs.atode` (owner, 2026-12-14). It is
final, for TestFlight and Play. Release 0.1.0 used the provisional
`dev.nakamadevs.atode`. That is a different app for the phone: uninstall
0.1.0 before you install a later release.

## Install on the iOS simulator

A device build needs the owner's Apple team, and comes with #21. The
release has a simulator build: `atode-mobile-<version>-ios-simulator.zip`.

1. Check the download with `shasum -a 256 -c SHA256SUMS`.
2. Unzip it: `ditto -x -k atode-mobile-<version>-ios-simulator.zip .`
3. Install `Atode.app` on a booted simulator:
   `xcrun simctl install booted Atode.app`.

## Save a link

On Android, in Chrome or another app, open the share menu and choose
**Atode**. Atode opens, shows **Saved** at the bottom, and puts the link at
the top of the list. Atode writes the share to its private folder before it
saves the link. If Android stops the app at that moment, the next start
saves the link.

On iOS, in Safari or another app, open the share sheet and choose
**Atode**. The share sheet shows **Saved to Atode** and closes. The next
time that you open Atode, or come back to it, it saves the link and shows
**Saved**. A link that is already in the list shows **Already saved**. A share
with no `http` or `https` link shows **No link to save**.

The title is the title that the other app shares, else the text around the
link.

## Sign in

Open **Settings**. The section Sync has three ways to sign in, in this
order:

1. **Sign in with a passkey**. The system shows its passkey sheet. Make the
   passkey first in the Atode web app (see [passkeys.md](passkeys.md)).
   With no passkey on the device, Android can show only the bar "Sign in
   another way". Close it, and the app says what to do.
2. **Sign in with GitHub**. The sign-in opens in the browser, and comes back
   to the app.
3. **Or use a token instead**: see
   [Sync with your server](#sync-with-your-server).

The device then shows in the device list of the web app, as "iPhone app" or
"Android app".

| Way | iOS | Android |
|---|---|---|
| Passkey | iOS 16 or later | A passkey provider, for example Google Password Manager. Without one, the app says that the device cannot use passkeys |
| GitHub | iOS 17.4 or later | A default browser with Auth Tab (Chrome 137 or later). Another browser with Custom Tabs works on Android 12 or later, when Android verified the link of the app |
| Token | All versions | All versions |

When GitHub cannot work on the device, the app does not show the button. The
Android app must come from Google Play for the first two ways. For your own
server, see [self-hosting.md](self-hosting.md).

## Sync with your server

1. Make a device token on the server's web page, or with `atode login`.
2. In Atode, tap the sync button at the top right.
3. Enter the server URL, for example `https://atode.nakamadevs.com/`, and
   paste the token. Tap **Save**.

The screen shows **Connected.**, **The server refused the token.**, or
**Could not reach the server.**. The token field is then empty. The screen
shows only the server URL and **A token is saved.**

The app keeps the token in the Keychain on iOS, and in Android's encrypted
store with a Keystore key. It never writes the token to a file or a log.
Android backup leaves the token out, so a restored phone needs a new token.
The share extension never sees the token.

The app syncs when it starts, when it comes back, a few seconds after a
save, and when you pull the list down. The line at the bottom shows
**Synced at 10:42.**, or **Sync failed:** and a short reason. A failed sync
does not stop saves: the links go to the server at the next sync.
**Sign out** removes the token. After a passkey or GitHub sign-in, it also
ends the session on the server. The links stay on the phone.

Plain `http` works only for a server on this phone (`localhost` or
`127.0.0.1`). The E2E uses that with `adb reverse`. Other servers need
`https`.

On iOS the calls to the server go through `URLSession`, so the TLS is the
TLS of iOS. On Android they go through `dart:io`. One function selects the
HTTP client, `openTransport` in `apps/mobile/lib/src/transport.dart`. See
`docs/mobile-export-compliance.md` for the reason.

## Look, font, and licenses

The app draws its screens with [shad](https://github.com/serverpod/shad)
and the Atode theme of `packages/atode_theme` (#60,
[specs/gh-60-shad-ui.md](specs/gh-60-shad-ui.md)). It shows the light or
the dark theme as the system setting says.

The font is Inter. Its files are in the app, so the app never gets a font
from the network, and it sends no request to Google. Inter has the SIL
Open Font License 1.1. The license text is in the app at
`flutter_assets/packages/atode_theme/fonts/OFL.txt`.

The list bounces at its top on Android and on iOS. Pull it down to sync.

## Build and test

All commands run from the repository root. Flutter 3.50.2 comes from the pin
in `apps/mobile/mise.toml`. The root `mise run verify` does not need it.

| Task | What it does |
|---|---|
| `mise run mobile:check` | Analyze, format check, `flutter test`, and the Pigeon drift check |
| `mise run mobile:pigeon` | Write the Pigeon output of `apps/mobile/pigeons/share.dart` again |
| `mise run mobile:package` | Build `build/mobile/atode-mobile-<version>.apk` and `SHA256SUMS` |
| `mise run mobile:e2e` | The emulator E2E: cold and warm shares, and a share from Chrome with no network |
| `mise run mobile:e2e:share` | The Android share E2E with Maestro: one save for each share, also when Android makes the screen again directly after the share |
| `mise run mobile:e2e:sign-in` | The Android sign-in E2E with a local server and a stub GitHub: the GitHub sign-in through the App Link, a cancel, sync, Revoke, and a search of the Android log for secrets |
| `mise run mobile:package:ios` | Build `build/mobile/atode-mobile-<version>-ios-simulator.zip` (needs Xcode) |
| `mise run mobile:test:ios` | The Swift tests of the iOS host (`ios/RunnerTests`), in the Runner app on the simulator |
| `mise run mobile:e2e:ios` | The simulator E2E: the Pigeon integration test, a new install, a share from Safari with Maestro, the inbox on start and on resume, one save for each page, and the links after a new start |
| `mise run mobile:e2e:sync android` or `ios` | The sync E2E with a local server: a wrong token, the run token, a shared link to the server, a link from another client after a pull, and Sign out |

`mobile:e2e` needs the Android SDK, Android CLI, and the AVD
`Pixel_9_API_35` (set `ATODE_MOBILE_AVD` for another one). When no device
is connected, it starts the emulator with no window and stops it at the
end. It writes `build/evidence/mobile-e2e-output.txt` and the screenshots in
`build/evidence/mobile/`.

`mobile:e2e:share` needs the Android SDK with the image
`system-images;android-35;google_apis_playstore;arm64-v8a`. It creates a new
emulator, starts it with no window, and deletes it at the end. It does not
use an emulator that already runs. The script sends each share with `adb`,
and Maestro checks the screen. The timing case runs 6 times (set `--runs`
for more). It writes `build/evidence/mobile-share-<label>-output.txt` and the
screenshots in `build/evidence/mobile-share-<label>/`. To see that the test
finds the fault, build the APK of `b359dbe9` in another worktree. Then the
script must fail:

```sh
mise run mobile:e2e:share --apk <old.apk> --label before --timing-only
```

`mobile:e2e:sign-in` needs Docker and the same image, and makes its own
emulator too. It builds a test APK whose App Link names `127.0.0.1`, with
`--android-project-arg appLinkHost=127.0.0.1`. No other build uses that
setting. Android does not take `localhost` as the host of an App Link. The emulator cannot verify a local host, so the script sets the
state of the link with `pm set-app-links`. It proves the way through the App
Link. It does not prove the Auth Tab or a real passkey. It writes
`build/evidence/mobile-sign-in-output.txt` and the screenshots in
`build/evidence/mobile-sign-in/`.

`mobile:e2e:ios` needs Xcode with the iOS 27.2 simulator `iPhone 18 Pro`
(set `ATODE_IOS_DEVICE` and `ATODE_IOS_RUNTIME` for another one). It
installs Maestro 2.13.0 from the pin in `apps/mobile/mise.toml`. When the
simulator is not booted, it boots it with no window (`xcrun simctl boot`)
and shuts it down at the end. It writes
`build/evidence/mobile-ios-e2e-output.txt` and the screenshots in
`build/evidence/mobile-ios/`. The flow taps the Atode item of the share
sheet by its position, so another device can need
`ATODE_IOS_APP_ROW_Y`.

`mobile:test:ios` needs the same simulator. It writes the app's target to
`ios/Flutter/Generated.xcconfig` again, because an integration test leaves
its own target there. Then `xcodebuild test` runs the `RunnerTests` target.
It writes `build/evidence/mobile-ios-swift-tests-output.txt`. The Share
Extension has no Swift test: only `mobile:e2e:ios` runs it.

`mobile:e2e:sync` needs Docker (OrbStack on macOS) and the device of the
other two tasks. It starts a local server with a new database and a random
token, through `e2e/bin/mobile_sync_server.dart`, and drops the database at
the end. It gives the token to Maestro only in the environment variable
`MAESTRO_ATODE_TOKEN`, and writes `<token>` in place of it in the output.
Maestro's own debug files hold the typed token, so the script deletes them.
On iOS the share goes through the inbox file that the extension writes: the
share sheet is proven in `mobile:e2e:ios`. It writes
`build/evidence/mobile-sync-<platform>-output.txt` and the screenshots in
`build/evidence/mobile-sync/`.

## Upload to Play internal testing

Each mobile release uploads to the internal track in the `play` job of the
release workflow. The steps below do the same from a Mac. It needs the Play app record of
`com.nakamadevs.atode`, a service account with release access to it, and the
upload keystore. The full design is in
[specs/gh-67-play-internal-testing.md](specs/gh-67-play-internal-testing.md).

1. Install the pinned Fastlane once: `mise run fastlane:install`
   ([gh-157-release-tool.md](specs/gh-157-release-tool.md)).
2. Set `ATODE_PLAY_JSON_KEY_FILE`, `ATODE_ANDROID_KEYSTORE`, and
   `ATODE_ANDROID_KEYSTORE_PASSWORD`. Keep the files in a private
   temporary folder, outside the repository.
3. Run `mise run mobile:play:validate`. Play checks the bundle and changes
   nothing.
4. Run `mise run mobile:play:internal`. The release is a draft by default,
   because Play takes only drafts before the first publication. Roll it
   out in Play Console, or set `ATODE_PLAY_RELEASE_STATUS=completed` once
   the app has a published release.
5. Set `ATODE_ANDROID_BUILD_NUMBER` to a higher number for each later
   upload. Play refuses a version code that it already has.
6. Unset the variables and delete the temporary folder.
