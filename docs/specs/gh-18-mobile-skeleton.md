# GH-18 spec: the mobile app skeleton and the Android share intent

Issue: [#18](https://github.com/NakamaDevs/atode/issues/18).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criteria V2-AC3 to
V2-AC11. This file adds the detail that those criteria leave open, and
brings them up to date with #17 and #30.
Release: `mobile-v0.1.0`, an Android APK. Milestone: Mobile app v1.

## What changed since the v2 spec

- #17 moved the store, the saver, and the syncer to `packages/atode_local`.
  The app uses `StorageAreaLinkStore`, `LinkSaver`, and `LinkSyncer` from
  there.
- #30 added a root `analysis_options.yaml` that excludes `apps/desktop/**`.
  This issue adds `apps/mobile/**` to it.
- `LinkSaver.save(url:, title:)` takes a `LinkSource`, and
  `atode_core` has no source for the phone.

## Decisions

1. **A share saves with `LinkSource.manual`.** A new value, for example
   `mobileShare`, is not safe yet: the server, the CLI, the extension, and
   the desktop app throw `FormatException('Unknown link source.')` on a
   name they do not know. #18 does not sync, so the source stays local.
   #20 decides on a new value, after every client accepts unknown sources.
2. **No token and no `flutter_secure_storage` in #18.** The app has no
   sign-in yet (#20). It still records each new link as a link to push, in
   the same `SyncState` that the extension uses, so #20 pushes it with no
   migration (V2-AC8).
3. **The data folder comes through Pigeon.** A `@HostApi`
   `AppHost.dataFolder()` returns the app's private `filesDir`. The app
   needs no `path_provider` plugin, and so no plugin code at all.
4. **The file-backed `StorageArea`** keeps each key in `<key>.json` in
   `<dataFolder>/atode`. A write goes to a temporary file first, then a
   rename, so a crash leaves the old value or the new one.
5. **Application ID `dev.nakamadevs.atode`, provisional.** The owner has
   not confirmed it. It becomes permanent at the first Play upload (#21).
   The release notes say it is provisional.
   Update 2026-12-14: the owner chose `com.nakamadevs.atode` as the final
   ID. Release 0.1.0 has the old ID; later releases have the new one.
6. **The APK is signed with the debug key of the build machine.** The
   owner has no upload key for us. The release job runs on a fresh runner,
   so each release has a different debug key: to update, uninstall the old
   APK first. The release notes say so.
7. **The cold and warm proof is an E2E with the release APK.** An
   `integration_test` run starts the app itself, so it cannot cold-start
   the app with an `ACTION_SEND` intent. The E2E installs the release APK
   on the emulator, sends the intents with `adb shell am start`, and reads
   the screen with `uiautomator dump`. The status line tells a new save
   ("Saved") from a second delivery of the same share ("Already saved"), so
   a double delivery is visible.
8. **The Chrome share runs offline.** The E2E serves a synthetic page from
   the host, opens it in Chrome on the emulator, turns the network of the
   emulator off, and shares the page to Atode with Android CLI taps.

## Android share flow

- `MainActivity` (a `FlutterActivity`, `singleTop`) has the `SEND`
  `text/plain` intent filter.
- In `onCreate`, with no saved state and not launched from the recent
  apps, it writes the `ACTION_SEND` item to the inbox folder. `onNewIntent`
  writes each later share there too. Dart reads the inbox on start and on
  resume, and deletes each file after the save (#169, see
  [gh-169-android-lost-share.md](gh-169-android-lost-share.md)).
- When the phone cannot write the file, the share stays in the memory of the
  activity. `ShareHost.takePendingShare()` returns it once, then null. After
  that call, `onNewIntent` sends such a share through
  `ShareReceiver.onShare`.
- `configChanges` of the template includes `orientation` and
  `screenSize`, so a rotation does not create the activity again. A
  re-creation for another reason has saved state and does not read the
  intent again (V2-AC10). The share is in the inbox by then.

## Criteria added by this spec

```gherkin
Scenario: GH18-AC1 Save a shared URL on cold start
  Given the emulator has the release APK and the app is stopped
  When adb sends ACTION_SEND with a synthetic URL
  Then the app shows "Saved" and one row for that URL
```

Proof: `mise run mobile:e2e`.

```gherkin
Scenario: GH18-AC2 Save a second share in the running app
  Given the app is running after GH18-AC1
  When adb sends a second ACTION_SEND with another URL
  Then the share arrives through onNewIntent
  And the app shows "Saved" and two rows
  And rotation preserves the status and both rows

Scenario: GH18-AC2 Reopen from recent apps without replaying a share
  Given I pressed Back after the second share
  When I reopen the app with FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY
  Then the app saves nothing and keeps two rows
  And the status line has no share result
```

Proof: `mise run mobile:e2e`.

```gherkin
Scenario: GH18-AC3 Share a page without network access
  Given Chrome shows a synthetic page on an offline emulator
  When the agent shares the page to Atode through the Chrome share sheet
  Then the app shows "Saved" and lists the link
```

Proof: `mise run mobile:e2e`, with screenshots.

```gherkin
Scenario: GH18-AC4 Queue a new link
  Given the URL is new
  When the app saves it
  Then the stored SyncState includes its normalized URL in pending
```

Proof: test.

```gherkin
Scenario: GH18-AC5 Verify the mobile build inputs
  Given the mobile app has a committed lockfile and Pigeon output
  When I run mise run mobile:check
  Then it resolves from apps/mobile/pubspec.lock
  And it runs flutter analyze --fatal-infos, the format check and flutter test
  And it fails if fresh Pigeon output differs from the committed files
```

Proof: task output, and a test that edits
a generated file.

```gherkin
Scenario: GH18-AC6 Publish the Android build
  Given the release workflow has component=mobile
  When the workflow runs
  Then it runs the mobile check and builds the release APK on Linux
  And it publishes atode-mobile-<version>.apk and SHA256SUMS with the evidence
```

Proof: the release run.

## Known limits

- **V2-AC6 has no `linkStoreContract` run.** `atode_sync_testing` needs
  `test` 1.33.0, which conflicts with the `test_api` that `flutter_test`
  pins in Flutter 3.50.2 (#30 found the same). The app tests the file area
  and a `StorageAreaLinkStore` on it, with a restart. The contract suite
  already covers `StorageAreaLinkStore` in `packages/atode_local`.

## Not in this issue

- iOS (#19), sign-in and sync (#20), store uploads (#21).
- A source value for the phone (decision 1).
