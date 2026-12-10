# GH-50 spec: the macOS binary of the CLI in the release workflow

Issue: [#50](https://github.com/NakamaDevs/atode/issues/50).
Milestone: `CLI v1`. Releases: `cli-v0.4.1` and `mcp-v0.1.1`.

## Goal

A `cli-v` release has `atode-cli-<version>-macos-arm64.tar.gz`, so a person
with an Apple Silicon Mac installs `atode` without the repository. An
`mcp-v` release ships the same archives, so the next one gets the macOS
archive too. The release check counts `mcp` as changed when the binary
changes, so this issue also cuts `mcp-v0.1.1`. The `atode_mcp` code does
not change.

## Decisions

- **Runner.** The owner decided on #34 (2026-12-09): a self-hosted Mac
  runner for the release workflow only, never for pull requests; if none is
  available, `macos-latest`. No self-hosted Mac runner is registered for
  this repository, so the job runs on `macos-latest`. The repository is
  public, so the hosted runner has no cost. This change registers no runner
  and changes no GitHub setting.
- **Signing.** The binary is not signed with a Developer ID and is not
  notarized. Apple signing needs the owner's Apple account, so it is an
  owner step and not part of this issue. The Dart compiler gives the binary
  an ad hoc signature, which Apple Silicon needs to run a program. The
  release notes and `docs/cli.md` say this, and give the Gatekeeper note.
- **No Intel Mac binary.** `macos-latest` is arm64, and GH-34 leaves macOS
  x64 out.

## Acceptance criteria

**GH50-AC1.** Given an Apple Silicon Mac, when `mise run cli:build:macos`
runs, then it writes `build/cli/atode-cli-<version>-macos-arm64.tar.gz`
with one executable file, `atode`, and no other file. It fails when the
binary does not print `atode <version>`. On another system it fails with a
message and writes nothing. Proof: `scripts/test_cli_build.py` with a fake
`dart` and a fake `uname`.

**GH50-AC2.** Given `releases.toml`, then the `cli` and `mcp` components
name the macOS build task (`macos_build`) and its archive (`macos_assets`),
and `release.py prepare` writes both to the workflow outputs. A component
without them gets empty values. Proof: `scripts/test_release.py`.

**GH50-AC3.** Given the release workflow, then a job `macos` runs on
`macos-latest` only when the component has a macOS build task. It needs
`prepare`, has read permission only, builds the archive, and uploads it.
Every other job stays on `ubuntu-latest`. `publish` needs `verify` and
`macos`, and runs when `macos` passed or was skipped. Each action is pinned
by a full commit SHA. Proof: `scripts/test_release.py` reads the workflow;
`actionlint`.

**GH50-AC4.** Given the Linux archives and the macOS archive in the assets
folder, when `release.py sums` runs, then `SHA256SUMS` has one line for
each archive, in the format of `sha256sum`, sorted by name. A file that
`SHA256SUMS` names already stays in it. With no `SHA256SUMS` in the folder
it changes nothing. The workflow runs it only for a component with a macOS
build. Proof: unit test that
checks the sums with `hashlib`.

**GH50-AC5.** Given the workflows of the repository, then no workflow has a
`pull_request`, `pull_request_target`, or `push` trigger with a macOS job:
the only macOS job is in `release.yml`, which starts by hand
(`workflow_dispatch`). Proof: `scripts/test_release.py`.

**GH50-AC6.** Given the new `cli-v` release, when its macOS archive is
downloaded on the owner's Mac and checked against `SHA256SUMS`, then
`atode --version` prints the release version, and the binary is an arm64
Mach-O file. Proof: manual, with the output in the #50 comment. This check
can run only after the release, so its output is not in the release notes.

**GH50-AC7.** Given the downloaded binary and a local server with synthetic
data, when the GH-34 E2E scenario runs with that binary
(`ATODE_E2E_CLI_BINARY`), then `atode login --token` stores the token in
the login Keychain and every check passes. Proof: manual run of
`e2e/scenarios/gh34_cli_test.dart`, with the output in the #50 comment.

## End outputs

- `scripts/cli-build.sh macos`, the mise task `cli:build:macos`, and the
  `macos` job in `.github/workflows/release.yml`.
- `macos_build` and `macos_assets` in `releases.toml`, and
  `release.py sums`.
- `docs/cli.md` (install on macOS), `docs/releasing.md`, and a changelog
  line for `cli` and for `mcp`.
- `cli-v0.4.1` and `mcp-v0.1.1`, each with the macOS archive.

## Validation plan

1. Tests fail first for the build script, the outputs, the sums, and the
   workflow file.
2. `mise run cli:build:macos` on the owner's Mac.
3. The release run is the first real run of the `macos` job. A failure in
   it publishes nothing, because `publish` needs it.
4. After the release: GH50-AC6 and GH50-AC7 with the downloaded archive.

Not automatic: the Gatekeeper prompt. A file that `gh` or `curl` downloads
has no quarantine flag, so only a download in a browser shows it.

## Risks

- The first run of the `macos` job is the release run itself. No pull
  request or branch run can prove it first, by the owner's rule.
- An unsigned binary: Gatekeeper refuses a copy that a browser downloaded,
  until the person removes the quarantine flag. macOS can also ask for the
  login password when a new build reads a Keychain entry of an older build.
- `macos-latest` moves to a new macOS version over time. The job prints the
  version of macOS and of the binary.
