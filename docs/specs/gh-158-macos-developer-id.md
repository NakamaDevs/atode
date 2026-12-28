# GH-158 spec: sign and notarize the macOS desktop app

Issue: [#158](https://github.com/NakamaDevs/atode/issues/158). The tool is
fastlane: [gh-157-release-tool.md](gh-157-release-tool.md). This spec
replaces the signing part of GH30-AC18 in
[gh-30-desktop-app.md](gh-30-desktop-app.md).

## Decisions

1. **A `notarize` job in `release.yml`.** It runs only for `desktop`, on the
   `xcode-27` image, after `verify` and `macos`. The `macos` job builds the
   `.dmg` with an ad hoc signature and has no secret.
2. **A missing secret fails the job.** One line names each missing secret.
   Then `publish` does not run. So **no desktop release is possible until the
   owner adds the two new secrets**.
3. **Publish takes only the signed `.dmg`.** For `desktop`, it does not
   download the artifact of the `macos` job.
4. **The signing order is from the inside to the outside:** each framework,
   the bundled `atode` binary, then the app. Each signature has the hardened
   runtime and a timestamp. The lane does not sign with `--deep`.
5. **The `atode` binary has one entitlement:**
   `com.apple.security.cs.allow-unsigned-executable-memory`
   (`fastlane/atode-cli.entitlements`). Without it, the hardened runtime
   stops a binary of `dart compile exe` at the start with `SIGKILL (Code
   Signature Invalid)`. `allow-jit` does not help. The app itself has no
   exception.
6. **The App Store Connect key does the notarization.** The three
   `APP_STORE_CONNECT_*` secrets exist. That key has the Admin role, which is
   more than notarization needs. A second key with the Developer role is safer,
   and the owner can add one later.
7. **The keychain is temporary.** The lane makes it with a random password in
   the credentials folder and deletes it at the end. An `always()` step
   deletes the folder, and a keychain that a stopped lane left.
8. **The ticket is on the `.dmg`.** The app in it is notarized too, but it
   has no ticket of its own. A Mac with no network can refuse the first start
   of a copied app.

## Owner steps

1. In the Apple Developer site, make a **Developer ID Application**
   certificate for the team `SZP43QR59Q`. Only the Account Holder can do it.
2. In Keychain Access, export the certificate **with its private key** as a
   `.p12` file with a password. Keep both in 1Password.
3. In the repository, open Settings, Secrets and variables, Actions. Add:

   | Secret | Value |
   |---|---|
   | `APPLE_DEVELOPER_ID_P12` | The output of `base64 -i <file>.p12` |
   | `APPLE_DEVELOPER_ID_P12_PASSWORD` | The password of the `.p12` file |

   `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and
   `APP_STORE_CONNECT_KEY_P8` exist since #21.
4. Delete the `.p12` file from the disk.
5. After the first signed release, open the downloaded `.dmg` on a Mac that
   never had Atode.

## Criteria

```gherkin
Scenario: GH158-AC1 Sign and notarize each desktop release
  Given the release workflow runs for the desktop component
  When the verify job and the macOS job pass
  Then the notarize job signs the app and the .dmg with the Developer ID and the hardened runtime
  And Apple notarizes the .dmg, and the job staples the ticket
```

Proof: `scripts/test_release.py` for the job. The first signed release run is
not done.

```gherkin
Scenario: GH158-AC2 Publish no unsigned app
  Given the notarize job failed or did not finish
  When the workflow ends
  Then there is no tag and no release
  And a desktop release holds only the .dmg of the notarize job
```

Proof: `scripts/test_release.py`.

```gherkin
Scenario: GH158-AC3 Record what Gatekeeper says
  Given a stapled .dmg
  When the lane ends
  Then build/evidence/desktop-gatekeeper-output.txt has the output of stapler validate, of spctl for the .dmg and the app, and the signature of the app
  And the lane fails when one of these commands fails
  And the release has the file as an asset
```

Proof: the first signed release run. Not done.

```gherkin
Scenario: GH158-AC4 Keep the signing credentials off the runner
  Given the notarize job
  When a secret is missing
  Then the job fails with one line that names each missing secret and no value
  And the gems install before a credential is on the disk
  And an always() step deletes the credentials and the keychain
```

Proof: `scripts/test_release_credentials.py` and `scripts/test_release.py`.

```gherkin
Scenario: GH158-AC5 Start the app and the MCP server in the hardened runtime
  Given an app that is signed in the release order with the hardened runtime
  When the app runs --self-check
  Then the bundled atode binary prints its version
  And the self-check ends with OK
```

Proof: a run on 2026-12-28 with the app of `desktop-v0.13.1` and an ad hoc
signature. That test app also had `disable-library-validation`, because ad hoc
signatures have no team, and macOS then refuses the frameworks. With the
Developer ID, all parts have one team. The first signed build must repeat this
check.
