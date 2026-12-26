## Evidence

This release gives the mobile app the navigation of the web app: Saved
links, Sessions, and Settings
([#136](https://github.com/NakamaDevs/atode/issues/136)). It adds the
Sessions view and the tag filter
([#126](https://github.com/NakamaDevs/atode/issues/126)), and the swipe
actions on a link
([#121](https://github.com/NakamaDevs/atode/issues/121)). The specs are
`docs/specs/gh-133-global-navigation.md`,
`docs/specs/gh-126-app-sessions-view.md`, and
`docs/specs/gh-121-swipe-link-actions.md`.

The checks ran on `fcca74b2` plus the version bumps of this release.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` (analyze, widget tests, Pigeon output): 210 passed, 26 skipped | Passed | `mobile-check-output.txt` |
| `mise run mobile:package`: the release APK builds. An offline Gradle build with the changed `build.gradle.kts` passed first | Passed | `mobile-e2e-output.txt` |
| `mise run mobile:e2e` on the Android emulator, first run: the share from Chrome did not start (see below) | Failed | `mobile-e2e-output-first-run.txt` |
| `mise run mobile:e2e` again: cold share, warm share, rotation, recent apps, and an offline share from Chrome | Passed | `mobile-e2e-output.txt`, `mobile-chrome-saved.png` |
| `mise run mobile:e2e:ios` on the iOS 27.2 simulator: share from Safari, cold start, resume, new start, tap, and swipe | Passed | `mobile-ios-e2e-output.txt`, `ios-10-swipe-shows-browsers.png` |

The SHA-256 in the output files is the sum of a local APK, **not of the file
of this release**. The APK is signed with the debug key of the machine that
builds it.

### The first Android run

Chrome on the emulator showed its question about notifications above the
test page. The script closes this question only after it finds the page, so
the run stopped. A tap on "No thanks" in the emulator closed the question,
and the full second run passed. No code changed between the runs.

Known limit:

- On iOS, Safari opens only `https` links from Atode.

### Not checked

- A real iPhone or Android phone: the swipe with Chrome and Brave (#121),
  "Open next" (#126), and the navigation (#136).
- TalkBack and VoiceOver (#136).
- The sync on a device, and a rename of a session against a real server
  from the app (#126).
- The swipe to the browsers on the Android emulator. Only widget tests cover
  it there.
- The update of an installed 0.8.0 on a phone.
