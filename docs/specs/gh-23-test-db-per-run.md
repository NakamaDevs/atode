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

```gherkin
Scenario: GH23-AC1 Create one database per server test run
  Given mise run dart:test selects packages/atode_server
  When the runner prepares the tests
  Then it creates a new empty atode_test_<pid>_<hex> database in atode-postgres
  And <pid> is the runner's process ID and <hex> is 8 random hexadecimal characters
```

Proof: script test.

```gherkin
Scenario: GH23-AC2 Limit the override to server tests
  Given the runner created a run database
  When it starts dart test for the server
  Then only that member gets SERVERPOD_DATABASE_NAME set to the run database
  And Serverpod and its migrations use that name instead of atode_test
```

Proof: script test.

```gherkin
Scenario: GH23-AC3 Drop both databases when the run ends
  Given the server tests have a run database and a GH23-AC5 migration database
  When the tests pass, fail, time out or the runner receives a signal
  Then the runner drops both databases
```

Proof: script test.

```gherkin
Scenario: GH23-AC4 Clean up interrupted runs
  Given a process ended and left atode_test_<pid>_<hex> or atode_test_<pid>_<hex>_migration
  When mise run dart:test starts the server tests
  Then it drops those stale databases first
  And databases for live processes and all other names stay untouched
```

Proof: script test.

```gherkin
Scenario: GH23-AC5 Separate migration tests
  Given test/integration/migration_test.dart needs its own database
  When the test creates or drops it through the postgres maintenance database
  Then the name is <SERVERPOD_DATABASE_NAME>_migration when SERVERPOD_DATABASE_NAME is set
  And otherwise the name is atode_test_migration
```

Proof: script test that reads the Dart file, and the
server tests in `verify`.

```gherkin
Scenario: GH23-AC6 Keep the standalone default
  Given I work in packages/atode_server without the runner
  When I run dart test
  Then the tests use atode_test from config/test.yaml
```

Proof: `config/test.yaml` keeps `name: atode_test`.

## Acceptance

```gherkin
Scenario: GH23-AC7 Verify independent checkouts concurrently
  Given two checkouts contain this change
  When I run mise run verify in both at once without a lock
  Then both runs pass
```

Proof: local run, recorded on #23.
