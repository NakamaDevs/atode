# GH-6 spec: test platforms and a time limit for Dart tests

Issue: [#6](https://github.com/NakamaDevs/atode/issues/6).
Release: none. No component ships from this change.

`scripts/dart_test_all.py` ran `dart test -p vm,chrome` in every member under
`packages/`. The `-p` flag wins over each `dart_test.yaml`, so the
`platforms: [vm]` line of `packages/atode_server` had no effect. The server
tests stayed out of Chrome only because each test file has `@TestOn('vm')`.

On 2026-12-07 at 23:41, `dart test` in `apps/chrome_extension` ran for more
than 23 minutes with no child process during `mise run verify`. Nothing
stopped it, so `verify` blocked until a person killed it.

This change lets each `dart_test.yaml` pick its platforms, checks the rule for
shared packages, and puts a time limit on each `dart test` run.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. `mise run scripts:test` runs the script tests in
`verify`.

## Platforms

**GH6-AC1.** Given any workspace member, when `mise run dart:test` runs its
tests, then the command is `dart test` with no `-p` flag. The platforms come
from the `dart_test.yaml` of the member. Proof: script test.

**GH6-AC2.** Given a member under `packages/` other than
`packages/atode_server`, when its `dart_test.yaml` is missing, or its
`platforms:` list does not contain both `vm` and `chrome`, then
`mise run dart:test` names the member and fails before any test runs. The
check reads the inline form `platforms: [vm, chrome]` and the block list form.
Proof: script test.

**GH6-AC3.** Given `packages/atode_server`, when its `platforms:` list does
not contain `vm`, then `mise run dart:test` names it and fails. A list without
`chrome` is valid for the server. Proof: script test.

**GH6-AC4.** Given the repository, then every member under `packages/` passes
the checks of GH6-AC2 and GH6-AC3. Proof: script test that reads the real
files.

**GH6-AC5.** Given `AGENTS.md`, then it says that `packages/atode_server` is
the only member of `packages/` that may use `dart:io`, and that its tests run
on the VM only. Proof: script test.

## Time limit

**GH6-AC6.** Given a member whose `dart test` runs longer than the time limit,
when `mise run dart:test` runs, then the script stops that run and every
process it started, prints the member and the limit, records the member as
failed, and continues with the next member. `mise run dart:test` then exits
with a non-zero status. Proof: script test with a command that sleeps.

**GH6-AC7.** Given no environment setting, then the time limit is 600 seconds
for each member. Given `ATODE_DART_TEST_TIMEOUT_SECONDS` set to a positive
number, then that number is the limit. Given any other value, then the script
fails with a message before any test runs. Proof: script test.

## What we know about the 2026-12-07 hang

We could not reproduce it. On 2026-12-08, three runs of `dart test` in
`apps/chrome_extension` passed all 93 tests in 1.3 to 4.9 seconds.

Package `test` stops a single test after 30 seconds by default. That limit
did not apply, so the run was stuck outside a test body. The VM platform of
`test_core` 0.6.21 compiles through a frontend server child process
(`FrontendServerClient.start`), which stays alive until the runner closes the
compiler. No child process means that the run was stuck before the first
compile or after the compiler closed at the end of the run. The cause stays
unknown. GH6-AC6 makes the next hang fail `verify` after 600
seconds, with the member name in the output.
