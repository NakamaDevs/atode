# Repository agent guide

Start with the local mirror of Kaicho engineering governance. Inspect the linked Linear issue, affected implementation, tests, CI, release path, and risk before editing. Follow research → plan → implement and work through a PR into protected `main`.

Run the narrow changed-stack check, then `mise run verify`. Organization gates use the dependency-free `python scripts/nakama_governance.py` CLI so the same commands run on Windows, macOS, and Linux. Never place credentials in prompts, fixtures, logs, commits, or PR text. Run the staged and history secret scans, keep findings redacted, and revoke suspected leaks before history cleanup. Use the repository review skill on the final diff. Before merge, use `$resolve-pr-review-threads` to classify every unresolved finding, fix valid issues, reply with evidence, resolve addressed threads, verify none remain, and post a PR summary. Route approval through `.github/CODEOWNERS`; only the named lead administrator may bypass the review-only ruleset, and only in `pull_request` mode after all other gates pass.

Use the team and project in `.nakama/repository.toml`, following Kaicho
`governance/organization.md`. New branches use
`<type>/<TEAM>-123-short-description` for people and agents. Documentation
belongs to its owning team; DOC is reserved for future repurposing.

For v2.1, use Kaicho delivery profiles: solo work does not require a PR.
Every delivered commit includes a Linear reference in its body. Record actual
validation and repair missing links without rewriting published history.

## Atode

The rules in this section override the generic text above. Atode has no pull
requests, no PR review threads, and no CODEOWNERS approval step.

- The repository is public. CI runs on GitHub-hosted runners, not on the
  NakamaDevs self-hosted fleet. The owner decided this on 2026-12-07.
- Atode is open source (MIT). Track work in public GitHub issues, not Linear.
  Set the issue to `In Progress` on the project board when you start it
  (see `docs/project-board.md`).
  Put `Refs #123` or `Fixes #123` in the commit body. The Linear team and
  project in `.nakama/` stay only because the governance scripts require them.
- Delivery is `solo`: commit and push to `main`. No pull requests. Ship a
  release of each component as soon as it works.
- Verification is local (owner decision, 2026-12-07): no CI on each push and
  no pull requests. `mise run verify` gates every push through the prek
  `pre-push` hook. `mise run e2e` runs locally before each release. `ci.yml`
  runs only by hand. Don't watch CI after a push.
- Releases (#15): every component in `releases.toml` keeps a `CHANGELOG.md`.
  Each change adds a `- ` line under `## [Unreleased]` for each component it
  touches, and `release:check` in `verify` fails without one. Start every
  release with `mise run release:dispatch <component> <version>` (#78). It
  checks the release locally, then starts and watches the release workflow.
  Never run `gh workflow run release.yml` or `gh release create` yourself.
  Steps: [docs/releasing.md](docs/releasing.md).
- Code review is local at the end of each milestone. Fix the findings in
  commits. Never post review findings to GitHub.
- Every mise task is thin. A task that needs more than one shell command
  points its `run` at a script under `scripts/` (the NakamaDevs/runner-fleet
  pattern). A task may still list other mise tasks, as `verify` and `dart`
  do. `mise run lint:shell` runs ShellCheck on
  every shell script, and `verify` runs it.
- The Entire hooks in `.claude/settings.json` stay as `entire enable` wrote
  them. Entire finds the agent by those inline strings: when they called a
  mise task, `entire status` stopped listing Claude Code (owner decision,
  2026-12-07).
- Work is spec-driven, test-driven, and evidence-driven. See "How we work" in
  `docs/plans/2026-12-07-chrome-extension.md`.
- Never start work without a GitHub issue and a spec for it (owner rule,
  2026-12-21). The spec is `docs/specs/gh-<N>-<slug>.md` and links the issue.
  The issue links the spec. A new request from the owner gets both before
  the first code change. If the request comes during other work, stop and
  write them first.

- Write everything in English: code, comments, folder names, commit messages,
  PRs, Linear issues, and status text.
- Write human-facing updates with the `write-colleague-notes` skill.
- This is a Dart pub workspace monorepo. Shared packages under `packages/` stay
  pure Dart: no `dart:io`, `dart:html`, or Flutter imports. Their
  `dart_test.yaml` lists `platforms: [vm, chrome]`. Apps under `apps/`
  depend on packages, never the reverse.
- `packages/atode_server` and `packages/atode_cli` are the only members of
  `packages/` that may use `dart:io`. The server is the Serverpod server.
  The CLI (#34) is a library that the Alfred workflow and the desktop app
  reuse, so it is not under `apps/`. So their tests run on the VM only.
  `packages/atode_cli/lib/src/sync/` stays pure Dart: it moves to the
  shared package of #17.
  `mise run dart:test` fails when another member of `packages/` has no
  `chrome` in its `dart_test.yaml` (#6). It gives each run of the server
  tests its own database (`atode_test_<pid>_<hex>`), so `mise run verify`
  can run in several worktrees at the same time (#23).
  Locally, `mise run dart:test` runs only the members that the change since
  `origin/main` can affect: each changed member and each member that
  depends on it (#92). A change to a shared file such as `pubspec.lock` or
  `mise.toml` runs every member. CI, the release workflow, and
  `main-verify.yml` run every member, and `ATODE_DART_TEST_ALL=1` does so
  locally. When a Dart test reads a file outside its member, add the path
  to `OUTSIDE_INPUTS` in `scripts/dart_test_all.py`.
