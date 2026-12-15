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

```gherkin
Scenario: GH50-AC1 Build the Apple Silicon CLI archive
  Given the host is an Apple Silicon Mac
  When I run mise run cli:build:macos
  Then build/cli/atode-cli-<version>-macos-arm64.tar.gz contains only the executable atode
  And the task fails unless the binary prints "atode <version>"

Scenario: GH50-AC1 Refuse an unsupported build host
  Given the host is not an Apple Silicon Mac
  When I run mise run cli:build:macos
  Then the task fails with a message and writes nothing
```

Proof: `scripts/test_cli_build.py` with a fake
`dart` and a fake `uname`.

```gherkin
Scenario: GH50-AC2 Expose macOS build metadata
  Given releases.toml names macos_build and macos_assets for cli and mcp
  When release.py prepare runs
  Then it writes the macOS task and archive to the workflow outputs
  And components without these settings get empty values
```

Proof: `scripts/test_release.py`.

```gherkin
Scenario: GH50-AC3 Build macOS assets only on request
  Given the workflow has a prepare job
  When prepare selects a component
  Then the read-only macos job runs on the hosted macOS runner only for a component with a macOS build task
  And it builds and uploads the archive after prepare
  And other jobs stay on ubuntu-latest and actions use full commit SHAs
  And publish needs verify and macos and runs after verify passes and macos succeeds or skips
```

Proof: `scripts/test_release.py` reads the workflow;
`actionlint`.

```gherkin
Scenario: GH50-AC4 Include all release archives in checksums
  Given the assets folder contains Linux and macOS archives and SHA256SUMS
  When release.py sums runs for a component with a macOS build
  Then SHA256SUMS lists each archive once in sha256sum format sorted by name
  And it retains files already listed

Scenario: GH50-AC4 Leave assets without a checksum file alone
  Given the assets folder has no SHA256SUMS
  When release.py sums runs
  Then it changes nothing
```

Proof: unit test that checks the sums with `hashlib`.

```gherkin
Scenario: GH50-AC5 Keep macOS jobs off automatic triggers
  Given the repository has GitHub workflows
  When I inspect their jobs and triggers
  Then only release.yml has a macOS job and it requires workflow_dispatch
  And no pull_request, pull_request_target or push trigger starts a macOS job
```

Proof: `scripts/test_release.py`.

```gherkin
Scenario: GH50-AC6 Check the published macOS binary
  Given the owner downloaded a cli-v release archive on the Mac and verified it against SHA256SUMS
  When I run atode --version
  Then the binary prints the release version and is an arm64 Mach-O file
```

Proof: manual, with the output in the #50 comment. This check
can run only after the release, so its output is not in the release notes.

```gherkin
Scenario: GH50-AC7 Exercise the downloaded CLI
  Given ATODE_E2E_CLI_BINARY names the downloaded binary and the local server has synthetic data
  When the GH-34 E2E runs
  Then atode login --token stores the token in the login Keychain and every check passes
```

Proof: manual run of `e2e/scenarios/gh34_cli_test.dart`, with the output in
the #50 comment.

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
  version of macOS and of the binary. Since #68 the job runs on the
  `xcode-27` image with a pinned Xcode (see `gh-68-xcode-27.md`).
