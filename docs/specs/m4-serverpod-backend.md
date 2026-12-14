# M4 spec: Serverpod backend

Issue: [#5](https://github.com/NakamaDevs/atode/issues/5). Plan:
[M4](../plans/2026-12-07-chrome-extension.md#m4-serverpod-backend).

M4 gives the extension a server to sync with in M5. The server stores links in
Postgres, one row for each duplicate key from `atode_core`. It has two
endpoint methods, `save` and `list`, behind a single-user API token.

> Since M11 ([#7](https://github.com/NakamaDevs/atode/issues/7)), `list`
> pages in change order (`changeSeq`), returns a link again after it
> changes, and skips deleted links (tombstones). Old cursors stay valid. See
> [M11](m11-sync-changes.md).

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. Server tests run against a real Postgres in Docker, not
a mock.

## Packages and versions

- `packages/atode_server` is the Serverpod server. It uses `dart:io`, so it is
  not a shared package. Its `dart_test.yaml` sets `platforms: [vm]`, and
  each of its test files has `@TestOn('vm')`, so its tests do not run in
  Chrome (#6).
- `packages/atode_client` is the generated Serverpod client plus
  `ServerpodSyncBackend`. It is pure Dart, and its tests run on the VM and in
  Chrome like the other shared packages.
- Serverpod is pinned to 3.4.13 (2026-08-28). 3.4.14 (2026-12-05) is still
  inside the 7-day supply-chain quarantine. `serverpod_cli` 3.4.13 generates
  the code, and the generated code is committed.

## Postgres for development and tests

One Postgres container serves development and tests. It listens on
`127.0.0.1:54390`, so it does not clash with a default Postgres on 5432 or
with Serverpod's default 8090 to 8093. It has two databases: `atode` for
development and `atode_test` for tests. The passwords are for this local
container only.

```gherkin
Scenario: M4-AC1 Start the test database once
  Given Docker is available, using OrbStack on macOS
  When I run mise run server:db:up
  Then atode-postgres listens on 127.0.0.1:54390 with the atode and atode_test databases
  And the task waits until Postgres accepts connections
  And a second run succeeds without changes

Scenario: M4-AC1 Remove the test container
  Given atode-postgres is running
  When I run mise run server:db:down
  Then the task stops and removes the container
  And the database scripts pass ShellCheck
```

Proof: the scripts, `mise run lint:shell`, and the `verify` output.

```gherkin
Scenario: M4-AC2 Run server tests against Postgres
  Given the repository has server tests
  When I run mise run verify
  Then it starts the container before the tests
  And the tests use the real atode_test database
```

Proof: the `verify` output.

## The `link` table

The `link` table has the `Link` fields from `atode_core`: url, normalized url,
title, savedAt, tags, favorite, readAt, archivedAt, and source. It also has
the Serverpod `id`, which is the server's change sequence for `list`.

```gherkin
Scenario: M4-AC3 Ensure unique normalized URLs
  Given the database migrations have run
  When I inspect the indexes of the link table
  Then normalizedUrl has the only unique index besides the primary key
```

Proof: test.

## `save`

`save` takes a list of links, so one sync push needs few requests. It returns
one result for each link, in the order of the request. A result has the stored
link and `created`, like `SaveResult` in `atode_sync`.

```gherkin
Scenario: M4-AC4 Store a link without changing it
  Given the table is empty
  When I save a link
  Then the result reports creation and contains the link field for field
  And list returns that link
```

Proof: test.

```gherkin
Scenario: M4-AC5 Preserve an existing row
  Given a link is stored
  When I save its normalized URL with a different URL, title, time, tags or read state
  Then the result reports no creation and holds the stored link
  And the table keeps one unchanged row for that key
```

Proof: test.

```gherkin
Scenario: M4-AC6 Keep the first link in a batch
  Given two links have the same normalized URL
  When I send both in one save call
  Then only the first result reports creation
  And both results hold the first link

Scenario: M4-AC6 Accept an empty save
  Given the link list is empty
  When I call save
  Then the result is empty
```

Proof: test.

```gherkin
Scenario: M4-AC7 Reject the entire invalid batch
  Given a batch exceeds 100 links or contains a link that atode_core rejects
  And invalid links include URLs outside absolute http or https and unknown sources
  When I call save
  Then it throws InvalidSaveRequest with a message
  And the call stores no links
```

Proof: test.

```gherkin
Scenario: M4-AC8 Serialize concurrent saves
  Given the table is empty
  When two save calls for the same normalized URL overlap
  Then exactly one result reports creation
  And the table has one row

Scenario: M4-AC8 Keep concurrent saves of different links
  Given the table is empty
  When save calls for different links overlap
  Then the table holds all the links
```

Proof: test.

## `list`

`list` is the sync feed. It returns links in the order the server stored them,
oldest first, by `id`. The cursor is opaque to clients. It holds the `id` of
the last link in the page. `save` takes a transaction-level advisory lock
before it inserts, so ids commit in order, and a cursor never skips a link
that commits later.

```gherkin
Scenario: M4-AC9 Return the first page
  Given the table includes archived and unarchived links
  When I call list with a limit and no cursor
  Then I get at most limit links, oldest first, including archived links
  And the cursor points to the last returned link
  And hasMore indicates whether more links follow
```

Proof: test.

```gherkin
Scenario: M4-AC10 Continue from a cursor
  Given a previous list returned a cursor
  When I call list with that cursor
  Then I get only links stored after that page
  And with no new links I get an empty list, the same cursor and hasMore false
```

Proof: test.

```gherkin
Scenario: M4-AC11 Reject invalid limits and cursors
  Given the limit is below 1 or above 500, or the cursor did not come from list
  When I call list
  Then it throws InvalidListRequest

Scenario: M4-AC11 Reject a cursor beyond the last issued ID
  Given a cursor is well formed but exceeds the last issued ID, as after a database reset
  When I call list with that cursor
  Then it throws InvalidListRequest instead of reporting "nothing new"
```

Proof: test.

## API token

Multi-tenant auth is a later issue. For now one secret token protects the
whole API. The server reads it from the `atodeApiToken` password, which comes
from `config/passwords.yaml` or from the `SERVERPOD_PASSWORD_atodeApiToken`
environment variable. The client sends it as a bearer token.

```gherkin
Scenario: M4-AC12 Authenticate save and list calls
  Given the server has a token
  When a client calls save or list
  Then the server compares tokens in constant time
  And a missing or wrong token fails as unauthenticated and stores nothing
  And the correct token permits the call
```

Proof: test over HTTP with the generated client.

```gherkin
Scenario: M4-AC13 Reject missing or short tokens
  Given the server token is missing or shorter than 32 characters
  When the server starts
  Then it refuses to start and explains why

Scenario: M4-AC13 Restrict the committed token to tests
  Given config/passwords.yaml contains a token for test mode only
  When the server starts in any other mode with that token
  Then it refuses to start
```

Development has no committed token. Set `SERVERPOD_PASSWORD_atodeApiToken`
to a value such as the output of `openssl rand -hex 32`.

Proof: test.

> Since M8 ([#11](https://github.com/NakamaDevs/atode/issues/11)), this token
> is optional. When it is set, it becomes the token of the owner's "Migrated
> client", and the length and test-token checks above still apply. M8-AC18
> replaces the "no token" part. See [M8](m8-accounts-tokens.md).

The API server listens on every network interface (Serverpod 3.4.13 has no
bind address setting). This is why no committed token may work outside tests.

## Contracts from `atode_sync`

```gherkin
Scenario: M4-AC14 Pass the shared store contract on Postgres
  Given save and list use PostgresLinkStore, the server's LinkStore on the link table
  When the M2 linkStoreContract suite runs against atode_test
  Then all tests for M2-AC1 to M2-AC10 and M2-AC13 pass
```

Proof: test.

```gherkin
Scenario: M4-AC15 Sync pages through Serverpod
  Given ServerpodSyncBackend in atode_client connects to a running server
  When I push links and call pullAll
  Then each save carries at most 100 links and at most 256 KiB of encoded links
  And the server rejects requests over 512 KiB
  And I receive each pushed link once and the last cursor
  And another pullAll from that cursor returns no links
```

Proof: test over HTTP against the real server, and a unit test of the
batching that runs on the VM and in Chrome.

`atode_sync_testing` has no shared `SyncBackend` suite yet. M4-AC15 covers the
server backend on its own. A shared suite is a change to
`atode_sync_testing`, outside M4.

## Out of scope

Updates, deletes, and conflicts
([#7](https://github.com/NakamaDevs/atode/issues/7)). Multi-tenant auth, deploys, the
Chainguard image, and Redis. The server runs without Redis.
