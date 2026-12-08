# GH-37 spec: one E2E database for each harness

Issue: [#37](https://github.com/NakamaDevs/atode/issues/37).
Release: none. No component ships from this change. The E2E harness is test
code in `e2e/`, which is not a released component.

## Goal

Two agents in two worktrees can run `mise run e2e` at the same time, and both
runs pass. Today `e2e/lib/atode_server_harness.dart` drops and creates one
fixed database, `atode_e2e`, in the shared `atode-postgres` container. It
drops it again at the end. So one run deletes the database of the other run,
and that run's server fails in the middle. E2E is not part of `verify`, so
this does not block a push. It does give a false failure when two agents
validate at the same time.

[GH-23](gh-23-test-db-per-run.md) fixed the same problem for the server tests
in `verify`. This change uses the same approach for the E2E harness.

## Scope and non-goals

In scope:

- The local mode of `AtodeServerHarness` (no `ATODE_E2E_SERVER_URL`). It is
  used by `e2e/scenarios/m5_sync_test.dart`,
  `e2e/scenarios/m8_sign_in_test.dart`, and
  `e2e/acceptance/desktop_session.dart` (`mise run acceptance:desktop:sync`).
- The sweep of databases that dead runs left behind.

Non-goals:

- The deployed mode (`mise run e2e:deployed`). It uses the real database on
  the VM and does not create one.
- The server tests in `verify`. GH-23 covers them.
- A second Postgres container or a container for each worktree. All runs
  keep the one `atode-postgres` container on `127.0.0.1:54390`.
- Aspire ([#35](https://github.com/NakamaDevs/atode/issues/35)). See
  [Relation to Aspire](#relation-to-aspire).

## What is shared today

We read the harness and the scenarios on 2026-12-08:

| Resource | Today | Shared between worktrees? |
|---|---|---|
| Database `atode_e2e` | `static const database = 'atode_e2e'`, `dropdb --force` in `setUp` and `tearDown` | **Yes. This is the defect.** |
| Server port | `ServerSocket.bind(loopbackIPv4, 0)`, then passed in `SERVERPOD_API_SERVER_PORT` | No. A free port for each harness. |
| Test page server, stub GitHub | `HttpServer.bind(loopbackIPv4, 0)` | No. |
| Chrome profile | A new temporary profile for each run | No. |
| Output file | `build/evidence/e2e-output.txt` in the worktree | No. Each worktree has its own `build/`. |
| API token | 32 random bytes for each harness | No. |

The port has a small race: the harness closes the socket and the server
binds the port later. Another process can take the port in that gap. This
spec does not change it. See [Risks](#risks).

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. `e2e/test/` holds the unit tests of the harness. They
run in `verify` through `mise run dart:test`, like
`e2e/test/deployed_server_test.dart` does today.

**GH37-AC1.** Given a local `AtodeServerHarness`, when `setUp` runs, then it
creates a new, empty database named `atode_e2e_<pid>_<hex>`. `<pid>` is the
process ID of the Dart test process (`pid` from `dart:io`). `<hex>` is 8
random hexadecimal characters from `Random.secure()`. Two harnesses in one
process get two different names. Proof: unit test with a fake `docker exec`.

**GH37-AC2.** Given that database, when `start` launches the server, then the
server process gets `SERVERPOD_DATABASE_NAME` set to that name, and to no
other name. Proof: unit test that reads the environment the harness builds.

**GH37-AC3.** Given a local harness, when `tearDown` runs, then it stops the
server and drops its own database, and no other database. Proof: unit test
with a fake `docker exec`.

**GH37-AC4.** Given databases named `atode_e2e_<pid>_<hex>` whose `<pid>` is
not a live process, when a local `setUp` runs, then it drops them first. It
does not drop the database of a live process. It does not drop `atode`,
`atode_test`, a GH-23 run database (`atode_test_<pid>_<hex>`), the old fixed
`atode_e2e`, or any other name. Proof: unit test with a fake process check
and a fake `docker exec`.

**GH37-AC5.** Given a deployed harness (`ATODE_E2E_SERVER_URL` set), then
`setUp` and `tearDown` create and drop no database, as today. Proof: unit
test.

**GH37-AC6.** Given a failure in `docker exec`, then the error names the
command and says to run `mise run server:db:up`, as today. It never prints
the API token. Proof: unit test.

**GH37-AC7.** Given two worktrees of this change, when `mise run e2e` runs in
both at the same time, then both runs pass. After both runs end, no
`atode_e2e_*` database is left in `atode-postgres`. Proof: local run by hand.
The two outputs and a `psql -c '\l'` listing go on #37.

## End outputs

- The changed `e2e/lib/atode_server_harness.dart`.
- New unit tests in `e2e/test/atode_server_harness_test.dart`.
- A line in `e2e/README.md` that says parallel runs are safe and how the
  sweep works.
- Evidence on #37: two E2E outputs with overlapping start times, and the
  database listing after both runs.
- No release and no changelog entry. `e2e/` is not a component. If #15's
  `release:check` asks for one, the entry goes under the server's
  `Unreleased` section, because the E2E checks the server.

## Validation plan

1. **Fail first.** Write `e2e/test/atode_server_harness_test.dart` with
   GH37-AC1 to AC6. They fail on today's harness: the name is fixed and there
   is no sweep.
2. **Make them pass.** Change the harness. Run `mise run verify`.
3. **Full proof.** Run `mise run e2e` in two worktrees at the same time, each
   in its own Rex tab. Start the second run while the first one's M5 checks
   run. Both must pass (GH37-AC7).
4. **Crash proof.** Start a run and kill its `dart test` process with
   `SIGKILL`. Start a new run. It must drop the dead run's database
   (GH37-AC4 by hand, recorded on #37).

Not verified automatically: the parallel run itself (GH37-AC7). It needs two
worktrees and a headed Chrome, so it runs by hand.

## Design notes

### Name and lifetime

- The name is built once for each harness instance, in `setUp`.
  `atode_e2e_<pid>_<hex>` matches the regular expression
  `^atode_e2e_([0-9]+)_[0-9a-f]{8}$`. It is 26 characters or fewer for a
  7-digit pid, well under the Postgres limit of 63 bytes.
- The prefix `atode_e2e_` cannot match the GH-23 pattern
  `atode_test_([0-9]+)_[0-9a-f]{8}(?:_migration)?`, and the GH-23 sweep
  cannot match an E2E name. So the two sweeps never drop each other's
  databases.
- `dart test` runs each test file in an isolate of one process, so every
  harness of one run has the same `<pid>`. The `<hex>` part keeps them apart.

### The sweep

- `setUp` lists the databases with
  `psql --tuples-only --no-align --command "SELECT datname FROM pg_database"`,
  as `scripts/dart_test_all.py` does.
- Dart has no signal 0 in `ProcessSignal`, so `Process.killPid` cannot test
  if a pid is alive. The harness runs `kill -0 <pid>` through `Process.run`
  instead. Exit 0 means alive. A non-zero exit means not alive, except when
  the error output says "Operation not permitted": the process exists, so it
  counts as alive. This matches `pid_alive` in `dart_test_all.py`.
- The check and the drop go through injected functions, so the unit tests
  need no Docker and no real processes.
- The sweep leaves the old fixed `atode_e2e` alone. A run of an older
  checkout can still use it. It is harmless after that, and an owner can drop
  it by hand.

### Why not reuse the Python runner

`scripts/dart_test_all.py` makes one database for each `dart test` run. The
E2E needs one for each harness: M8 starts several servers with their own
state. The harness already owns `setUp` and `tearDown`, so the name belongs
there. A Python wrapper around `scripts/e2e.sh` would also miss
`mise run acceptance:desktop:sync`, which starts the harness from its own
script.

### Signals

The `tearDown` drop does not run when the test process gets `SIGKILL`, or
when `dart test` stops on a second Ctrl-C. The sweep of GH37-AC4 cleans up at
the next run. This is the same trade-off as GH-23.

### Security

No change. The database password is the local container password in
`packages/atode_server/config/passwords.yaml`. The API token stays in memory
and in the server environment, and the redaction in `scripts/e2e.sh` stays.

### Relation to Aspire

Aspire ([#35](gh-35-aspire-dev-stack.md)) does not fix this issue. `verify`
and `mise run e2e` must work without Aspire, so the E2E keeps its own
Postgres access. With `--isolated`, Aspire gives each running AppHost its
own Postgres container and ports. It does not give a database to each test
run. If #35 lands, the developer stack and
the E2E use different databases, and this change still applies.

## Dependencies and order

- Depends on GH-23 (done): the same name pattern, the sweep, and
  `SERVERPOD_DATABASE_NAME` support.
- Independent of #35 and #36.
- No other issue waits for it.

## Risks

- **A reused pid.** A dead run's pid can belong to a new, unrelated process.
  Then the sweep keeps that database until the pid is free again. It is a
  leak, not a data loss, and it is rare.
- **Free-port race.** Two harnesses can pick the same free port in the gap
  between the probe and the server bind. The server then fails to start, and
  the harness reports the server log. This was possible before this change.
  If it shows up in the parallel runs, a follow-up issue can retry `start` on
  a bind error.
- **Disk use.** Each run adds a database for its lifetime. They are small,
  and the sweep removes dead ones.

## Open questions for the owner

1. **Clean up the old `atode_e2e` database?** Options: (a) leave it, and drop
   it by hand once; (b) the sweep drops it too, which can break a run of an
   older checkout that is live. Recommendation: (a).
