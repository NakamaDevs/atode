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

**REL-AC1.** Given `releases.toml`, then it lists each component with its
directory, its version files, its tag prefix, its watched paths, its release
title, and an optional build task with asset globs. `chrome-extension` has
version files `apps/chrome_extension/pubspec.yaml` and
`apps/chrome_extension/web/manifest.json`, build task `extension:zip`, and
asset `build/atode-chrome-extension-*.zip`. `server` has version file
`packages/atode_server/pubspec.yaml` and no build asset. The watched paths of
each component include the directory of each workspace package in its
`pubspec.yaml` `dependencies`. Proof: script test.

**REL-AC2.** Given a component, then `<directory>/CHANGELOG.md` exists in the
Keep a Changelog 1.1.0 format: a `## [Unreleased]` section, then one
`## [<version>] - <YYYY-MM-DD>` section for each release, newest first. Each
past release has its section: chrome-extension 0.1.0, 0.2.0, and 0.3.0, and
server 0.1.0 and 0.2.0. Each section date is the date of its GitHub release. Proof:
script test.

**REL-AC3.** Given a component whose watched paths changed since its last
release tag (the diff ignores `CHANGELOG.md` files), when `mise run verify`
runs `release:check`, then the check fails and names the component when its
`Unreleased` section has no entry. An entry is a line that starts with `- `.
A component with no release tag yet needs an entry when it has any file. A
component with no change since its tag passes with an empty `Unreleased`.
When the newest version section in the changelog has no local tag, the check
fails and says to run `git fetch --tags`, so it does not diff against an older
tag. Proof: script tests on temporary Git repositories.

**REL-AC4.** Given a changelog, when it has no `## [Unreleased]` section
first, a `##` heading of another form, a version section with no date, a
version section that is not newest first, the same version twice, or a line in
a section that is not an entry (a `- ` line, its indented continuation, a
blank line, or a `### Added`, `### Changed`, `### Deprecated`,
`### Removed`, `### Fixed`, or `### Security` subsection), then
`release:check` fails. The release keeps each entry in its subsection. Proof:
script test.

## Evidence

**REL-AC5.** Given `evidence/<tag>/`, then it is a flat directory: no
subdirectories. It holds `NOTES.md` and at least one other file. No file is
larger than 10 MiB, and the directory is at most 25 MiB. No file under
`evidence/` is ignored by `.gitignore`, so what the check reads is what Git
commits. Evidence zips are not ignored. Proof: script test.

**REL-AC6.** Given any file under `evidence/`, when `release:check` scans it,
then the check fails when the file holds:

- an Atode API token (`atode_` and 43 base64url characters);
- a 64-character hex string, unless the same line says `sha256` or `SHA-256`
  or the line has the `sha256sum` form `<hex>  <file>` (the M7 token is 64 hex
  characters);
- an `Authorization:` header, or `Bearer` followed by a value of 8 or more
  characters with at least one digit, unless the value is `<redacted>`. The
  digit rule lets prose such as "bearer authentication" pass, so a token with
  no digit after a bare `Bearer` is not caught;
- a `Cookie:` or `Set-Cookie:` header with a value, unless the value is
  `<redacted>`;
- a `client_secret` or `githubClientSecret` with a value, unless the value is
  `<redacted>`.

The scan reads text in UTF-8, UTF-16 with a byte order mark, or an 8-bit
encoding, and it reads inside gzip and zip files. It fails closed: any other
binary file fails the check, except an image (`.png`, `.jpg`, `.jpeg`, `.webp`,
`.gif`). It cannot read images. Proof: script tests with fake secrets made at test time.

## The release workflow

**REL-AC7.** Given `.github/workflows/release.yml`, then it starts only on
`workflow_dispatch` with the string inputs `component` and `version`. Its
jobs run on `ubuntu-latest`. The workflow `permissions:` is `contents: read`.
Only the publish job has `contents: write`. Each action is pinned by a full
commit SHA, and each pinned release was published at least 7 days before the
pin. `actionlint` passes. Proof: script test, and `actionlint` in `verify`.

