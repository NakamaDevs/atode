# GH-21 spec: TestFlight upload in the mobile release

Issue: [#21](https://github.com/NakamaDevs/atode/issues/21).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criterion V2-AC18 (the
iOS half). The Play internal testing track waits for the owner's upload
keystore and Play Console app, and is not in this spec.
Release: `mobile-v0.5.0`.

## What the owner set up (2026-12-14)

- Team `SZP43QR59Q`. App IDs `com.nakamadevs.atode` (App Groups,
  Associated Domains) and `com.nakamadevs.atode.ShareExtension` (App
  Groups). App Group `group.com.nakamadevs.atode`.
- The App Store Connect app "Atode – Read Later", Apple ID `6847145624`.
- The internal TestFlight group "Owner", with automatic distribution.
- A team API key with the Admin role. The repository secrets
  `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and
  `APP_STORE_CONNECT_KEY_P8`.

## Decisions

1. **Signing option A (owner's choice).** `xcodebuild` archives and exports
   with `-allowProvisioningUpdates` and the API key. Apple's cloud makes
   the certificates and profiles. The runner gets no certificate from us,
   and this Mac has none.
2. **A `testflight` job in `release.yml`.** It runs only for the `mobile`
   component, on the hosted macOS runner, after `verify` and the `macos`
   job pass. `publish` waits for it. So a failed upload gives no tag, and
   the same version can run again.
3. **The key file.** The job writes `APP_STORE_CONNECT_KEY_P8` with mode
   600 to a new folder in `$RUNNER_TEMP`, and deletes the folder in an
   `always()` step. No step prints it. The key ID and the issuer ID go
   only through `env`, so GitHub masks them in the log.
4. **The build number grows on each upload.** It is
   `GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT`. The run number of
   `release.yml` grows on each run, and a re-run of a job gets a new
   attempt number. The version stays the version of `pubspec.yaml`.
5. **Internal testing only.** The export options set
   `testFlightInternalTestingOnly`, so the build cannot go to external
   testers or to App Review. Nothing in the workflow submits for review.
6. **The team is in the project.** `DEVELOPMENT_TEAM = SZP43QR59Q` for the
   Runner and ShareExtension targets. The simulator build does not sign
   with it.
7. **Proof from App Store Connect.** After the upload, the job reads the
   build from the App Store Connect API with a short-lived token (ES256,
   20 minutes). It waits until processing ends, and prints the processing
   state, the internal TestFlight state, and the beta groups of the build.
   A `FAILED` or `INVALID` build fails the job.

## Criteria

```gherkin
Scenario: GH21-AC1 Upload the mobile release to TestFlight
  Given the release workflow runs for the mobile component
  When the verify job and the macOS job pass
  Then the testflight job archives the app with the team SZP43QR59Q
  And it uploads the build to App Store Connect with the API key
  And the publish job waits for the testflight job
```

Proof: `scripts/test_release.py` (the workflow) and the release run.

```gherkin
Scenario: GH21-AC2 Run the testflight job only for the mobile component
  Given the release workflow runs for another component
  When the jobs start
  Then the testflight job does not run
  And the publish job still runs
```

Proof: `scripts/test_release.py`.

```gherkin
Scenario: GH21-AC3 Keep the API key out of the repository and the logs
  Given the testflight job has the three App Store Connect secrets
  When the job runs
  Then it writes the key to a temporary file with mode 600
  And no step prints the key
  And an always() step deletes the file
```

Proof: `scripts/test_release.py`, and a scan of the run log for the key.

```gherkin
Scenario: GH21-AC4 Give each upload a larger build number
  Given a run number and a run attempt
  When the testflight job makes the build number
  Then the number is the run number times 100 plus the attempt
  And a later run or a later attempt gives a larger number
```

Proof: `scripts/test_testflight.py`.

```gherkin
Scenario: GH21-AC5 Allow internal testing only
  Given the export options of the testflight job
  When xcodebuild exports the archive
  Then the method is app-store-connect and the destination is upload
  And testFlightInternalTestingOnly is true
```

Proof: `scripts/test_testflight.py`.

```gherkin
Scenario: GH21-AC6 Show the build in TestFlight
  Given the upload succeeded
  When the job reads the build from the App Store Connect API
  Then the build has the processing state VALID
  And the job prints its internal TestFlight state and its beta groups
```

Proof: the log of the release run, and `evidence/mobile-v0.5.0/`.

```gherkin
Scenario: GH21-AC7 Sign the API token correctly
  Given an EC P-256 key
  When the token tool signs a token
  Then the token header names ES256 and the key ID
  And the signature is 64 bytes that verify with the public key
```

Proof: `scripts/test_testflight.py`, with a key that the test makes.
