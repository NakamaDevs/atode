# Release a component

Spec: [release workflow](specs/release-workflow.md). Issue:
[#15](https://github.com/NakamaDevs/atode/issues/15).

Every release starts from the release workflow on GitHub. Do not run
`gh release create` from your computer.

## Components

`releases.toml` lists what ships. Each component has a `CHANGELOG.md` in its
directory.

| Component | Tag | Version files | Assets the workflow builds |
|---|---|---|---|
| `chrome-extension` | `chrome-extension-v<version>` | `apps/chrome_extension/pubspec.yaml`, `apps/chrome_extension/web/manifest.json` | `atode-chrome-extension-<version>.zip` (unpacked install, keeps the manifest `key`), `atode-chrome-extension-<version>-store.zip` (Chrome Web Store upload, no `key`), `SHA256SUMS` for both (#84). Both ZIPs have the name "Atode" and the default icon. Only a local build is "Atode Dev" (#131) |
| `server` | `server-v<version>` | `packages/atode_server/pubspec.yaml` | none: `mise run deploy` builds the image |
| `cli` | `cli-v<version>` | `packages/atode_cli/pubspec.yaml` | `atode-cli-<version>-linux-x64.tar.gz`, `atode-cli-<version>-linux-arm64.tar.gz`, `atode-cli-<version>-macos-arm64.tar.gz`, `SHA256SUMS` |
| `mcp` | `mcp-v<version>` | `packages/atode_mcp/pubspec.yaml` | the `cli` archives of the same commit: the local MCP server is `atode mcp serve` in the `atode` binary |
| `alfred` | `alfred-v<version>` | `apps/alfred_workflow/workflow.json` (and the same version in `apps/alfred_workflow/info.plist`) | `Atode-<version>.alfredworkflow`, `SHA256SUMS` |
| `web` | `web-v<version>` | `apps/web/pubspec.yaml` | `atode-web-demo-<version>.zip` (the offline demo, for a static site), `SHA256SUMS` (#147). The server image holds the real app, so `mise run deploy` ships it |
| `admin` | `admin-v<version>` | `apps/admin/pubspec.yaml` | none: the server image holds the built app on the admin port, so `mise run deploy` ships it |

A release does not send the Store ZIP of `chrome-extension` to the Chrome
Web Store. That is a second, manual step of the owner. See
[Publish to the Chrome Web Store](#publish-to-the-chrome-web-store).

## Each change: an Unreleased line

When a change touches a component, add a `- ` line under `## [Unreleased]` in
that component's `CHANGELOG.md`, in the same commit. A component "touches"
when its directory changes, or a workspace package that it ships changes (the
`watch` list in `releases.toml`). For example, a change to
`packages/atode_core` needs a line in the extension and the server
changelogs.

`mise run release:check` (part of `verify`) fails when a component changed
since its last tag and `Unreleased` is empty. It counts changes since the tag,
not each commit, so it cannot tell when a second change forgets its line.

Changelog rules: `## [Unreleased]` first, then `## [<version>] - <YYYY-MM-DD>`
sections, newest first. Sections hold only `- ` lines, grouped under the
Keep a Changelog subsections if you like: `### Added`, `### Changed`,
`### Deprecated`, `### Removed`, `### Fixed`, `### Security`. Indent a long
line's continuation by two spaces. The release keeps each line in its
subsection.

## Cut a release

1. Bump the version in every version file, in a commit on `main`. The
   `version_files` of the component in `releases.toml` list them. A Dart
   app or package also has `lib/src/version.dart`. `mise run release:check`
   stops when the files of one component differ (REL-AC23).
2. Run the checks for the component and keep their output. For the extension,
   `mise run e2e` and the desktop acceptance. For the server, deploy first,
   then `mise run smoke` and `mise run e2e:deployed`.
3. Put the evidence in `evidence/<tag>/`, for example
   `evidence/server-v0.2.0/`:
   - `NOTES.md`: the evidence section of the release notes. It usually has the
     criterion table, the known limits, and what was not checked. Start it
     with `## Evidence`.
   - the output files, screenshots, and zips that `NOTES.md` names.

   The folder is flat. A file can be 10 MiB at most, and the folder 25 MiB.
   `release:check` refuses a token, an `Authorization`, bearer, or cookie
   value, a client secret, and a 64-character hex string that is not a
   SHA-256 sum. It reads text, gzip, and zip files, and it refuses any other
binary file except images. It cannot read images, so look at every
screenshot first.
4. Commit the evidence, then integrate:
   `git fetch && git rebase origin/main && mise run verify && git push origin HEAD:main`.
5. Start the release with one command, from a clean worktree on
   `origin/main` (#78):

   ```sh
   mise run release:dispatch server 0.2.0
   ```

   This is the only way to start a release. Do not run
   `gh workflow run release.yml` yourself. The command runs
   `git fetch --tags origin`, then checks:

   - the worktree has no change and no untracked file;
   - HEAD is `origin/main`, with no commit to push and none to pull;
   - every version file on `origin/main` has the requested version;
   - `release.py prepare` passes: the version form, a new tag, an
     `Unreleased` entry, and the evidence folder;
   - `release:check` passes;
   - no other Release run is queued or in progress;
   - for a component with `macos_build`, the current image of the `xcode-27`
     label is at least 7 days old (#124).

   It prints every failure and starts no run when one check fails. A
   failed run sends the owner an email, so fix each problem and run the
   command again. When every check passes, it starts `release.yml` on
   `main`, prints the run URL, and watches the run. Its exit code is the
   result of the run.

   When the macOS image is too new, the command prints the image version and
   the first UTC date when the release can run. The version comes from the
   releases of `actions/runner-images`. If the command cannot find it, the
   command says so and continues, and the run checks the image. During a
   deployment of a new image, a job can get either image. Then the command
   gives a warning, and the run can still stop.

6. Run `git fetch` (or `git fetch --tags`) and rebase. The workflow pushed a
   `chore(release): <component> <version>` commit that moved the
   `Unreleased` lines under the version. `release:check` needs the new tag:
   when it is missing, the check says to run `git fetch --tags`.

7. After a server release, put the version and the digest of the new image in
   `deploy/selfhost/compose.yaml` (#113). Use the digest from the release
   notes. Run `mise run e2e:selfhost`, then push. Self-hosted servers get the
   new version from this file.

## The check after each push

Each push to `main` starts `.github/workflows/main-verify.yml` (GH-92). It
runs the full `mise run verify` on a GitHub-hosted runner. Nobody waits for
it: the local verify in the push lock stays the gate of the push.

When the run fails, it opens an issue with the title `main verify failed`
and the label `main-verify`, assigned to the owner. A second failure adds a
comment to the same issue. The next run that passes closes it. The issue is
not in the project, because the workflow token cannot add a project item.

When you see an open `main verify failed` issue, fix `main` first. To test
the alert path, start the workflow by hand with `alert_test` set to true:
the verify job fails at once, and no verify runs.

## What the workflow does

1. **Prepare** (read only): the dispatch must be on `main`. It checks the
   component, the version form, every version file, that the tag is new, that
   `Unreleased` has an entry, and the evidence folder.
2. **Check the macOS image** (read only): only for a component with
   `macos_build`. This short job runs `scripts/xcode_check.py` on the
   `xcode-27` image. Verify and the macOS build wait for it, so a refused
   image stops the run in seconds (#124).
3. **Verify** (read only): `mise run verify` on the same commit, then the
   component's build task. It uploads the assets.
4. **Build on macOS** (read only): only for a component with `macos_build`
   in `releases.toml` (`cli` and `mcp`). Dart cross-compiles only to Linux,
   so this job compiles the macOS arm64 archive on the `xcode-27` image and
   uploads it. The `testflight` job uses the same image. Both select Xcode
   27.2 with `DEVELOPER_DIR`, and their first step,
   `scripts/xcode_check.py`, stops the job on another Xcode, an SDK older
   than 27, or an image less than 7 days old (#68). Each job checks again,
   because it can get a different image. The macOS build runs beside Verify.
   The owner's rule (#34): a macOS job runs only in this workflow, which
   starts by hand on `main`, and never for a pull request. The `cli` and
   `mcp` binaries are not signed with a Developer ID.
5. **Upload to TestFlight** (read only): only for `mobile`, after Verify
   and the macOS build pass (#21). `mise run mobile:testflight` archives
   the iOS app and uploads it to TestFlight for internal testing only.
   The archive has an ad hoc signature and needs no certificate. Only the
   export uses the App Store Connect API key: it signs with the distribution
   certificate and the profiles in Apple's cloud (signing option A). The job
   checks the App Group, the passkey domain, and the team of the exported app
   before the upload (GH21-AC19, AC20). The job writes the key
   from the `APP_STORE_CONNECT_KEY_P8` secret to a mode 600 file and
   deletes it in its last step. The build number is
   `GITHUB_RUN_NUMBER * 100 + GITHUB_RUN_ATTEMPT`, so each upload has a
   larger number. The job then waits until App Store Connect has processed
   the build, and prints its TestFlight state and its beta groups. Nothing
   submits to App Review.
6. **Upload to Play internal testing** (read only): only for `mobile`, beside
   the TestFlight job (#67). `mise run mobile:play:internal` builds an App
   Bundle with the upload key and uploads it to the internal track. The
   version code is the build number of the TestFlight upload. The release is
   a draft until the repository variable `ATODE_PLAY_RELEASE_STATUS` is
   `completed`.
7. **Sign and notarize the macOS app** (read only): only for `desktop`, after
   Verify and the macOS build pass (#158). `mise run desktop:notarize` signs
   the `.dmg` of the macOS build, notarizes it, and staples it. Publish takes
   only this `.dmg`.
8. **Publish** (`contents: write`): when the component has a macOS build,
   it first writes `SHA256SUMS` again, with one line for every archive. Then
   it moves the `Unreleased` lines under `## [<version>] - <today>`,
   commits that, and pushes it to `main`. When
   `main` moved during the run, it makes the same move on the new `main` and
   keeps any newer `Unreleased` line. Then it pushes the tag on the verified
   commit plus the changelog commit, and creates the release. The notes are
   the changelog lines, then `NOTES.md`, then the file list, the verified
   commit, and the run URL. The assets are the evidence files (not
   `NOTES.md`) and the built files.

A failure in one of these jobs publishes nothing. When the upload passed and a later job failed, re-run
only the failed jobs, so the same build is not uploaded again. If the
push to `main` fails three times, or fails for another reason, the workflow
stops before the tag. Start it again.

When main moved during the run, `main` gets a merge commit with the same
changelog move. Its second parent is the tagged commit, so the tag is in the
history of `main`.

### Store secrets

The `play` and `notarize` jobs stop when a secret is missing, and name it. Only the
owner adds secrets (Settings, Secrets and variables, Actions).

| Component | Secrets | Owner steps |
|---|---|---|
| `mobile`, TestFlight | `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_KEY_P8` | [GH-21](specs/gh-21-testflight.md) |
| `mobile`, Play | `ANDROID_UPLOAD_KEYSTORE_P12`, `ANDROID_UPLOAD_KEYSTORE_PASSWORD`, `PLAY_SERVICE_ACCOUNT_JSON` | [GH-67](specs/gh-67-play-internal-testing.md#owner-steps) |
| `desktop`, macOS | The three above, `APPLE_DEVELOPER_ID_P12`, `APPLE_DEVELOPER_ID_P12_PASSWORD` | [GH-158](specs/gh-158-macos-developer-id.md#owner-steps) |

### When publish fails after the push to main

Then `main` has the version section, but the tag or the release is missing. A
new run fails in prepare ("already has [<version>]"). To recover:

1. Revert the `chore(release)` commit (or the merge commit) on `main` with
   `git revert`, and integrate it. `Unreleased` gets its lines back.
2. If the tag exists without a release, ask the owner to delete it. Deleting a
   tag is not a change an agent makes.
3. Start the workflow again.

## Publish to the Chrome Web Store

Spec: [GH-127](specs/gh-127-store-publish.md). Only the owner starts and
approves this workflow. Before the first run, do the "Owner setup" steps of
the spec. Before that setup, use the
[Chrome Web Store runbook](runbooks/chrome-web-store.md) (#84).

1. Release the extension first. The tag and its Store ZIP must exist.
2. On GitHub, open Actions > "Store publish" > "Run workflow". Keep the
   branch `main`, and fill the inputs:

   | Input | Value |
   |---|---|
   | `tag` | The release tag, for example `chrome-extension-v0.15.0` |
   | `publish_type` | `after-approval` (default): Google publishes the version after the review. `staged`: the approved version waits, and you publish it by hand in 30 days |
   | `cancel_pending_review` | Off (default): the run stops when an older version is in review. On: the run cancels that review first |

3. The `check` job downloads the Store ZIP. It checks the sum, the manifest,
   the version, and the permissions against the tag. It has no credential.
4. Approve the `publish` job in the `chrome-web-store` environment. It
   repeats the checks, uploads the ZIP, and submits it for review.
5. Read the last lines of the job. They show the published version and the
   submitted version. `PENDING_REVIEW` is the usual state.

The run does not wait for the review. Google sends the result by email.

When the job fails:

- **Before "Upload state"**: the Store has no new package. Correct the
  reason, then start the workflow again. With `cancel_pending_review`, the
  old review can be cancelled already.
- **After "Upload state: SUCCEEDED"**: the draft in the dashboard has the new
  package. A new run can fail, because the version is not larger. Look at the
  dashboard, and submit the draft there.
- **"The result of the call is not known"**: look at the dashboard first.

## Add a component

The agent that ships a new component (for example `web` or `admin`) adds, in
one commit:

- its entry in `releases.toml`: `title`, `directory`, `version_files`,
  `tag_prefix` (`<component>-v`), `watch`, and `build` and `assets` when the
  release ships a file (`macos_build` and `macos_assets` for a file that
  only a Mac can build);
- `<directory>/CHANGELOG.md` with `## [Unreleased]` and a first line;
- a row in the table above.

`scripts/test_release.py` checks that `watch` names every workspace package
in the component's pubspec `dependencies`.