**REL-AC8.** Given a dispatch, when the prepare job runs `release.py prepare`,
then it fails before verify when:

- the dispatch ref is not `main`;
- the component is not in `releases.toml`;
- the version is not `MAJOR.MINOR.PATCH`;
- a version file holds another version;
- the tag exists;
- `Unreleased` has no entry;
- `evidence/<tag>/` is missing or fails REL-AC5 or REL-AC6.

Proof: script tests.

**REL-AC9.** Given the prepare job passed, then the verify job checks out the
same commit, runs `mise run verify` and the component's build task, and
uploads the assets. A missing asset fails the job. Proof: the workflow file
test, and the real release run.

**REL-AC10.** Given verify passed, when the publish job runs
`release.py cut`, then it moves each `Unreleased` entry under
`## [<version>] - <today, UTC>`, leaves an empty `## [Unreleased]`, and writes
the release notes: the version section, then `NOTES.md`, then a list of the
attached files, the commit, and the workflow run URL. Proof: script test.

**REL-AC11.** Given the changelog commit, when the publish job pushes, then it
pushes the commit to `main`. When `main` moved, it fetches `main`, makes the
same move on the new `main` (the released entries leave `Unreleased`, and any
new entry stays) in a merge commit with the new `main` and the changelog
commit as parents, and pushes that. It tries 3 times. A push that fails for
another reason stops at once and shows the Git error. If a released entry is no
longer under `Unreleased` on the new `main`, it fails and publishes nothing.
Then it pushes the tag on the verified commit plus its changelog commit, and
creates the release with the notes, the evidence files except `NOTES.md`, and
the build assets. Proof: script tests on temporary Git repositories, and the
real release run.

**REL-AC12.** Given `ci.yml`, then it starts on `workflow_dispatch` only.
Proof: script test.

## Deployment records

**REL-AC13.** Given `mise run deploy`, when it starts, then before it uploads
anything it checks that GitHub has the commit, and it fails with "push the
commit first" when GitHub does not. It creates a deployment for environment
`production` with the commit SHA as `ref`, task `deploy`, `auto_merge` false,
no required contexts, `production_environment` true, a description with the
release name, and a payload with the release, the image, and the image ID.
Then it sets the status `in_progress`. Proof: script test with a fake `gh`.

**REL-AC14.** Given a deploy with a deployment record, when the install ends,
then the deploy sets the status `success` with environment URL
`https://atode-hdd.exe.xyz` when the install passed, and `failure` when any
later step failed. After an interrupt (INT, TERM, or HUP) it sets `error` and
says the VM state is unknown: ssh has no terminal, so the install on the VM
can go on. Proof: script tests with fake
`gh`, `ssh`, and build steps.

**REL-AC15.** Given `mise run rollback -- <release>`, then it reads
`release.json` of that release on the VM, records a deployment with task
`deploy:rollback` for its commit, points `current` at that release, starts it,
waits until `list` answers like the install does, and sets `success` or
`failure`. It refuses a release that is not on the VM, and the release that is
current. Proof: script tests with fakes.

**REL-AC16.** Given the deployment scripts, then they never put a token in a
command argument, a description, or a payload. `gh` uses its own login.
Proof: script test.

## Docs and proof

**REL-AC17.** Given `docs/deployment.md` and the release steps in `AGENTS.md`
or `README.md`, then they say how to cut a release with
`gh workflow run release.yml --ref main -f component=<c> -f version=<v>`, how
to add evidence, how to add a component, and that deploy and rollback record
deployments. Proof: review.

**REL-AC18.** Given the workflow on `main`, then one real release is cut by
dispatch, and one deploy shows under Deployments with a final status. Proof:
the run URL and the deployment ID in the issue comment.

## Not covered

- Images in the evidence are not scanned. The agent looks at each screenshot
  before it commits it.
- The changelog check does not prove that each commit adds a line (see
  Decisions).
- A rollback does not undo a database migration. `docs/deployment.md`
  explains the restore.
