# GH-157 spec: one release tool for the desktop, Android, and iOS apps

Issue: [#157](https://github.com/NakamaDevs/atode/issues/157). The channels
have their own specs: [gh-21-testflight.md](gh-21-testflight.md),
[gh-67-play-internal-testing.md](gh-67-play-internal-testing.md),
[gh-158-macos-developer-id.md](gh-158-macos-developer-id.md), and
[gh-159-app-stores.md](gh-159-app-stores.md).

## Decision

**We use fastlane 2.243.0.** It passes the four points of the issue. The
Play lanes of #67 used it already, so the repository keeps one tool. A Dart
tool would copy the Play upload, the App Store upload, and the notarization
wait, and we would maintain them.

Windows (#116) is not in fastlane. Linux needs no store tool.

## The four points (checked 2026-12-28)

| Point | Result | Evidence |
|---|---|---|
| Supply chain | Pass | Ruby and each gem have a pin, a SHA-256, and an age of 7 days or more. OSV knows no advisory for the 103 gems. OSV did report the two old canary releases |
| GitHub-hosted macOS runner | Pass on this Mac, not run on GitHub | The lanes run with Ruby 4.0.10 arm64 and Xcode 27.2, the versions of the `xcode-27` jobs |
| Secrets | Pass, by reading the fastlane source and by a run with no credentials | See "Secrets" |
| Evidence | Pass | `scripts/fastlane.py run` writes `build/evidence/fastlane-<platform>-<lane>-output.txt` |

### Supply chain

- **Ruby.** `fastlane/mise.toml` pins the build revision `4.0.10-2` of
  jdx/ruby (2026-11-27). mise's own `ruby` tool takes the floating release
  `4.0.10`. jdx/ruby replaced its files on 2026-12-28, so that release fails
  the 7-day rule, and a checksum lock of it can break at any time. The
  build provenance of both pinned files passes `gh attestation verify`.
- **Gems.** `fastlane/Gemfile.lock` has a checksum for each gem. The full
  list with dates is in
  [the gem review](../research/2026-12-28-fastlane-gem-review.md).
  `mise run fastlane:review` makes the same check again. Run it on each
  change of the lockfile.
- **Bundler.** `fastlane/.bundle/config` installs into
  `fastlane/vendor/bundle`, keeps the lock frozen, and uses the Bundler of
  the pinned Ruby. By default, Bundler downloads the version that the lock
  names.
- **Code that runs at install.** Eight gems compile a native extension:
  `bigdecimal`, `cgi`, `digest-crc`, `erb`, `io-console`, `json`, `nkf`, and
  `rbs`. Bundler has no allowlist for this. The checksums fix the code that
  runs, and the install step of a job has no secret.
- **Updates.** Dependabot checks `/fastlane` with a cooldown of 7 days.

### Secrets

- A lane reads a file path or a value from the environment. It checks every
  setting before the build, and names each missing one with no value.
- fastlane writes the `.p8` key again to an owner-only temporary file for
  `altool` and `notarytool`, and deletes it in an `ensure` block.
- The macOS lane makes a keychain with a random password in a temporary
  folder, and deletes both in an `ensure` block. An `ensure` block does not
  run after `SIGKILL`. The hosted runner is deleted after the job.
- `scripts/fastlane.py` replaces the key ID, the issuer ID, and the
  passwords with `<redacted>` in the output and in the evidence file.
- The usage report and the update check of fastlane are off.

## Lanes and tasks

All files are in `fastlane/`. The Play files moved there from
`apps/mobile/android`.

| Channel | Lane | mise task | State |
|---|---|---|---|
| iOS TestFlight | none: `scripts/mobile-testflight.sh` | `mobile:testflight` | In `release.yml` since #21 |
| iOS TestFlight | `ios testflight_internal` | `mobile:testflight:fastlane` | Ready. No upload yet |
| iOS, ad hoc signature | `ios rehearse` | `mobile:testflight:rehearse` | Local check |
| Android Play, internal track | `android internal` | `mobile:play:internal` | #67 |
| Android Play, check only | `android validate` | `mobile:play:validate` | #67 |
| iOS App Store, phase 2 | `ios app_store` | none | #159, not wired |
| Android Play, production, phase 2 | `android production_draft` | none | #159, not wired |
| macOS Developer ID | `mac developer_id` | `desktop:notarize` | #158 |
| macOS, ad hoc signature | `mac rehearse` | `desktop:notarize:rehearse` | Local check |

`fastlane:install`, `fastlane:lanes`, and `fastlane:review` are the tasks of
the tool.

**The TestFlight job keeps its script for now.** The script works in each
release. The lane does the same steps and uses the same archive checks, but
it has not uploaded a build. The job changes after one upload through the
lane passes.

## Secret names

| Repository secret | Holds | Used by | State |
|---|---|---|---|
| `APP_STORE_CONNECT_KEY_ID` | Key ID | TestFlight, notarization | Exists |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID | TestFlight, notarization | Exists |
| `APP_STORE_CONNECT_KEY_P8` | The `.p8` text | TestFlight, notarization | Exists |
| `APPLE_DEVELOPER_ID_P12` | The `.p12` as base64 | macOS | Owner, #158 |
| `APPLE_DEVELOPER_ID_P12_PASSWORD` | Its password | macOS | Owner, #158 |
| `ANDROID_UPLOAD_KEYSTORE_P12` | The upload keystore as base64 | Android | Owner, #67 |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | Its password | Android | Owner, #67 |
| `PLAY_SERVICE_ACCOUNT_JSON` | The service account JSON text | Android | Owner, #67 |

## Only the owner

- Make a certificate, a key, a service account, or a store record.
- Set repository secrets and variables.
- Accept store agreements and answer store questions.
- Submit to a public store, and choose when a version goes public.

## Criteria

```gherkin
Scenario: GH157-AC1 Install the tool from pinned and reviewed files
  Given fastlane/mise.toml, fastlane/mise.lock, and fastlane/Gemfile.lock
  When an agent runs mise run fastlane:install
  Then Ruby and each gem have a pinned version and a SHA-256
  And the gems go into fastlane/vendor/bundle, which Git ignores
  And mise run fastlane:review reports each gem that is less than 7 days old, changed, or in an OSV advisory
```

Proof: `scripts/test_fastlane.py` and the gem review.

```gherkin
Scenario: GH157-AC2 Keep credentials out of the repository and the output
  Given a lane that needs credentials
  When a credential is missing
  Then the lane stops before the build and names it
  And no credential value is in the output or in build/evidence
```

Proof: `scripts/test_fastlane.py` runs each credential lane with no
credentials.

```gherkin
Scenario: GH157-AC3 Upload the iOS app to TestFlight with fastlane
  Given the App Store Connect API key
  When the lane ios testflight_internal runs
  Then it archives, checks, and uploads the app for internal testing only
  And it waits until App Store Connect has processed the build
```

Proof: the option tests and `ios rehearse`. An upload waits for a release
run.

```gherkin
Scenario: GH157-AC4 Upload the Android app to Play with fastlane
  Given the Play credentials
  When the lane android internal runs
  Then it uploads the signed App Bundle to the internal track
```

Proof: [gh-67-play-internal-testing.md](gh-67-play-internal-testing.md).

```gherkin
Scenario: GH157-AC5 Sign the macOS app from the inside to the outside
  Given a built Atode.app
  When a macOS lane runs
  Then it signs each framework, then the atode binary, then the app, with the hardened runtime
  And the signed atode binary starts
```

Proof: the Ruby tests, and `mac rehearse` on the app of `desktop-v0.13.1`.

## Not verified

- No lane ran on a GitHub-hosted runner.
- No lane ran with a real credential, so no call to Apple or Google was made.
- The keychain steps of `mac developer_id` did not run.
