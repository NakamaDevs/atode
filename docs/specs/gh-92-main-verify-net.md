# GH-92 spec: a full verify on each push to main

Issue: [#92](https://github.com/NakamaDevs/atode/issues/92). Follows
[#91](https://github.com/NakamaDevs/atode/issues/91).
Release: none. No component ships from this change.

## Why

Agents push to `main` with no pull request. The local `mise run verify`, in
the shared push lock, is the only check of each push. The release workflow
runs verify again, but only for a release. `ci.yml` runs by hand only
(owner decision, 2026-12-07).

#91 measured a local verify that runs only the Dart members that a change
can affect. For the 121 commits on `main` on 2026-12-15, the Dart test time
would be: median 0 s, 90th percentile 135 s, mean 26 s. The full Dart tests
take 242 s. But such a verify does not test the other members. A wrong
dependency list would hide a break until the next release run.

The coordinator decided on 2026-12-15: do that selection only with a
safety net. The net is a full verify in GitHub Actions on each push to
`main`. Nobody waits for it, and it raises an alert when it fails.

## Phases

1. **The net.** This spec, GH92-AC1 to GH92-AC9.
2. **Proof of the net.** GH92-AC10. Until it passes, no local check goes.
3. **The selection.** GH92-AC11 to GH92-AC13. Built only after phase 2.

## Cost

Atode is a public repository, so the standard hosted runners cost nothing.
A verify on `ubuntu-latest` took 7 to 8 minutes in the release runs of
2026-12-15, before the parallel runs of #91. `main` got 137 commits on that
day, in fewer pushes. A push runs the net once, whatever its number of
commits.

## The net

The workflow is a new file, `.github/workflows/main-verify.yml`. `ci.yml`
stays as it is.

```gherkin
Scenario: GH92-AC1 Run a full verify on each push to main
  Given a push reaches main
  When GitHub starts the workflow main-verify.yml
  Then it runs mise run verify on ubuntu-latest
  And it uses the same mise version, tools, and Chrome check as the verify job of release.yml
  And it runs on no other branch and on no pull request
```

Proof: script test of the workflow file.

```gherkin
Scenario: GH92-AC2 Keep the permissions small
  Given the workflow main-verify.yml
  When a script test reads it
  Then the workflow has contents read by default
  And only the alert job has issues write
  And every action is pinned to a full commit SHA
  And the workflow uses no secret
```

Proof: script test of the workflow file.

```gherkin
Scenario: GH92-AC3 Test each push, or a newer tree that contains it
  Given two pushes reach main while a run is in progress
  When GitHub queues the runs
  Then no run in progress is cancelled
  And the newest push replaces a waiting run, and its tree contains the commits of the replaced push
```

Proof: script test of the concurrency group (`cancel-in-progress: false`).

```gherkin
Scenario: GH92-AC4 Nobody waits for the net
  Given an agent pushes to main
  When the push ends
  Then no local command waits for main-verify.yml
  And docs/releasing.md says that the net runs after the push and how its alert looks
```

Proof: script test of docs/releasing.md.

## The alert

```gherkin
Scenario: GH92-AC5 Open one alert issue when the net fails
  Given no open issue has the label main-verify
  When a run of main-verify.yml fails
  Then the alert job opens an issue with the label main-verify
  And the title is "main verify failed"
  And the body names the commit, the run URL, and the failed job
```

Proof: script test of the alert script with a fake gh. The alert test of
GH92-AC10 proves it on GitHub.

```gherkin
Scenario: GH92-AC6 Add to the open alert when the net fails again
  Given an open issue has the label main-verify
  When a run of main-verify.yml fails
  Then the alert job adds a comment with the commit and the run URL
  And it opens no second issue
```

Proof: script test with a fake gh.

```gherkin
Scenario: GH92-AC7 Close the alert when the net passes again
  Given an open issue has the label main-verify
  When a run of main-verify.yml passes
  Then the alert job adds a comment with the commit and the run URL
  And it closes the issue
```

Proof: script test with a fake gh.

```gherkin
Scenario: GH92-AC8 Make the alert visible to the owner
  Given the alert job opens an issue
  When GitHub sends notifications
  Then the issue is assigned to the repository owner, so GitHub notifies the owner
  And the alert job does not add the issue to a project
```

Proof: script test with a fake gh.

The alert job uses the default `GITHUB_TOKEN` with `issues: write` only
(coordinator decision, 2026-12-15). That token cannot add an item to an
organization project: a project item needs a token with project scope. So
the alert issue is not in the Atode project. An agent that sees the alert
can add it with `gh project item-add 5 --owner NakamaDevs --url <issue>`.

```gherkin
Scenario: GH92-AC9 Test the alert without a broken commit
  Given the owner or an agent starts main-verify.yml by hand with alert_test set to true
  When the run starts
  Then the verify job fails at once with a message that says it is an alert test
  And the alert job opens or updates the alert issue, with "alert test" in the text
```

Proof: script test of the workflow file, and one real run in GH92-AC10.

## Proof of the net

```gherkin
Scenario: GH92-AC10 Prove the net before a local check goes
  Given main-verify.yml is on main
  When the proof ends
  Then 5 pushes in a row have a passed run of main-verify.yml
  And one alert test opened the alert issue, and the next passed run closed it
  And the run URLs are in the evidence of #92
```

Proof: the evidence of #92.

## The selection (phase 3, only after GH92-AC10)

GH92-AC10 passed on 2026-12-15 (`evidence/gh92-main-verify-net-2026-12-15/`).

The change is the set of paths in `git diff --no-renames --name-only
origin/main...HEAD`, plus the uncommitted and untracked paths. In the push
command, verify runs after `git rebase origin/main`, so the change is
exactly what the push adds.

A member depends on another member when its `pubspec.yaml` names that
member's package. A member is affected when a changed path is inside its
directory, or is one of its outside inputs, or when it depends on an
affected member.

```gherkin
Scenario: GH92-AC11 Test only the Dart members that a change can affect
  Given the change touches a file inside one member
  When the local verify runs the Dart tests
  Then it runs that member and each member that depends on it, directly or through other members
  And it runs no other member
  And it prints which members it runs and which it skips
```

Proof: script test with a fake workspace.

```gherkin
Scenario: GH92-AC12 Run all members when a shared file changes
  Given the change touches pubspec.yaml, pubspec.lock, a dart_test.yaml, an analysis_options.yaml, mise.toml, mise.lock, or scripts/dart_test_all.py
  When the local verify runs the Dart tests
  Then it runs every member
```

Proof: script test.

```gherkin
Scenario: GH92-AC13 Keep the full run where it counts
  Given ci.yml, release.yml, or main-verify.yml runs verify
  When the Dart tests run
  Then they run every member, because each of these workflows sets ATODE_DART_TEST_ALL to 1
  And CI set to true also runs every member
  And ATODE_DART_TEST_ALL=1 runs every member locally
```

Proof: script test of the three workflow files and the runner.

```gherkin
Scenario: GH92-AC14 Run all members when the change is not known
  Given git fails, or origin/main is not in the checkout
  When the local verify runs the Dart tests
  Then it runs every member and says why
```

Proof: script test with a fake git.

```gherkin
Scenario: GH92-AC15 Count the files a member reads outside its directory
  Given the e2e tests read docs/screenshots/ and README.md
  When the change touches one of these paths
  Then the runner runs e2e
  And a script test fails when a Dart test reads the repository root and its member has no outside inputs listed
```

Proof: script test.

```gherkin
Scenario: GH92-AC16 Change nothing else in verify
  Given the selection is on
  When verify runs
  Then dart:get, dart:format, dart:analyze, and every other verify step still check the whole workspace
  And the Python script tests still run every module
```

Proof: the script test of the verify task list (GH91-AC9) passes without a change.

The Python script tests stay whole. #91 found that choosing them by path
would miss tests that read `README.md`, `AGENTS.md`, and the docs.
