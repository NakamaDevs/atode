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

1. **Signing option A (owner's choice).** Apple's cloud keeps the
   distribution certificate and makes the profiles. The runner gets no
   certificate from us, and this Mac has none.
   - Only the export gets `-allowProvisioningUpdates` and the API key.
   - The archive has an ad hoc signature, which needs no certificate.
     `xcodebuild` archives with `CODE_SIGNING_ALLOWED=NO`, and then
     `codesign` signs the frameworks, the Share Extension, and the app. Xcode
     refuses to do this itself: "requires a provisioning profile".
   - The ad hoc signature carries the entitlements. The log of an export
     shows that Xcode reads them there. Entitlements are a part of a
     signature, so an archive with no signature has none to read.
   - Until mobile 0.9.0, automatic signing used a development certificate for
     the archive. Release run 52417492303 failed on 2026-12-29 because the
     account had the maximum number of certificates.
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
  Then the testflight job archives the app and exports it with the team SZP43QR59Q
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

## Simulator gates before an upload (added 2026-12-14)

The owner asked for these gates before the first TestFlight build. They
run on the iOS simulator with synthetic pages on `127.0.0.1`. They use no
account, no token, and no server.

8. **Swift tests of the iOS host.** `apps/mobile/ios/RunnerTests` had only
   the template of Xcode, with no test. It now tests `AtodeHost`, the
   Swift side of the Pigeon calls. `mise run mobile:test:ios` runs it in
   the Runner app on the simulator. The Share Extension has no Swift test:
   its code is one view controller (GH19-AC8), and only the E2E runs it.
9. **The E2E checks the store, not only the screen.** The store is the
   file `atode.links.v1.json` in the app's data container. It has one
   entry for each URL. The E2E reads it with `simctl get_app_container`.
10. **Maestro taps the share sheet at a point.** This is decision 9 of the
    GH-19 spec, and it does not change. The inbox file proves that the tap
    hit the Atode item. No native UI test drives the share sheet.

```gherkin
Scenario: GH21-AC8 Test the iOS host in Swift
  Given the Runner app on the iOS simulator
  When mise run mobile:test:ios runs the RunnerTests target
  Then the data folder is the Application Support folder of the app
  And the inbox folder is the inbox folder of the App Group
  And the data folder is outside the App Group container
  And takePendingShare returns nil
```

Proof: `mise run mobile:test:ios` output.

```gherkin
Scenario: GH21-AC9 Start a new install
  Given a new install of the simulator build
  When the app starts
  Then the app shows "No saved links yet."
  And the store has no link
```

Proof: `mise run mobile:e2e:ios`, with a screenshot.

```gherkin
Scenario: GH21-AC10 Keep the links after a new start
  Given the app saved two pages from Safari
  When the app stops and starts again in a new process
  Then the list has one row for each page
  And the store is the same as before the stop
  And the inbox is empty
```

Proof: `mise run mobile:e2e:ios`, with a screenshot.

```gherkin
Scenario: GH21-AC11 Save a page one time
  Given the app saved a page from Safari
  When Maestro shares the same page to Atode again
  Then the app shows "Already saved"
  And the list has one row for the page
  And the store did not change
```

Proof: `mise run mobile:e2e:ios`, with a screenshot.

## Encryption answer and the HTTP client (2026-12-14)

The encryption record is `docs/mobile-export-compliance.md`. It showed
that the HTTPS calls of the app used BoringSSL inside `Flutter.framework`,
not the TLS of iOS. The owner then decided three things, on 2026-12-14:

1. `ITSAppUsesNonExemptEncryption` is `NO` "for now".
2. The app will not be on the App Store in France.
3. The HTTPS calls move to `URLSession` with `package:cupertino_http`.
   The code keeps one way to make a call on all platforms. A group of
   platforms can have its own HTTP client.

How the app does it:

- **One class makes each call.** `TransportClient` in `atode_client` is the
  generated `Client` with one change: each endpoint call goes through a
  `package:http` client. The request and the errors stay the same as in
  `serverpod_client`.
- **One function selects the HTTP client.** iOS and macOS get
  `CupertinoClient` (`URLSession`) with an ephemeral session, so no
  response and no cookie goes to the disk. Each other platform gets
  `IOClient` (`dart:io`). Android stays on `dart:io` until #67 decides
  differently.
- **The Serverpod client makes the call.** Since the upgrade to
  `serverpod_client` 4.2.0 (#63), `TransportClient` passes the HTTP client
  to `httpClientOverride` of the generated client. It no longer copies the
  call logic.

App Transport Security now applies to the calls on iOS. `http://` works
only for a local address (`NSAllowsLocalNetworking` in `Info.plist`). The
app had that rule for the server URL before, so a user sees no change.
BoringSSL stays in `Flutter.framework`, because each Flutter app has it.
The calls of the app do not use it.

```gherkin
Scenario: GH21-AC12 State the encryption answer in the app
  Given the Info.plist of the iOS app
  When a tool reads ITSAppUsesNonExemptEncryption
  Then the value is false
```

Proof: `scripts/test_mobile_ios_plist.py`.

```gherkin
Scenario: GH21-AC13 Send the same request as the Serverpod client
  Given a local HTTP server that records each request
  When the generated client and the transport client make the same call
  Then the two requests have the same method, path, and body
  And they have the same Content-Type and Authorization headers
```

```gherkin
Scenario: GH21-AC14 Keep the errors of the Serverpod client
  Given a transport client
  When the server answers 401
  Then the call asks the key provider for one refresh and tries one more time
  And a second 401 gives ServerpodClientUnauthorized
  And a call that cannot connect gives a ServerpodClientException with the status -1
```

```gherkin
Scenario: GH21-AC15 Close the HTTP client with the Serverpod client
  Given a transport client
  When the app closes it
  Then the HTTP client of the transport client is closed
```

Proof of AC13 to AC15: `packages/atode_client/test/transport_client_test.dart`.

```gherkin
Scenario: GH21-AC16 Select the HTTP client by platform
  Given the mobile app
  When it opens a connection to the server on iOS or macOS
  Then the HTTP client is the URLSession client
  And on each other platform the HTTP client is the dart:io client
  And no file of the app makes the generated client directly
```

Proof: `apps/mobile/test/transport_test.dart`.

```gherkin
Scenario: GH21-AC17 Use the TLS of iOS for the calls
  Given the app on the iOS simulator and a local endpoint that records the ClientHello
  When the app checks an https server on the sync screen
  Then the ClientHello has the shape of Safari on the same simulator
  And it does not have the shape of the Dart SDK
```

Proof: `scripts/tls_client_hello.py`, with the result in
`evidence/mobile-ios-url-session-2026-12-14/`. The sync E2E
(`mise run mobile:e2e:sync ios`) shows that the calls still work.

```gherkin
Scenario: GH21-AC18 Print the crypto inventory of the signed archive
  Given the testflight job made the signed archive
  When the job continues
  Then the job log has the crypto inventory of that archive
  And the upload does not start if the app has no URLSession client
```

Proof: `scripts/test_mobile_ios_plist.py` (the order of the steps) and the
log of the release run. The owner asked for this on 2026-12-14, to compare
the signed build with the record.

```gherkin
Scenario: GH21-AC19 Archive the app with no certificate
  Given a runner with an empty keychain
  When the testflight job archives the app
  Then xcodebuild archive gets no API key and makes no certificate
  And the archive has an ad hoc signature with the entitlements of the app and of the Share Extension
```

Proof: `scripts/test_testflight_signing.py`, the Ruby tests of the lane, and
a local archive on a Mac with no signing identity:
`evidence/gh-21-ad-hoc-archive-2026-12-28/`.

```gherkin
Scenario: GH21-AC20 Check the entitlements before the upload
  Given the archive of the app
  When the testflight job exports it with the distribution certificate
  Then the archive and the exported app have the App Group in the app and in the Share Extension
  And the archive and the exported app have webcredentials:atode.nakamadevs.com in the app
  And the exported app has the signature of the team SZP43QR59Q
  And the upload does not start if one of them is missing
```

Proof: `scripts/test_testflight_signing.py` with small test bundles, and the
log of the release run. An upload leaves no app on the disk. So the script
exports the app to a local file, checks it, and then exports the same
archive again with the same options for the upload. The fastlane lane uploads
the file that it checked. Only a release run can prove the export with the
certificate in Apple's cloud.
