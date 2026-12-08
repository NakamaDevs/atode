# GH-23 spec: one test database for each verify run

Issue: [#23](https://github.com/NakamaDevs/atode/issues/23).
Release: none. No component ships from this change.

Every worktree runs the server tests against the same `atode_test` database
in the local `atode-postgres` container. The tests empty and fill that
database, so two `mise run verify` runs at the same time break each other.
The migration test has the same problem with its fixed database
`atode_migration_test`. Until this change, every agent ran verify under a
shared lock (`lockf /private/tmp/atode-verify.lock`).

This change gives each run of the server tests its own databases, so
parallel runs do not share data.

Each criterion names its proof. A test proves a criterion when its name
starts with the criterion ID. `mise run scripts:test` runs the script tests
in `verify`.

## Run database

**GH23-AC1.** Given `mise run dart:test`, when it runs the tests of
`packages/atode_server`, then it first creates a new, empty database named
`atode_test_<pid>_<hex>` in `atode-postgres`. `<pid>` is the process ID of
the runner, and `<hex>` is 8 random hexadecimal characters. Proof: script
test.

**GH23-AC2.** Given that run database, then the `dart test` process gets
`SERVERPOD_DATABASE_NAME` set to its name, so Serverpod and its migrations
use it instead of `atode_test`. No other member gets the variable. Proof:
script test.

**GH23-AC3.** Given the run of the server tests, when it passes, fails, goes
over the time limit, or the runner gets a signal, then the runner drops the
run database and the migration database of GH23-AC5. Proof: script test.

**GH23-AC4.** Given databases named `atode_test_<pid>_<hex>` or
`atode_test_<pid>_<hex>_migration` whose `<pid>` is not a live process,
when `mise run dart:test` starts the server tests, then it drops them first.
It does not drop a database of a live process, or a database with any other
name. Proof: script test.

**GH23-AC5.** Given `SERVERPOD_DATABASE_NAME`, then
`test/integration/migration_test.dart` uses the database
`<SERVERPOD_DATABASE_NAME>_migration`. Without the variable it uses
`atode_test_migration`. It connects to the `postgres` maintenance database
to create and drop it. Proof: script test that reads the Dart file, and the
server tests in `verify`.

**GH23-AC6.** Given a plain `dart test` in `packages/atode_server`, without
the runner, then the tests still use `atode_test` from `config/test.yaml`.
Proof: `config/test.yaml` keeps `name: atode_test`.

## Acceptance

**GH23-AC7.** Given two checkouts of this change, when `mise run verify`
runs in both at the same time with no lock, then both pass. Proof: local
run, recorded on #23.
