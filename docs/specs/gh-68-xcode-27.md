# GH-68 spec: build the macOS and TestFlight jobs with Xcode 27

Issue: [#68](https://github.com/NakamaDevs/atode/issues/68).

## Goal

From April 2027, App Store Connect accepts only builds made with the iOS 27
SDK or later. Build 5801 of mobile 0.5.0 got the warning ITMS-90725: the
`testflight` job used `macos-latest`, which gave Xcode 26.6 (17F113). The
`macos` job (the CLI and desktop archives, the iOS simulator zip) used the
same image. Both jobs move to Xcode 27, and a change of a default image
cannot bring the old SDK back.

## Decisions

1. **Image.** Both jobs use the GitHub-hosted label `xcode-27`. GitHub made
   it generally available on 2026-11-23 (actions/runner-images#15397). The
   repository is public, so the standard label has no cost. The
   `xcode-27-xlarge` label is billed, so the jobs do not use it.
2. **Xcode.** Both jobs set `DEVELOPER_DIR` to
   `/Applications/Xcode_27.2.app/Contents/Developer`. The default Xcode of
   the image is 27.1, so the jobs select 27.2 explicitly. Xcode 27.2
   (27B52) is the version of local builds. It is on the image since image
   20261104 (more than 7 days).
3. **Pins.** A hosted label cannot be pinned to an image version. So the
   first step of each job runs `scripts/xcode_check.py`. It stops the job
   when:
   - `xcodebuild -version` is not the pinned version and build;
   - the iOS SDK or the macOS SDK is older than 27;
   - the date in `ImageVersion` is less than 7 days before the run, or
     `ImageVersion` is not set.
   It prints one line with the Xcode, the SDKs, and the image, for the
   release evidence.
4. **Flutter.** Flutter 3.50.2 stays. Local builds of the mobile and
   desktop apps use it with Xcode 27.2.
5. **Proof.** No empty release. The next mobile release that has a change
   runs on the new jobs. Its evidence has the run link and the check line
   of the `testflight` job, and the Apple email has no ITMS-90725 warning.

## Acceptance criteria

```gherkin
Scenario: GH68-AC1 Both macOS jobs run on the Xcode 27 image
  Given the release workflow
  When the macos job or the testflight job starts
  Then the job runs on the label xcode-27
  And no job of the workflow uses macos-latest
```

```gherkin
Scenario: GH68-AC2 Both macOS jobs select the pinned Xcode
  Given the release workflow
  When the macos job or the testflight job starts
  Then DEVELOPER_DIR is the Developer folder of Xcode_27.2.app
  And the pinned version is 27.2 with build 27B52
  And the first step after checkout runs scripts/xcode_check.py
```

```gherkin
Scenario: GH68-AC3 The check stops a job with an other Xcode or an old SDK
  Given xcodebuild gives a version or a build that is not the pin, or an SDK older than 27
  When scripts/xcode_check.py runs
  Then it exits with 1 and names the value that is wrong
```

```gherkin
Scenario: GH68-AC4 The check stops a job on an image less than 7 days old
  Given ImageVersion has a date less than 7 days before the run, or no ImageVersion is set
  When scripts/xcode_check.py runs
  Then it exits with 1 and names the image version
```

```gherkin
Scenario: GH68-AC5 The check prints the toolchain for the evidence
  Given the pinned Xcode, SDKs of 27 or later, and an image at least 7 days old
  When scripts/xcode_check.py runs
  Then it exits with 0
  And it prints the Xcode version and build, the iOS and macOS SDK versions, and the image version
```

```gherkin
Scenario: GH68-AC6 A mobile release uploads a build made with the iOS 27 SDK
  Given a mobile version with a change
  When its release run uploads the build to TestFlight
  Then the log of the testflight job shows Xcode 27.2 and iOS SDK 27.2
  And the Apple email for that build has no ITMS-90725 warning
```

## Tests

- `scripts/test_release.py`: GH68-AC1, AC2.
- `scripts/test_xcode_check.py`: GH68-AC3, AC4, AC5. The tests give fake
  command output and a fixed date. They run no Xcode.
- GH68-AC6: the release run of the next mobile version, with its evidence
  in `evidence/mobile-v<version>/`.
