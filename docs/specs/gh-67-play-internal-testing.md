# GH-67 spec: the Play internal testing track

Issue: [#67](https://github.com/NakamaDevs/atode/issues/67).
Parent spec: [v2-mobile-app.md](v2-mobile-app.md), criterion V2-AC18 (the
Android half). The iOS half is [gh-21-testflight.md](gh-21-testflight.md).

## Facts (checked 2026-12-18)

| Item | Value | Source |
|---|---|---|
| Application ID | `com.nakamadevs.atode`, final (owner, 2026-12-14) | `apps/mobile/android/app/build.gradle.kts` |
| Launcher name | `Atode` | `AndroidManifest.xml`, `android:label` |
| App Store name, for reference | `Atode – Read Later` | [gh-21-testflight.md](gh-21-testflight.md) |
| Play upload tool | Fastlane `supply` (owner's choice, 2026-12-18) | This spec |
| Upload key | PKCS12, alias `upload`, RSA 4096, `CN=Atode, O=NakamaDevs`, SHA-256 `46:36:AB:C9:01:A8:76:AE:91:5D:93:28:A8:C2:1F:8A:88:79:72:5C:7A:B2:53:F5:64:A7:7B:2E:01:83:B8:4A` | [gh-22-mobile-sign-in.md](gh-22-mobile-sign-in.md#configuration). The keystore is only in the 1Password vault `prj_nakamadevs_homelab` |
| Release signing today | The debug key of the build machine | `build.gradle.kts`, `scripts/mobile-build.sh` |
| Release asset today | An APK on the GitHub release. No App Bundle | `releases.toml`, `release.yml` |
| Play upload today | The `play` job of `release.yml` (added 2026-12-28). No upload ran yet | `release.yml` |
| Play internal testing release | None. No evidence folder, release note, or issue comment records one | `evidence/`, #21, #67 |

The repository does not record these. The owner decides them:

- The Play developer account that owns Atode. A personal account and an
  organization account have different verification and testing rules.
- The default language of the store listing.
- Free or paid. Play does not let a free app become paid later.

## Decisions

1. **The upload key comes from the environment.** The release build type
   uses the upload key when `ATODE_ANDROID_KEYSTORE` names a keystore file.
   `ATODE_ANDROID_KEYSTORE_PASSWORD` gives its password. The key alias is
   `upload`, and the key password is the store password (PKCS12). With no
   keystore, the build keeps the debug key, so the APK of the GitHub
   release does not change.
2. **A keystore with no password stops the build.** A half-set signing
   setup must not give a debug-signed build without a message.
3. **`mise run mobile:bundle`** builds `build/mobile/atode-mobile-<version>.aab`.
   It refuses to run with no keystore, because Play refuses a debug-signed
   bundle. It checks that the certificate of the bundle has the recorded
   upload key fingerprint, and it stops if not.
4. **The version code.** `ATODE_ANDROID_BUILD_NUMBER` sets it, so the
   release job can give `GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT`, as
   the TestFlight job does. Play refuses a version code that it already
   has. With no value, the version code comes from the version, as in
   `mobile-build.sh`.
5. **Fastlane uploads (owner's choice, 2026-12-18).** The project lives in
   `fastlane/`, with the lanes of the other apps (#157): a `Gemfile` that
   pins `fastlane` 2.243.0, a `Gemfile.lock`, the `Appfile`, and the
   `Fastfile`. The gems install into `fastlane/vendor/bundle`, which Git
   ignores. Dependencies with a release less than 7 days old are pinned
   to an older release in the `Gemfile`.
6. **Three lanes.** `android bundle` runs `scripts/mobile-bundle.sh`, so
   the upload key check stays in one place. `android validate` builds and
   asks Play to check the upload, with no change in Play. `android internal`
   builds and uploads to the `internal` track. Both Play lanes skip the
   APK, metadata, changelogs, images, and screenshots: the store listing is
   the owner's.
7. **Credentials are placeholders.** `ATODE_PLAY_JSON_KEY_FILE` names the
   service account JSON file. The lanes check only that the file exists,
   and do not read it. The keystore variables of decision 1 sign the
   bundle. The lanes check every variable before the build, and print
   only the names of missing variables, never a value.
8. **The release state.** `ATODE_PLAY_RELEASE_STATUS` is `draft` (the
   default) or `completed`. Play accepts only a draft release while the
   app has never been published. A draft does not reach the testers. The
   owner rolls it out in Play Console, or a later upload uses `completed`.
9. **No Fastlane telemetry.** The `Fastfile` turns off the usage report
   and the update check.
10. **A `play` job in `release.yml` (owner, 2026-12-28).** It runs for each
    `mobile` release, beside `testflight`, after `verify` and `macos`. It
    builds the App Bundle again, because the `verify` job has no secret.
    `publish` waits for it.
11. **A missing secret fails the job.** One line names each missing secret.
    Then `publish` does not run. So **no mobile release is possible until the
    owner adds the three secrets**. The TestFlight upload runs beside this
    job, so TestFlight can get a build of a release that has no tag.
12. **The release status comes from the repository variable**
    `ATODE_PLAY_RELEASE_STATUS`. With no variable, it is `draft`.

## Criteria

```gherkin
Scenario: GH67-AC1 Sign the release build with the upload key from the environment
  Given ATODE_ANDROID_KEYSTORE names a keystore and ATODE_ANDROID_KEYSTORE_PASSWORD gives its password
  When Gradle builds the release build type
  Then it signs with the key alias upload of that keystore
  And with no ATODE_ANDROID_KEYSTORE it signs with the debug key, as before
  And with a keystore but no password it stops and names the missing variable
```

Proof: a release APK build with no keystore, and a build with a keystore
but no password. A build with the real upload key waits for the owner.

```gherkin
Scenario: GH67-AC2 Build a signed App Bundle for Play
  Given ATODE_ANDROID_KEYSTORE and ATODE_ANDROID_KEYSTORE_PASSWORD are set
  When the agent runs mise run mobile:bundle
  Then build/mobile/atode-mobile-<version>.aab exists
  And its version code is ATODE_ANDROID_BUILD_NUMBER, or the one from the version
  And the command stops when the certificate SHA-256 is not the upload key fingerprint
  And the command stops before the build when ATODE_ANDROID_KEYSTORE is not set
```

Proof: script tests with a fake `mise` and a fake `keytool`.

```gherkin
Scenario: GH67-AC3 Check the Play credentials before the build
  Given a Fastlane Play lane runs
  When ATODE_PLAY_JSON_KEY_FILE, ATODE_ANDROID_KEYSTORE, or ATODE_ANDROID_KEYSTORE_PASSWORD is not set, or a file is missing
  Then the lane stops before the build and before any call to Play
  And it names each missing variable and prints no value
  And a release status other than draft or completed stops it in the same way
```

Proof: Ruby tests of `fastlane/lib/atode_play.rb`, and a run of
`android internal` with no credentials.

```gherkin
Scenario: GH67-AC4 Upload the App Bundle to the internal track with Fastlane
  Given the Play app record, the service account, and the upload keystore exist
  When the owner runs mise run mobile:play:internal
  Then Fastlane uploads build/mobile/atode-mobile-<version>.aab for com.nakamadevs.atode to the internal track
  And it uploads no APK, metadata, changelog, image, or screenshot
  And mise run mobile:play:validate makes the same request with validate_only
```

Proof: Ruby tests of the upload options. The upload waits for the owner
items below.

```gherkin
Scenario: GH67-AC5 Upload each mobile release to the Play internal testing track
  Given the owner items below exist as repository secrets
  When the release workflow runs for the mobile component
  Then a play job runs the internal lane, and the publish job waits for it
  And the version code is the run number times 100 plus the attempt
  And a missing secret fails the job with one line that names it
  And no secret is in the repository, the log, or the release notes
```

Proof: `scripts/test_release.py` and `scripts/test_release_credentials.py`.
A debug-signed App Bundle, built on 2026-12-28 with `--build-number 9801`,
has `versionCode` 9801. One release run and a Play Console screenshot wait
for the owner steps.

## Owner steps

1. In Play Console, make the app `com.nakamadevs.atode`, and add the internal
   testing track with its testers.
2. Upload the first App Bundle by hand. Play cannot take the first upload of a
   new app from the API. On the Mac, set `ATODE_ANDROID_KEYSTORE` and
   `ATODE_ANDROID_KEYSTORE_PASSWORD`, and run `mise run mobile:bundle`. Then
   upload `build/mobile/atode-mobile-<version>.aab` to the internal track.
3. In Google Cloud, make a service account with a JSON key, and enable the
   Google Play Android Developer API. In Play Console, Users and permissions,
   invite the service account. Give it only the permission to release Atode
   to testing tracks.
4. In the repository, open Settings, Secrets and variables, Actions. Add:

   | Secret | Value |
   |---|---|
   | `ANDROID_UPLOAD_KEYSTORE_P12` | The output of `base64 -i <upload keystore>` |
   | `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | The password of the upload keystore |
   | `PLAY_SERVICE_ACCOUNT_JSON` | The full text of the JSON key file |

5. When Play accepts a release that is not a draft, add the repository
   variable `ATODE_PLAY_RELEASE_STATUS` with the value `completed`. Before
   that, roll out each draft in Play Console.
6. Delete the key files from the disk.

## What needs the owner

| Item | Needed by | Why an agent cannot do it |
|---|---|---|
| Choose the Play developer account, and make the app record `com.nakamadevs.atode`: name, default language, free or paid, and the declarations | AC4 | Account choice, agreements, and permanent store settings are the owner's |
| Internal testing track and its testers | AC4 | Account settings |
| A service account with release access to the app. Its JSON key file on the owner's Mac for AC4, and as a repository secret for AC5 | AC4, AC5 | Credentials and GitHub settings are the owner's |
| The upload keystore and its password as repository secrets | AC5 | 1Password and GitHub settings are the owner's |
| The Play app signing certificate SHA-256, after the first upload | GH22-AC1, AC4 | Play shows it only after an upload. The server list needs it for passkeys and App Links |

## Risks

- **Play app signing changes the key on the phone.** Play signs the
  installed app with its own key. The server lists `ATODE_ANDROID_APPS`
  and `ATODE_PASSKEY_ORIGINS` must get that fingerprint before testers
  use passkeys or App Links from a Play build.
- **A new personal developer account** must run a closed test before it
  can publish to production. Internal testing does not have that limit.
