# GH-91 spec: a Dart test run that stops printing

Issue: [#91](https://github.com/NakamaDevs/atode/issues/91).
Release: none. No component ships from this change.

On 2026-12-15, two `mise run verify` runs stopped in the `e2e` Dart tests
at the 600-second limit of `scripts/dart_test_all.py`. `dart test` printed
no line in those 600 seconds. Run alone, the same tests pass in 1 to 2
seconds. Each hang held the shared push lock
(`/private/tmp/atode-verify.lock`) for 10 minutes, so every push in the
queue waited.

## What was tested

Five runs tried to make the hang occur again. None hung.

| Run | Result |
|---|---|
| The Dart tests of verify, one worktree | 261 s, no hang |
| `dart test` in `e2e`, 20 times | 3 s each, no hang |
| The Dart tests of verify, two worktrees at the same time | 256 s each, no hang |
| All the steps of verify, in a new worktree, so the Flutter apps resolve their packages | 544 s, no hang |
| The Dart tests after a change to a member `pubspec.yaml` and `dart pub get` | 236 s, no hang |

These are not the cause:

- A build hook lock. Only `packages/atode_server` needs build hooks
  (`relic_native`, `sqlite3`, `sqlite3_connection_pool`). They ran once
  and then came from the cache.
- A test that waits for git, Docker, or ssh. The `e2e` unit tests use
  fakes for these.
- A parallel step inside verify. The verify steps run one after another.

The cause is not known. A hung `dart test` that prints nothing gives no
evidence, and the runner stops it without a record.

## The change

1. A member that prints nothing for a stall limit stops early. A hang then
   holds the push lock for 2 minutes, not 10.
2. A run that stops, at the stall limit or at the time limit, leaves a
   record of its processes. The next hang then shows its cause.

The 600-second time limit does not change.

In seven normal runs, the longest time between two lines of one member was
24 seconds (`packages/atode_local`). The stall limit of 120 seconds is five
times that.

Each criterion names its proof. A test proves a criterion when its name
starts with the criterion ID. `mise run scripts:test` runs the script tests
in `verify`.

## Stall limit

```gherkin
Scenario: GH91-AC1 Stop a member that prints nothing
  Given a member runs dart test
  And the stall limit is 120 seconds
  When dart test prints nothing for 120 seconds
  Then the runner stops the process group of that member
  And the member fails with a message that names the member and the stall limit
  And the runner goes on with the next member
```

Proof: script test.

```gherkin
Scenario: GH91-AC2 Set the stall limit
  Given ATODE_DART_TEST_STALL_SECONDS is a positive whole number
  When the runner starts
  Then it uses that number of seconds as the stall limit
  And it refuses a value that is not a positive whole number
  And with no value, the stall limit is 120 seconds
```

Proof: script test.

```gherkin
Scenario: GH91-AC3 Keep the output of a member
  Given a member prints lines and then passes
  When the runner runs it
  Then each line reaches the output of the runner, in order and unchanged
  And the member passes
```

Proof: script test.

```gherkin
Scenario: GH91-AC4 Keep the time limit
  Given a member prints a line each second
  When it runs longer than the time limit
  Then the runner stops it at the time limit, which stays 600 seconds by default
```

Proof: script test.

## Record of a stopped run

```gherkin
Scenario: GH91-AC5 Record the processes of a stopped member
  Given a member stops at the stall limit or at the time limit
  When the runner stops it
  Then before the stop, it writes build/evidence/dart-test-stop-<member>.txt
  And the file lists each process of the group with its pid, parent, run time, state, and command
  And on macOS, the file has a 2-second sample of the call stacks of at most 6 processes, the Dart processes first
  And the runner prints the path of the file
```

Proof: script test. The sample is checked on macOS only.

## Tests that depend on how they start

A trial that ran the Python test modules in parallel failed two tests of
`scripts/test_deploy_records.py` in 2 runs of 2:
`test_rel_ac14_an_interrupt_sets_error_not_failure` and
`test_rel_ac15_an_interrupt_sets_error`. Load is not the cause. The trial
started the modules as a job with `&` in a script. Such a job starts with
SIGINT ignored, and a shell cannot trap a signal that was ignored when it
started. So the INT trap of `deploy.sh` and `rollback.sh` did nothing, and
the deployment got `failure`, not `error`.

A real deploy runs from a terminal, where SIGINT is not ignored. The test
box must start its scripts with the default SIGINT action, so the result
does not depend on how the tests start.

```gherkin
Scenario: GH91-AC6 Test an interrupt the same way in every start
  Given the process that runs the deploy record tests ignores SIGINT
  When the fake ssh sends SIGINT to deploy.sh or rollback.sh
  Then the script still runs its INT trap
  And the deployment gets the status error
```

Proof: script test.

## A faster verify, with the same checks

Measured on 2026-12-15, one verify took 544 seconds. The Python script
tests took 249 seconds and the Dart tests 251 seconds, one after the other.
The server tests take 135 seconds of the Dart time.

The change runs the same tests in parallel. It removes no check.

```gherkin
Scenario: GH91-AC7 Run the Python script test modules in parallel
  Given scripts/ has test modules test_*.py
  When mise run scripts:test runs
  Then each module runs in its own process, at most ATODE_SCRIPTS_TEST_JOBS at a time, 4 by default
  And the output of each module prints whole when the module ends, with its time
  And the run fails when a module fails, and names each failed module
```

Proof: script test.

```gherkin
Scenario: GH91-AC8 Run the server tests beside the other Dart members
  Given the workspace lists packages/atode_server and other members
  When mise run dart:test runs
  Then the server tests run at the same time as the other members
  And the other members run one after another, in the workspace order
  And the output of each member prints whole when the member ends
  And the time limit and the stall limit apply to each member as before
  And a stop of the runner stops the test processes of both lanes
```

Proof: script test.

```gherkin
Scenario: GH91-AC9 Run the script tests and the Dart gates at the same time
  Given mise run verify runs
  When it reaches the tests
  Then it runs scripts:test and the Dart gates at the same time
  And verify fails when either of them fails
  And verify runs every check that it ran before this change
```

Proof: script test of mise.toml, and 5 full verify runs with no failure,
with their times in the evidence of #91.
