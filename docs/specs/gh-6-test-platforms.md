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

```gherkin
Scenario: GH6-AC1 Use each member's platform settings
  Given a workspace member has a dart_test.yaml file
  When mise run dart:test runs its tests
  Then the command is dart test without a -p flag
  And the platforms come from that member's dart_test.yaml
```

Proof: script test.

```gherkin
Scenario: GH6-AC2 Check the shared package platforms
  Given a packages/ member other than packages/atode_server lacks dart_test.yaml or omits vm or chrome
  When I run mise run dart:test
  Then it names the member and fails before running tests
  And the check accepts both platforms: [vm, chrome] and a block list
```

Proof: script test.

```gherkin
Scenario: GH6-AC3 Require the VM for the server
  Given packages/atode_server has a platforms: list
  When I run mise run dart:test
  Then a missing vm fails the check and names the server
  And the server can omit chrome
```

Proof: script test.

```gherkin
Scenario: GH6-AC4 Check all package members
  Given the repository has workspace members under packages/
  When the platform checks run
  Then each member passes the applicable GH6-AC2 and GH6-AC3 checks
```

Proof: script test that reads the real
files.

```gherkin
Scenario: GH6-AC5 Document the original server exception
  Given the GH6 package rules apply
  When I read AGENTS.md
  Then it lists packages/atode_server as the only packages/ member allowed to use dart:io
  And it specifies VM-only tests for the server
```

Proof: script test.

## Time limit

```gherkin
Scenario: GH6-AC6 Continue after a timeout
  Given one member's dart test takes longer than the limit
  When mise run dart:test reaches the limit
  Then the script stops the run and every process it started
  And it prints the member and limit, records the failure and continues with the next member
  And the command exits with a non-zero status
```

Proof: script test with a command that sleeps.

```gherkin
Scenario: GH6-AC7 Set the member timeout
  Given the test runner reads ATODE_DART_TEST_TIMEOUT_SECONDS
  When it sets the timeout for each member
  Then an unset variable selects 600 seconds
  And a positive number selects that limit
  And any other value fails with a message before any test runs
```

Proof: script test.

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
