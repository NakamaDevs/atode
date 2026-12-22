# GH-124 spec: show the macOS image age before a release starts

Issue: [#124](https://github.com/NakamaDevs/atode/issues/124). Related:
[gh-68-xcode-27.md](gh-68-xcode-27.md) (the 7-day rule) and
[release-workflow.md](release-workflow.md) (`release:dispatch`).

## Cause

The release of cli 0.9.0 failed on 2026-12-22. `scripts/xcode_check.py`
refused the runner image `20261216.0451.1`, because it was less than 7 days
old. The rule is correct. But `release:dispatch` did not show the problem,
and "Verify and build" ran for 8 minutes beside the refused job.

## Decisions

1. **The dispatch reads the image version first.** For a component with
   `macos_build` in `releases.toml`, `release.py dispatch` finds the current
   image of the `xcode-27` label. When the image is less than 7 days old, the
   command starts no run. It prints the image version and the first UTC date
   when the release can run.
2. **The source is the releases of `actions/runner-images`.** The README of
   that repository maps the label `xcode-27` to the image `xcode-27-arm64`.
   Each image has a release with the tag `xcode-27-arm64/<version>`. A
   pre-release means that the deployment of the image started. A full release
   means that the deployment is complete. So the current image is the newest
   full release. The command reads it with `gh api`.
3. **A newer pre-release gives a warning only.** During a deployment, a job
   can get the old image or the new image. The command names the new image
   when it is less than 7 days old, and continues.
4. **An unknown version does not stop the release.** When the command cannot
   find the version, it says so and continues. The check in the workflow
   still guards the run.
5. **One rule.** `xcode_check.py` holds the limit and the calculation of the
   date. `release.py` imports them.
6. **A small first job in the workflow.** The `xcode` job runs only
   `xcode_check.py` on `xcode-27`, for a component with a macOS build.
   `verify` and `macos` wait for it. When it refuses the image, both jobs are
   skipped, and nothing is published. The `macos` and `testflight` jobs keep
   their own check, because each job can get a different image.
7. **`image` states its condition.** GitHub skips a job when an earlier job in
   its chain was skipped, unless its `if` has a status function. The `xcode`
   job is skipped for the server. So `verify` and `image` use `!cancelled()`
   and name the results that they need.

Options 3, 4, and 5 of the issue are not in this change.

## Limits

- The README says that a deployment usually takes 2 to 3 days. GitHub does
  not give the image version that the next job will get. So the dispatch
  check is an early warning, and the check in the job decides.
- The command reads the newest 100 releases of all images. When none of them
  is a full `xcode-27-arm64` release, the version is unknown.
- The tag has no last part: the tag `20261216.0451` is the `ImageVersion`
  `20261216.0451.1`. The date is the same.
- The first date is for the image that is current now. A newer image can move
  the date.
- The `xcode` job adds one short macOS job to a release with a macOS build.
  `verify` starts only after it.

Checked on 2026-12-22: the tag of the image agreed with the job logs of the
runs on 2026-12-15 (`20261123.0387`), 2026-12-18, and 2026-12-22
(`20261216.0451`).

## Criteria

```gherkin
Scenario: GH124-AC1 Stop the dispatch when the macOS image is too new
  Given a component with a macOS build
  And the current image of the xcode-27 label is less than 7 days old
  When the agent runs mise run release:dispatch
  Then the command starts no run
  And it prints the image version and the first UTC date when the release can run
```

```gherkin
Scenario: GH124-AC4 Continue when the image version is not known
  Given a component with a macOS build
  And the image version cannot be found
  When the agent runs mise run release:dispatch and every other check passes
  Then the command says that the version is not known and starts the run
```

Proof: `scripts/test_release_dispatch.py`, with a fake `gh`.

```gherkin
Scenario: GH124-AC2 A refused image stops the run before Verify and build
  Given a release run of a component with a macOS build
  When the xcode job refuses the image
  Then the verify job and the macos job do not start
  And nothing is published
```

```gherkin
Scenario: GH124-AC5 A component with no macOS build does not need the image
  Given a release run of a component with no macOS build
  When the xcode job is skipped
  Then the verify job runs
  And the image job of the server runs after it
```

Proof: `scripts/test_release.py` reads the workflow; `actionlint`. The next
releases of `cli` and `server` are the first real runs.

```gherkin
Scenario: GH124-AC3 Keep the 7-day rule
  Given an image of 6 days and an image of 7 days
  When scripts/xcode_check.py runs
  Then it refuses the first image and accepts the second image
```

Proof: the tests of GH68-AC4 in `scripts/test_xcode_check.py`, unchanged.
