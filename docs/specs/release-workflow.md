# Spec: manual release workflow and GitHub deployment records

Issue: [#15](https://github.com/NakamaDevs/atode/issues/15).
Status: done on 2026-12-08. The first release through the workflow is
`server-v0.3.0` (run 48031353408). The first deployment record is 8373299486
(`0.3.0-1c97beeeb674`, final status `success`).

Today an agent cuts a release with `gh release create` from a laptop, and a
deploy to exe.dev leaves no record on GitHub. This spec moves releases into one
manual GitHub Actions workflow, gives each component a changelog, and makes
`mise run deploy` and `mise run rollback` record GitHub deployments.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. The Python tests are under `scripts/`, so
`mise run verify` runs them.

## Decisions

These answer the questions in the issue.

- **Components and tags.** `releases.toml` at the repository root lists the
  components. The tags stay `chrome-extension-v<version>` and
  `server-v<version>`. A new component uses `<component>-v<version>`, for
  example `web-v0.1.0` and `admin-v0.1.0`. The agent that adds web or admin
  adds its entry to `releases.toml` and its `CHANGELOG.md`.
- **Tag CI moves into the release workflow.** `ci.yml` no longer starts on a
  tag push. A tag that the workflow token pushes does not start other
  workflows, so the tag trigger would never run. The release workflow runs
  `mise run verify` and the component build itself. `ci.yml` keeps
  `workflow_dispatch` for a CI run by hand.
- **Evidence is committed.** The agent commits the evidence for a release to
  `evidence/<tag>/` before it starts the workflow. The workflow attaches those
  files. The workflow has no secrets, so it cannot make deployed evidence
  itself. A secret scan in `verify` and in the workflow refuses evidence that
  holds a token, a client secret, or a cookie.
- **The workflow moves `Unreleased`.** The workflow, not the agent, moves the
  `Unreleased` entries under the new version and pushes that change to `main`.
  The tag points at the verified commit plus that changelog change. If `main`
  moved during the run, the workflow makes the same change on the new `main`
  in a merge commit whose second parent is the tagged commit. No other commit
  goes under the tag, and `main` holds the tagged commit, so a plain
  `git fetch` gets the tag.
- **Watched paths.** A component's changelog check watches its own directory
  and the workspace packages that it ships at runtime (its `dependencies` in
  `pubspec.yaml`, not `dev_dependencies`). The server also watches `deploy/`.
  A change to `packages/atode_core` therefore needs an entry in the extension
  and the server changelogs.
- **The check counts changes since the last tag.** It does not check that each
  commit adds a line. When `Unreleased` already has an entry, a later change
  passes without a new line. A check per commit needs the push range, which
  `verify` does not have in every place it runs.
- **Deployment records.** `mise run deploy` and `mise run rollback` call the
  GitHub Deployments API with `gh api`. The first deployment to `production`
  creates that environment on GitHub. The workflow and the scripts change no
  repository setting, ruleset, or environment rule.

## Changelogs

```gherkin
Scenario: REL-AC1 Describe each releasable component
  Given the repository has releases.toml
  When I inspect each component
  Then it lists its directory, version files, tag prefix, watched paths and release title
  And it can also name a build task with asset globs
  And watched paths include every workspace package directory named in pubspec.yaml dependencies

Scenario: REL-AC1 Register the original extension and server releases
  Given releases.toml includes chrome-extension and server
  When I read their release settings
  Then chrome-extension uses apps/chrome_extension/pubspec.yaml
  And it also uses apps/chrome_extension/web/manifest.json
  And extension:zip produces build/atode-chrome-extension-*.zip
  And server uses packages/atode_server/pubspec.yaml and has no build asset
```

Proof: script test.

```gherkin
Scenario: REL-AC2 Keep dated changelogs
  Given a component has published releases
  When I open <directory>/CHANGELOG.md
  Then it follows Keep a Changelog 1.1.0 and starts with ## [Unreleased] after the introduction
  And each release has a ## [<version>] - <YYYY-MM-DD> heading with its GitHub release date
  And the newest release comes first
  And history includes chrome-extension 0.1.0, 0.2.0 and 0.3.0 and server 0.1.0 and 0.2.0
```

Proof: script test.

```gherkin
Scenario: REL-AC3 Require entries for changed components
  Given a watched path changed since the last tag, excluding CHANGELOG.md files
  When mise run verify runs release:check
  Then it fails and names the component if Unreleased has no line starting with "- "
  And a component without a tag needs an entry as soon as it has a file
  And a component unchanged since its tag passes with an empty Unreleased

Scenario: REL-AC3 Avoid comparing against an outdated tag
  Given the newest changelog version has no local tag
  When release:check runs
  Then it fails with instructions to run git fetch --tags instead of comparing against an older tag
```

Proof: script tests on temporary Git repositories.

```gherkin
Scenario: REL-AC4 Enforce changelog structure
  Given the first section is not ## [Unreleased] or a ## heading is invalid
  When release:check runs
  Then it fails the changelog

Scenario: REL-AC4 Require unique dated releases in descending order
  Given a version lacks a date, occurs twice or appears out of newest-first order
  When release:check runs
  Then it fails the changelog

Scenario: REL-AC4 Preserve valid entry groups
  Given a changelog has entries under version sections
  When release:check validates the section bodies
  Then it accepts "- " lines, indented continuations, blank lines and the allowed subsections
  And it allows ### Added, ### Changed, ### Deprecated, ### Removed, ### Fixed and ### Security
  And it rejects other lines and the release keeps each entry in its subsection
```

Proof: script test.

## Evidence

```gherkin
Scenario: REL-AC5 Check release evidence layout
  Given evidence/<tag>/ contains release evidence
  When the evidence check runs
  Then the directory must be flat and contain NOTES.md and at least one other file
  And each file must be at most 10 MiB and the total at most 25 MiB
  And .gitignore must allow every file under evidence/ including zip files
```

Proof: script test.

```gherkin
Scenario: REL-AC6 Detect token values in release evidence
  Given a file in evidence/ contains one of the following token formats
    | Kind  | Format                                     |
    | Atode | atode_ followed by 43 base64url characters |
    | M7    | 64 hexadecimal characters                  |
  When release:check scans the file
  Then it rejects the Atode API token or M7 token
  And the hex rule permits lines with sha256 or SHA-256
  And it also permits sha256sum lines of the form "<hex>  <file>"

Scenario: REL-AC6 Detect credentials in evidence
  Given an evidence file has a value for one of these fields
    | Field              |
    | Authorization:     |
    | Cookie:            |
    | Set-Cookie:        |
    | client_secret      |
    | githubClientSecret |
  When release:check scans the evidence
  Then it rejects unredacted credentials and permits <redacted>

Scenario: REL-AC6 Detect a bearer value in text
  Given the word Bearer precedes a value of at least 8 characters containing a digit
  When release:check scans the evidence
  Then it rejects the value

Scenario: REL-AC6 Inspect text and compressed evidence
  Given the evidence includes text or archives
  When release:check scans the files
  Then it reads UTF-8, UTF-16 with a byte order mark and 8-bit text
  And it reads inside gzip and zip files
  And it rejects other binary files except .png, .jpg, .jpeg, .webp and .gif images
```

The scan cannot read images. The digit rule allows prose such as "bearer
authentication". It misses a bare `Bearer` token without digits.

Proof: script tests with fake secrets made at test time.

## The release workflow

```gherkin
Scenario: REL-AC7 Limit release workflow access
  Given the repository contains .github/workflows/release.yml
  When I inspect and lint the original workflow
  Then only workflow_dispatch with component and version string inputs starts it
  And jobs run on ubuntu-latest with workflow permissions: contents: read
  And only publish has contents: write
  And each action uses a full commit SHA for a release at least 7 days old when pinned
  And actionlint passes
```

Proof: script test, and `actionlint` in `verify`.

```gherkin
Scenario: REL-AC8 Stop invalid releases before verification
  Given a release dispatch specifies a ref, component and version
  When prepare runs release.py prepare
  Then it fails before verify for a ref other than main or a component absent from releases.toml
  And it rejects versions outside MAJOR.MINOR.PATCH, mismatched version files and existing tags
  And it rejects an empty Unreleased section
  And it rejects missing evidence/<tag>/ or a failure of REL-AC5 or REL-AC6
```

Proof: script tests.

```gherkin
Scenario: REL-AC9 Verify the prepared commit
  Given prepare passed
  When the verify job runs
  Then it checks out the same commit, runs mise run verify and builds the component
  And it uploads the build assets and fails if an asset is missing
```

Proof: the workflow file test, and the real release run.

```gherkin
Scenario: REL-AC10 Write release notes from verified entries
  Given verify passed
  When publish runs release.py cut
  Then it moves all Unreleased entries to ## [<version>] - <today, UTC>
  And it leaves an empty ## [Unreleased]
  And the notes start with that version section and NOTES.md
  And the attachment list, commit and workflow run URL follow
```

Proof: script test.

```gherkin
Scenario: REL-AC11 Publish the verified commit and changelog
  Given the release has a changelog commit
  When publish pushes the commit to main
  Then it tags the verified commit plus its changelog commit
  And it publishes the notes, evidence except NOTES.md and build assets

Scenario: REL-AC11 Preserve concurrent changelog edits
  Given main advanced before the push
  When publish fetches main and repeats the entry move
  Then a merge commit has the new main and changelog commit as parents
  And released entries leave Unreleased and new entries stay
  And publish retries the push up to 3 times
  And a missing released entry on the new main stops publication

Scenario: REL-AC11 Report a push failure
  Given the push failed for a reason other than main advancing
  When publish handles the error
  Then it stops immediately and shows the Git error
```

Proof: script tests on temporary Git repositories, and the
real release run.

```gherkin
Scenario: REL-AC12 Keep CI manual
  Given the repository has ci.yml
  When I inspect its triggers
  Then only workflow_dispatch starts it
```

Proof: script test.

## Deployment records

```gherkin
Scenario: REL-AC13 Check the deployment commit before uploading
  Given GitHub lacks the commit
  When I run mise run deploy
  Then it fails with "push the commit first" before uploading anything

Scenario: REL-AC13 Record a production deployment
  Given GitHub has the commit
  When mise run deploy starts
  Then it creates a production deployment with the commit SHA as ref and task deploy
  And auto_merge is false, required contexts are empty and production_environment is true
  And the description includes the release name and the payload includes release, image and image ID
  And the status becomes in_progress
```

Proof: script test with a fake `gh`.

```gherkin
Scenario: REL-AC14 Report deployment completion
  Given the deployment has a record
  When the install ends
  Then a successful install sets success with environment URL https://atode-hdd.exe.xyz
  And a failure after record creation sets failure

Scenario: REL-AC14 Report an interrupted deployment
  Given the deployment has a record
  When the script receives INT, TERM or HUP
  Then it sets error and reports the VM state as unknown
```

The ssh connection has no terminal. The install can continue on the VM.

Proof: script tests with fake `gh`, `ssh`, and build steps.

```gherkin
Scenario: REL-AC15 Restore an installed release
  Given the VM has a release other than the current one
  When I run mise run rollback -- <release>
  Then it reads release.json on the VM and records deploy:rollback for that commit
  And it points current to that release, starts it and waits for list as during installation
  And it sets success or failure

Scenario: REL-AC15 Reject an invalid rollback target
  Given the release is current or absent from the VM
  When I request a rollback to it
  Then the script refuses
```

Proof: script tests with fakes.

```gherkin
Scenario: REL-AC16 Keep credentials out of deployments
  Given deployment scripts use gh
  When the scripts record a deployment
  Then gh uses its own login
  And no token appears in a command argument, description or payload
```

Proof: script test.

## Docs and proof

```gherkin
Scenario: REL-AC17 Document the release process
  Given docs/deployment.md and release instructions in AGENTS.md or README.md are available
  When I read the release steps
  Then they explain how to add evidence and a component
  And they show gh workflow run release.yml --ref main -f component=<c> -f version=<v>
  And they explain that deploy and rollback record deployments
```

Proof: review.

```gherkin
Scenario: REL-AC18 Verify the release and deployment records
  Given the release workflow is on main
  When the owner dispatches a real release and runs a deployment
  Then GitHub publishes the release and shows the deployment under Deployments with a final status
```

Proof: the run URL and the deployment ID in the issue comment.

## Dispatch with local checks (#78)

On 2026-12-14, 4 of 12 release runs failed after dispatch. Each failure had a
cause that a local check finds: a bump that was not on `main`, a missing
`Unreleased` line, a check that `verify` did not run. Each failed run sends
the owner an email. `mise run release:dispatch <component> <version>` is now
the only way to start a release. It checks first, and starts the run only
when every check passes.

Decisions:

1. The command runs `git fetch --tags origin` first, so it compares with the
   real `origin/main` and knows every tag.
2. The worktree must be clean, untracked files included. An evidence file
   that is not committed passes a local check but is missing in the run.
3. `prepare` and `release:check` run only when HEAD is `origin/main`. On
   another commit they would check the wrong files.
4. The version check reads the version files from `origin/main` with
   `git show`, so its message gives the version that the run would see.
5. Any Release run that is not `completed` blocks the dispatch. GitHub
   queues a second run, but its base can change under it.
6. After the dispatch, the command finds the new run by its commit and by
   the runs that existed before, prints its URL, and watches it with
   `gh run watch --exit-status`. Its exit code is the result of the run.
7. Every check runs, and the command prints every failure, so one attempt
   shows all the work to do.

```gherkin
Scenario: REL-AC19 Refuse a dispatch from a commit that is not origin/main
  Given a worktree with a commit that is not on origin/main, or a change that is not committed
  When the agent runs mise run release:dispatch with a component and a version
  Then the command names each problem and starts no run
```

Proof: script tests.

```gherkin
Scenario: REL-AC20 Refuse a version, a changelog, or evidence that the run refuses
  Given HEAD is origin/main
  When the version files on origin/main have another version, prepare fails, or release:check fails
  Then the command prints each failure of these checks and starts no run
  And a missing evidence folder is one of these failures
```

Proof: script tests.

```gherkin
Scenario: REL-AC21 Refuse a dispatch while another Release run is not complete
  Given a Release run is queued or in progress
  When the agent runs mise run release:dispatch
  Then the command names that run and starts no run
```

Proof: script tests.

```gherkin
Scenario: REL-AC22 Dispatch, print the run, and wait for its result
  Given every check passes
  When the agent runs mise run release:dispatch with a component and a version
  Then the command starts release.yml on main with that component and version
  And it prints the URL of the new run
  And it exits with the result of the run
```

Proof: script tests, and the next releases.

On 2026-12-15 the run of mobile 0.7.2 failed in its tests. The bump
changed `apps/mobile/pubspec.yaml`, but `apps/mobile/lib/src/version.dart`
still said `0.7.1`, and the app test GH77-AC27 compares the two. A Dart
version constant is now a version file, and `release:check` compares the
version files of each component, so the pre-push verify stops such a bump.

```gherkin
Scenario: REL-AC23 Keep every version file of a component at one version
  Given a component has more than one version file, such as pubspec.yaml and lib/src/version.dart
  When release:check runs, or release:dispatch runs its checks
  Then it names each file whose version is not the version of the first file
  And a Dart file gives its version in one line: const <name> = '<version>';
  And every component with lib/src/version.dart lists that file in releases.toml
```

Proof: script tests.

## Not covered

- Two agents that run `release:dispatch` in the same seconds can both pass
  the open-run check. The `release` concurrency group then queues the second
  run, and a command can watch the run of the other agent. The workflow has
  no `run-name` that would tell the runs apart.
- Images in the evidence are not scanned. The agent looks at each screenshot
  before it commits it.
- The changelog check does not prove that each commit adds a line (see
  Decisions).
- A rollback does not undo a database migration. `docs/deployment.md`
  explains the restore.
