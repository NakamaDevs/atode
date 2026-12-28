# GH-19 spec: the iOS Share Extension and the App Group inbox

Issue: [#19](https://github.com/NakamaDevs/atode/issues/19).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criteria V2-AC12 to
V2-AC14 (design B: a native extension with no Flutter). This file adds the
detail that those criteria leave open.
Release: `mobile-v0.2.0`, the Android APK and a zipped iOS simulator build.
Milestone: Mobile app v1.

## What we checked first

The issue asks for a check that the App Group container works on the
simulator with no Apple developer account. It works. A simulator build with
no team and no provisioning profile, with the
`com.apple.security.application-groups` entitlement, installs on the iOS
27.2 simulator (Xcode 27.2), and `xcrun simctl get_app_container <device>
com.nakamadevs.atode groups` lists `group.com.nakamadevs.atode`. (The check
ran first with the earlier `dev.nakamadevs.atode` IDs, and the E2E runs it
again with the final ones.) A share
from Safari wrote a file into that container. A device build still needs
the owner's team, which registers the App Group (#21).

## Decisions

1. **Identifiers.** App `com.nakamadevs.atode`, extension
   `com.nakamadevs.atode.ShareExtension`, App Group
   `group.com.nakamadevs.atode`. The owner chose `com.nakamadevs.atode` on
   2026-12-14 as the final ID for iOS and Android (TestFlight and Play).
   Version 0.1.0 used the provisional `dev.nakamadevs.atode`, so this issue
   also changes the Android application ID, and a phone with 0.1.0 must
   uninstall it first. The desktop app keeps its own ID. The owner's Apple
   team is `SZP43QR59Q` (Individual). #21 registers the two bundle IDs and
   the App Group with that team. The simulator build in this issue has no
   team.
2. **The extension is one Swift file with no Flutter.** It reads the first
   URL item (`public.url`, not a file URL) and the first plain text item
   (`public.plain-text`) of the shared items. The subject is the item's
   `attributedTitle`, else its `attributedContentText`. A URL that comes
   as its data representation is read too. It writes one inbox file, shows
   "Saved to Atode" for 1.2 seconds, and closes. With no URL and no text, it
   shows "Nothing to save" and cancels. The app rejects a file over 64 KiB,
   so the extension never writes one: with a URL it drops the text, and
   with no URL it shows "Too long to save" and cancels. It never reads the
   token or the store.
3. **The inbox layout.** `<group>/inbox/<UUID>.json`. The extension writes
   the file to `<group>/inbox/.tmp/` first, then renames it into `inbox/`,
   so the app never reads half a file. A file that the app rejects moves to
   `<group>/inbox/rejected/`.
4. **The inbox file format** is the V2 one:
   `{"v":1,"url":...,"text":...,"subject":...,"at":...}`. The app accepts a
   file only when all of these are true:
   - the name is a UUID-like name: `^[A-Za-z0-9-]+\.json$`;
   - the size is at most 64 KiB;
   - it is a JSON object with `v` equal to `1`;
   - `url`, `text`, and `subject` are each a string or null, and `at` is a
     string.

   Any other file in `inbox/` moves to `rejected/` and is not saved. The app
   does not look at names that start with a dot.
5. **The app reads the inbox on start and on resume.** A Pigeon host method
   `AppHost.inboxFolder()` returns the inbox path, or null when the container
   is not available. Since #169, Android has an inbox in its private folder
   (see [gh-169-android-lost-share.md](gh-169-android-lost-share.md)).
   The app reads the files in order of `at`, then name, in the same serial queue as the Android shares. For each
   valid file it calls the same `MobileController.receive` as Android, then
   deletes the file. "Already saved" and "No link to save" also delete the
   file. If the save fails ("The link was not saved."), the file stays for
   the next start or resume.
6. **`ShareHost.takePendingShare()` returns null on iOS.** iOS has no share
   intent. The same Dart start-up code runs on both platforms.
7. **The app's own data stays outside the App Group.** `AppHost.dataFolder()`
   returns Application Support on iOS, so the extension cannot read the
   store.
8. **The app name in the share sheet is "Atode".** `CFBundleDisplayName` of
   the app and the extension is "Atode".
9. **The E2E uses Maestro 2.13.0, pinned in `apps/mobile/mise.toml`.** Maestro
   opens the Safari menu and the share sheet by element id. The share sheet
   is a remote view, and Maestro gets wrong coordinates for its items, so
   the flow taps the Atode item by its position on the pinned device
   (iPhone 18 Pro, iOS 27.2). The E2E then checks the inbox file, so a tap
   on the wrong item fails the run.
10. **The release has a simulator build.** The macOS job of the release
    workflow runs `mobile:package:ios`: a debug simulator build (the
    simulator cannot run release builds), zipped as
    `atode-mobile-<version>-ios-simulator.zip`. It is not signed for a
    device.

## Criteria added by this spec

```gherkin
Scenario: GH19-AC1 Use the App Group on the simulator without a team
  Given a simulator build with no team and no provisioning profile
  When the E2E installs it on the iOS 27.2 simulator
  Then simctl lists the group.com.nakamadevs.atode container for the app
```

Proof: `mise run mobile:e2e:ios` output.

```gherkin
Scenario: GH19-AC2 Write one inbox file from Safari
  Given Safari on the simulator shows a synthetic page
  When Maestro shares the page to Atode
  Then the extension shows "Saved to Atode" and closes
  And the inbox has one file with the page URL, its title and v 1
  And the extension binary links no Flutter framework
```

Proof: `mise run mobile:e2e:ios`, with screenshots.

```gherkin
Scenario: GH19-AC3 Save the inbox on start
  Given the inbox has a valid file and the app is stopped
  When the app starts
  Then the app shows "Saved" and one row for the URL
  And the inbox file is gone

Scenario: GH19-AC3 Save each file once
  Given the inbox has two valid files for the same URL
  When the app reads the inbox
  Then the store has one link
  And both files are gone
```

Proof: Dart test with a temporary folder, and the E2E.

```gherkin
Scenario: GH19-AC4 Reject a bad inbox file
  Given the inbox has a file that is not valid JSON, has another v, or is too big
  When the app reads the inbox
  Then the app saves nothing from it
  And the file is in rejected/ with the same name
```

Proof: Dart test, and a bad file in the E2E.

```gherkin
Scenario: GH19-AC5 Save the inbox on resume
  Given the app runs in the background
  When a share from Safari writes a file and the app comes back
  Then the app shows "Saved" and the new row
```

Proof: widget test with a resume event, and the E2E.

```gherkin
Scenario: GH19-AC6 Keep the file when the save fails
  Given the store cannot write
  When the app reads a valid inbox file
  Then the file stays in the inbox
```

Proof: Dart test.

```gherkin
Scenario: GH19-AC7 Call the iOS host through Pigeon
  Given the app runs on the simulator
  When the integration test calls AppHost.inboxFolder and ShareHost.takePendingShare
  Then the inbox path is in the App Group container
  And takePendingShare returns null
  And a file written there is saved by the app
```

Proof: `integration_test/ios_inbox_test.dart` on the simulator, run by
`mise run mobile:e2e:ios`.

```gherkin
Scenario: GH19-AC8 Limit the extension source
  Given the ShareExtension target
  When mobile:check runs
  Then the target has one Swift file of at most 120 lines
  And no file in the target imports Flutter
```

Proof: `mise run mobile:check`.

```gherkin
Scenario: GH19-AC9 Publish the simulator build
  Given the release workflow has component=mobile
  When the workflow runs
  Then the macOS job builds atode-mobile-<version>-ios-simulator.zip
  And the release has the APK, the zip and SHA256SUMS for both
```

Proof: the release run.

## Not in this issue

- A device build, TestFlight, and the App Group registration: the owner's
  team (#21). The owner steps go to #21.
- Sign-in and sync (#20).
- Images and files in the share (V2 scope limits).
