# v2 spec: the Flutter mobile app and save from the share sheet

Issue: [#16](https://github.com/NakamaDevs/atode/issues/16) (scope only).
Milestone: [v2: Mobile app](https://github.com/NakamaDevs/atode/milestone/2).

v2 is a Flutter app for iOS and Android. Its first job is to save a link from
another app: the share sheet on iOS, the share intent on Android. It does the
same thing as the Chrome extension: a save works offline and syncs later with
the same server and the same per-device tokens (M8).

This file answers the questions in #16 with sources, sets the design, and
gives numbered criteria. The implementation issues are listed at the end.
Each issue names the criteria it delivers. A test proves a criterion when its
name starts with the criterion ID.

All facts were read on 2026-12-08.

## Decisions

1. **The app lives in `apps/mobile`, outside the pub workspace.** It has its
   own `pubspec.lock` and path dependencies on `packages/*`.
2. **Flutter 3.50.2, pinned with mise in `apps/mobile/mise.toml`,** from the
   official archive with a SHA-256 in `apps/mobile/mise.lock`. The global Flutter on the
   Mac (3.44.8) does not change. FVM is not used.
3. **Pigeon 30.0.4 in platform-channel mode** for every call between Dart and
   the platform. No hand-written `MethodChannel`.
4. **The iOS Share Extension is a small native Swift extension with no
   Flutter.** It writes the shared item to a file in the App Group container
   and closes. The app reads that inbox through Pigeon when it starts or
   comes to the foreground.
5. **Android has no separate Kotlin activity.** The `ACTION_SEND` intent goes
   to `MainActivity` (a `FlutterActivity`). Kotlin passes the text to Dart
   through Pigeon.
6. **The token lives in `flutter_secure_storage`:** the Keychain on iOS, a
   Keystore-backed cipher on Android. The share extension never reads the
   token, so the app needs no shared keychain access group.
7. **Sign-in in the first releases is paste.** The user creates a client in
   the web app (#12), copies the token, and pastes it into the app. GitHub
   sign-in on the phone is a later issue.
8. **Agents test with Android CLI, `xcrun simctl`, and Maestro,** and attach
   screenshots as evidence.
9. **The first releases are local builds** attached to GitHub releases. The
   store channels (TestFlight and the Play internal testing track) come last,
   when the owner has the accounts.

## Answers to the questions in #16

### Q1. iOS: Flutter in the Share Extension, or a small native view?

Flutter can run in a Share Extension. The Flutter guide says: "You can open
your Flutter app directly in some iOS app extensions, such as the Share
extension, with a `FlutterViewController`"
([Flutter: iOS app extensions](https://docs.flutter.dev/platform-integration/ios/app-extensions)).
The same page gives the limits:

- "iOS app extensions have limited memory. It is advisable to only modify an
  app extension's UI if the app extension supports at least 100MB of memory."
- "Flutter doesn't fully support running app extensions in debug mode on
  physical devices ... because a physical device might run out of memory.
  You must use an iOS simulator to test your extension in debug mode."
- "By default, flutter view does not handle scroll gestures in a Share
  extension."
- The extension needs its own engine and its own plugin registration
  (`GeneratedPluginRegistrant.register(with:)`), plus build-phase and scheme
  changes in Xcode.

Apple publishes no number for the extension memory limit. Flutter issues show
the risk is real:
[#135243](https://github.com/flutter/flutter/issues/135243) (a share
extension with Flutter exceeds the memory limit in debug mode, open) and
[#165829](https://github.com/flutter/flutter/issues/165829) (the official
example leaked memory and crashed, closed 2025-04-25).

Apple also says the app and the extension do not talk directly: "There is no
direct communication between an app extension and its containing app;
typically, the containing app isn't even running while a contained extension
is running." Data goes through an App Group: "an app extension and its
containing app can both use the NSUserDefaults API to share access to user
preferences"
([App Extension Programming Guide: Handling Common Scenarios](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html),
[Understand How an App Extension Works](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionOverview.html)).

We compared two designs.

| | A: Flutter in the extension | B: native extension, App Group inbox |
|---|---|---|
| Swift in the extension | Engine and view controller setup, a Pigeon host that reads `NSExtensionItem`, `completeRequest` | Read the URL or text from `NSItemProvider`, write one JSON file, show "Saved", `completeRequest` |
| Swift in the app | None | One Pigeon host method that returns the App Group container path |
| Memory | A second Flutter engine inside a limit Apple does not publish | A few MB |
| Debug on a device | Not supported by Flutter | Normal |
| Offline save | Needs a Dart store in the App Group | The file is the offline queue |
| Sync | The extension would need the token, or the app syncs later | The app syncs later |
| Xcode changes | Build phases, scheme pre-action, plugin registration in the extension | One extension target and the App Group entitlement |

Both designs need about the same amount of Swift, because design A still
needs Swift to start the engine and read the shared item. Design B has no
memory risk and no debug limit. **We choose B.** Design A stays possible
later, only after a release-mode measurement on a real device, which needs
the owner's signing.

**No spike was run.** The open question for design A is the memory use of a
release build in a real extension. The simulator does not apply the device
memory limit, and it cannot run release or profile builds. A device run needs
the owner's Apple signing. So a spike on this Mac cannot answer the question,
and design B does not need the answer.

### Q2. Android: can the intent reach Dart through Pigeon with no Kotlin activity?

Yes. Android delivers `ACTION_SEND` to any activity with this filter
([Receive simple data from other apps](https://developer.android.com/training/sharing/receive)):

```xml
<intent-filter>
    <action android:name="android.intent.action.SEND" />
    <category android:name="android.intent.category.DEFAULT" />
    <data android:mimeType="text/plain" />
</intent-filter>
```

"When receiving a URL, make sure to get the `EXTRA_TEXT` field from the
intent." The Flutter guide for Android developers shows the same flow: the
activity reads the shared text, and Dart asks for it over a channel
([Flutter for Android developers: incoming intents](https://docs.flutter.dev/get-started/flutter-for/android-devs)).
The Flutter app template already gives `MainActivity` the `singleTop` launch
mode, so a share while the app runs arrives in
[`Activity.onNewIntent`](https://developer.android.com/reference/android/app/Activity#onNewIntent(android.content.Intent)).

The design puts the filter on `MainActivity` and replaces the raw channel
with Pigeon:

- A `@HostApi` `ShareHost.takePendingShare()` returns the share that started
  the activity (cold start). Dart calls it once when it is ready.
- A `@FlutterApi` `ShareReceiver.onShare(SharedItem)` sends each later share
  from `onNewIntent` (warm start).

Pigeon generates both ends. `@HostApi()` is "for procedures that are defined
on the host platform" and `@FlutterApi()` is "for procedures that are defined
in Dart" ([pub.dev: pigeon](https://pub.dev/packages/pigeon)). The Kotlin
part is `onCreate`, `onNewIntent`, and `configureFlutterEngine` in
`MainActivity`.

### Q3. Where does the token live, and how does the app get it?

- **iOS:** the Keychain, through
  [`flutter_secure_storage`](https://pub.dev/packages/flutter_secure_storage)
  11.2.0 (published 2026-09-16). The extension never needs the token (design
  B), so there is no `keychain-access-groups` entitlement. If a later design
  gives the extension the token, the package says the App Group must be in
  `keychain-access-groups`, or "values [appear] to be written successfully
  but never actually being written at all."
- **Android:** the same package. It "encrypts data before storing it using
  platform-specific encryption (RSA OAEP + AES-GCM on Android by default)"
  with a key in the Android Keystore, where "key material never enters the
  application process"
  ([Android Keystore system](https://developer.android.com/privacy-and-security/keystore)).
  We do not use `EncryptedSharedPreferences`: it is "Deprecated in 1.1.0"
  ([API reference](https://developer.android.com/reference/androidx/security/crypto/EncryptedSharedPreferences)).
  The token key is excluded from Auto Backup.
- **Sign-in:** M8 gives a token only through the web app's `createClient`,
  shown once (M8-AC14). The first releases ask the user to paste it, as the
  extension options page does (M5-AC1). GitHub sign-in on the phone needs a
  new server route that hands a client token to the app (for example a
  custom-scheme redirect with PKCE). The M8 routes set a web session cookie,
  not a token, so this is a server change and a separate issue.

### Q4. How do agents test it end to end?

| Layer | Tool | What it proves |
|---|---|---|
| Dart unit and widget | `flutter test` | Store, sync, inbox parsing, screens |
| Dart and platform | `integration_test` on the simulator and the emulator | Pigeon calls reach the real Swift and Kotlin |
| Android share | `adb shell am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT <url>` | The intent reaches Dart, cold and warm |
| Android share sheet | Maestro flow, or Android CLI `input tap`/`input text` and `screen capture` | A share from Chrome saves the link |
| iOS share sheet | Maestro flow on the simulator, `xcrun simctl openurl` to open the page | A share from Safari saves the link |
| Screenshots | `android screen capture`, `xcrun simctl io booted screenshot` | Evidence for the release notes |
| Sync | The local Serverpod stack (`mise run e2e`) | A shared link arrives on the server |

Facts about the tools on this Mac:

- Android CLI 1.1.17123800 at `/opt/homebrew/bin/android`, SDK at
  `~/Library/Android/sdk`, AVD `Pixel_9_API_35`. `android --no-metrics info`
  and `emulator list` ran with no license prompt. It has `emulator
  start/stop`, `install`, `run`, `screen capture`, `layout`, and `input
  tap/text/key/swipe`
  ([Android CLI](https://developer.android.com/tools/agents/android-cli)).
  Agents always pass `--no-metrics`.
- Android CLI has no command that sends an intent, so the direct share test
  uses `adb` from the same SDK.
- Maestro 2.6.0 is installed. The latest is 2.13.0 (2026-11-27). The first
  issue that uses Maestro pins a version at least 7 days old.
- Xcode 27.2 has `xcrun simctl openurl`, `io screenshot`, and `pbcopy`.

### Q5. First release, signing, distribution, and what the owner provides

The releases go in steps (see the issue list). Until the owner has the store
accounts, each release is a local build attached to a GitHub release:

- Android: a release APK. With no upload key from the owner, it is signed
  with the debug key, and the release notes say so.
- iOS: a simulator build (`.app` in a zip). A device build needs the owner's
  signing.

The last v2 issue ships to TestFlight (internal testers) and the Play
internal testing track.

**What the owner must provide.** Agents cannot do these steps.

| Item | Needed by | Notes |
|---|---|---|
| Bundle ID and application ID | iOS issue, Android issue | Proposed: `dev.nakamadevs.atode` and `dev.nakamadevs.atode.ShareExtension` |
| App Group ID | iOS issue for a device; to confirm for the simulator | Proposed: `group.dev.nakamadevs.atode`. Flutter's guide says App Groups need an Apple developer account sign-in in Xcode |
| Apple Developer Program membership and Team ID | Device builds, TestFlight | Registers the two bundle IDs and the App Group |
| App Store Connect app record and internal testers | TestFlight | |
| Google Play Console account and app record | Internal testing track | |
| Android upload keystore | Signed APK, Play | Kept in 1Password, never in the repository |
| Signing secrets for the release workflow | TestFlight, Play | GitHub settings are the owner's |

## Design

### Repository layout

```text
apps/mobile/
  mise.toml          Flutter 3.50.2 pin
  pubspec.yaml       path deps on packages/*, own pubspec.lock
  pigeons/           Pigeon definitions (outside lib/, as the Pigeon docs advise)
  lib/
  android/           MainActivity.kt, the intent filter
  ios/               Runner, ShareExtension target
  maestro/           share flows
  CHANGELOG.md
```

**Why outside the workspace.** We tried a pub workspace with a member that
depends on `flutter: sdk: flutter`. With no Flutter on `PATH`, `dart pub get`
fails: "Because mobile depends on flutter from sdk which doesn't exist (the
Flutter SDK is not available), version solving failed." CI runs on Linux with
the Dart SDK only, and `mise run verify` runs `dart pub get
--enforce-lockfile`. A package outside the workspace can still use a
`resolution: workspace` package by path: that resolved with no error. So the
root `pubspec.yaml` does not list `apps/mobile`. The root has no
`analysis_options.yaml` today, and `dart analyze` at the root reads every
folder. So the skeleton issue adds one that excludes `apps/mobile/**`. The
root `dart:format` task runs `dart format --set-exit-if-changed .`, which an
analyzer exclude does not stop. The skeleton issue also limits that task to
the workspace members, so it does not read `apps/mobile` or the generated
Pigeon files.

**Why Flutter 3.50.2.** Flutter 3.50.2 (2026-12-04) has Dart 3.14.2. Flutter
3.50.1 has Dart 3.14.0, which does not satisfy the packages' `sdk: ^3.14.1`.
3.50.2 leaves the 7-day quarantine on 2026-12-11, so no app issue pins it
before that date. The archives and SHA-256 values
([releases_macos.json](https://storage.googleapis.com/flutter_infra_release/releases/releases_macos.json),
[releases_linux.json](https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json)):

| Platform | Archive | SHA-256 |
|---|---|---|
| macOS arm64 | `stable/macos/flutter_macos_arm64_3.50.2-stable.zip` | `b68ccf5b6632f71ab0c8c7071e9e5017880933a311c164a51c7d03719f7d9578` |
| Linux x64 | `stable/linux/flutter_linux_3.50.2-stable.tar.xz` | `7a625ddf6a3370342e36e9a8b81092150f02455457ba81a17286e1ad0fd71462` |

The pin uses mise's `http:` backend, like the Dart pin in the root
`mise.toml`.

**Pigeon.** 30.0.4 (published 2026-11-17) needs Flutter 3.44 or Dart 3.12
(changelog for 30.0.3). The Flutter docs say "Pigeon with native interop is
in preview and isn't stable for production use"
([Pigeon](https://docs.flutter.dev/interop/pigeon)), so we use platform
channels. Pigeon is a dev dependency, and the generated files are committed.
"Both sides of the communication ... must be generated with the same version
of Pigeon" (pub.dev).

### Shared Dart code

The extension's local store and sync loop are pure Dart, but they live in
`apps/chrome_extension/lib/src`: `ChromeStorageLinkStore` and `LinkSyncer`
over a `StorageArea` key-value interface, plus `LinkSaver` and
`SyncSettings`. The first issue moves them to a pure-Dart package, with two
changes so that the mobile app can reuse them:

- **The settings store becomes an interface.** Today `SyncSettingsStore`
  writes the server URL and the token under `atode.settings.v1` in the same
  `StorageArea` as the links. On mobile that area is a plain file, so the
  token must not go there. The extension backs the interface with
  `chrome.storage.local`. The app backs it with `flutter_secure_storage`.
- **The save logic leaves the Chrome concepts.** `LinkSaver` takes a `Badge`
  and has `saveTab({tabId})`. The package gets a save call that takes a URL
  and a title. The extension keeps the badge and the tab in its own code.

Then the mobile app gives a file-backed `StorageArea` for the links and
reuses the rest. The extension keeps its `chrome.storage` area.

### The save path

```mermaid
flowchart LR
  subgraph iOS
    S[Share Extension<br/>Swift] -->|JSON file| G[(App Group inbox)]
    G -->|Pigeon: inbox path| D
  end
  subgraph Android
    I[ACTION_SEND] --> M[MainActivity<br/>Kotlin] -->|Pigeon| D
  end
  D[Dart: LinkSaver] --> L[(Local store)] --> Y[LinkSyncer] -->|token| SV[Atode server]
```

Both platforms give Dart the same Pigeon class, `SharedItem`:

| Field | Android | iOS |
|---|---|---|
| `text` | `EXTRA_TEXT` | The plain text item, if any |
| `url` | Null; Dart finds the URL in `text` | The URL item, if any |
| `subject` | `EXTRA_SUBJECT`, if any | The item's `attributedTitle` or `attributedContentText`, if any |

An inbox file holds one share as JSON:
`{"v":1,"text":...,"url":...,"subject":...,"at":...}`, named by a random id. The app saves each file, then deletes it. A file that
does not parse moves to a `rejected/` folder and is not saved.

### Scope limits

- Only text and URLs. No images or files.
- Sync is what M5 syncs: new links in both directions. Changes and deletes
  wait for [#7](https://github.com/NakamaDevs/atode/issues/7).
- No background sync on either platform. The app syncs at start, on resume,
  after a save, and on pull to refresh.

## Criteria

### Shared package

**V2-AC1.** Given the moved store, saver, syncer, and settings, when the M2
`linkStoreContract` suite and the M5 sync tests run against the new package,
then they pass, and the package imports no `dart:io`, `dart:html`, or
Flutter. The settings store is an interface, and the save call takes a URL
and a title with no badge or tab. Proof: tests in `verify`.

**V2-AC2.** Given the extension built on the new package, when `mise run e2e`
runs, then every M3 and M5 check passes unchanged. Proof: local E2E.

### App and toolchain

**V2-AC3.** Given a machine with mise, when an agent runs the mobile setup
task in `apps/mobile`, then Flutter 3.50.2 installs from the pinned archive
with its SHA-256 checked, and the global Flutter does not change. Proof: task
output.

**V2-AC4.** Given a machine without Flutter, when `mise run verify` runs at
the root, then it passes and does not resolve, analyze, or format
`apps/mobile`. Proof: `verify`
with Flutter removed from `PATH`.

**V2-AC5.** Given `apps/mobile`, when the mobile check task runs, then
`flutter analyze --fatal-infos`, the format check, and `flutter test` pass,
and the committed Pigeon output equals a fresh generation. Proof: task
output.

### Local save

**V2-AC6.** Given the file-backed `StorageArea`, when the `linkStoreContract`
suite runs against it, then it passes, and a store opened again after a
restart holds the same links. Proof: test.

**V2-AC7.** Given a shared text that contains a URL, when the app saves it,
then the store holds one link with that URL normalized by `atode_core`, and
the title is the shared subject or the text around the URL. A text with no
`http` or `https` URL saves nothing and shows "No link to save". Proof: unit
test.

**V2-AC8.** Given no network or no token, when the user shares a URL, then
the link is saved locally and marked to push. Proof: test and E2E.

### Android share

**V2-AC9.** Given the app is not running, when an `ACTION_SEND` intent with a
URL in `EXTRA_TEXT` starts it, then Dart gets the item from
`ShareHost.takePendingShare()` and saves it once. Proof: integration test on
the emulator.

**V2-AC10.** Given the app is running, when a second `ACTION_SEND` intent
arrives, then Dart gets it through `ShareReceiver.onShare` and saves it
once. A configuration change, such as a rotation, does not save it again.
Proof: integration test on the emulator.

**V2-AC11.** Given Chrome on the emulator shows a page, when an agent shares
it to Atode through the share sheet, then the app shows "Saved" and the link
is in the list. Proof: Maestro or Android CLI flow with screenshots.

### iOS share

**V2-AC12.** Given Safari on the simulator shows a page, when an agent shares
it to Atode, then the Share Extension writes one inbox file and closes, with
no Flutter engine in the extension. Proof: Maestro flow with screenshots,
and the file in the App Group container.

**V2-AC13.** Given inbox files, when the app starts or resumes, then it saves
each item once, deletes the file, and moves a file that does not parse to
`rejected/`. Proof: Dart test with a temporary folder, and an integration
test on the simulator.

**V2-AC14.** Given the extension target, when it is built, then its Swift is
one file of at most 120 lines, and it has no dependency on Flutter. Proof:
review of the diff and the build settings.

### Token and sync

**V2-AC15.** Given a pasted server URL and token, when the user saves them,
then they pass the M5-AC1 URL and token validation rules, the settings go
to `flutter_secure_storage` and never to the file-backed `StorageArea`,
and the token never appears in logs, the UI after saving, or an inbox file.
Proof: test.

**V2-AC16.** Given a saved token and the local server, when the user shares
a URL with the network on, then the link reaches the server, and a link
saved by another client appears in the app after a sync. Proof: E2E against
the local Serverpod stack on the emulator and the simulator.

**V2-AC17.** Given a wrong or revoked token, when the app syncs, then local
saves keep working, and the app shows that sync failed with no server
message and no token. Proof: test.

### Distribution

**V2-AC18.** Given the owner's accounts, signing items, and App Group, when
the release workflow runs, then a build reaches TestFlight internal testing
and the Play internal testing track, and no signing secret is in the
repository or the logs. Proof: workflow run and store screenshots.

## Out of scope

- Images, files, and rich content from the share sheet.
- Background sync and push notifications.
- Read state, archive, tags, and deletes on the phone (#7 first).
- A public App Store or Play Store listing.
- Flutter in the iOS extension (design A), until a device measurement.

## Issues

| Order | Issue | Criteria | Release |
|---|---|---|---|
| 1 | [#17](https://github.com/NakamaDevs/atode/issues/17) Move the local store and sync loop to a shared package | V2-AC1, AC2 | `chrome-extension` patch |
| 2 | [#18](https://github.com/NakamaDevs/atode/issues/18) Mobile app skeleton and Android share intent, offline save | V2-AC3 to AC11 | `mobile-v0.1.0` (Android APK) |
| 3 | [#19](https://github.com/NakamaDevs/atode/issues/19) iOS Share Extension with an App Group inbox | V2-AC12 to AC14 | `mobile-v0.2.0` (adds the iOS simulator build) |
| 4 | [#20](https://github.com/NakamaDevs/atode/issues/20) Paste a token and sync | V2-AC15 to AC17 | `mobile-v0.3.0`, after #19 |
| 5 | [#21](https://github.com/NakamaDevs/atode/issues/21) TestFlight and the Play internal testing track | V2-AC18 | `mobile-v1.0.0` |
| 6 | [#22](https://github.com/NakamaDevs/atode/issues/22) GitHub sign-in on the phone | to be specified | server and mobile |
