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

**M4-AC1.** Given Docker (OrbStack on macOS), when we run
`mise run server:db:up`, then a Postgres container named `atode-postgres`
listens on `127.0.0.1:54390` with the `atode` and `atode_test` databases, and
the task returns only when Postgres accepts connections. A second run with the
container up changes nothing and succeeds. `mise run server:db:down` stops and
removes the container. The scripts pass ShellCheck. Proof: the scripts, `mise
run lint:shell`, and the `verify` output.

**M4-AC2.** Given `mise run verify`, when it runs, then it starts the
container first and runs the server tests against the real `atode_test`
database. Proof: the `verify` output.

## The `link` table

The `link` table has the `Link` fields from `atode_core`: url, normalized url,
title, savedAt, tags, favorite, readAt, archivedAt, and source. It also has
the Serverpod `id`, which is the server's change sequence for `list`.

**M4-AC3.** Given the applied migrations, when we read the indexes of the
`link` table, then the only unique index besides the primary key is on
`normalizedUrl`. Proof: test.

## `save`

`save` takes a list of links, so one sync push needs few requests. It returns
one result for each link, in the order of the request. A result has the stored
link and `created`, like `SaveResult` in `atode_sync`.

**M4-AC4.** Given an empty table, when we save a link, then the result says it
was created and holds that link, field for field. `list` returns it. Proof:
test.

**M4-AC5.** Given a stored link, when we save a link with the same normalized
url (a different url, title, time, tags, or read state), then the result says
it was not created and holds the stored link. The table still has one row for
that key, and the row is unchanged. Proof: test.

**M4-AC6.** Given one `save` call with two links that have the same normalized
url, when it runs, then the first result says created and the second says not
created, and both hold the first link. An empty list gives an empty result.
Proof: test.

**M4-AC7.** Given a `save` call with more than 100 links, or with a link that
`atode_core` rejects (a url that is not absolute http or https, or an unknown
source), when it runs, then it throws `InvalidSaveRequest` with a message,
and it stores none of the links in that call. Proof: test.

**M4-AC8.** Given an empty table, when two `save` calls of the same normalized
url overlap, then exactly one result says created, and the table has one row.
Overlapping saves of different links store all of them. Proof: test.

## `list`

`list` is the sync feed. It returns links in the order the server stored them,
oldest first, by `id`. The cursor is opaque to clients. It holds the `id` of
the last link in the page. `save` takes a transaction-level advisory lock
before it inserts, so ids commit in order, and a cursor never skips a link
that commits later.

**M4-AC9.** Given stored links, when we call `list` with no cursor and a
limit, then we get at most `limit` links, oldest first, the cursor of the last
one, and `hasMore`, which says whether more links follow. Archived links are
included, because a client needs them to sync. Proof: test.

**M4-AC10.** Given a cursor from an earlier `list`, when we call `list` with
it, then we get only the links stored after that page. With nothing new, we
get no links, the same cursor, and `hasMore` false. Proof: test.

**M4-AC11.** Given a limit below 1 or above 500, or a cursor that `list` did
not make, when we call `list`, then it throws `InvalidListRequest`. A cursor
that is well formed but points past the last id the table has given out (a
forged cursor, or one from a database that was reset) is also refused, so a
client does not take it for "nothing new". Proof: test.

## API token

Multi-tenant auth is a later issue. For now one secret token protects the
whole API. The server reads it from the `atodeApiToken` password, which comes
from `config/passwords.yaml` or from the `SERVERPOD_PASSWORD_atodeApiToken`
environment variable. The client sends it as a bearer token.

**M4-AC12.** Given a server with a token, when a client calls `save` or `list`
with no token or with a wrong token, then the call fails as unauthenticated
and stores nothing. With the right token, the call works. The server compares
tokens in constant time. Proof: test over HTTP with the generated client.

**M4-AC13.** Given a token shorter than 32 characters, or no token, when the
server starts, then it refuses to start and says why. The repository is
public, so `config/passwords.yaml` holds a token for the test run mode only,
and the server refuses that token in every other run mode. The development
run mode has no committed token: set `SERVERPOD_PASSWORD_atodeApiToken`, for
example to the output of `openssl rand -hex 32`. Proof: test.

> Since M8 ([#11](https://github.com/NakamaDevs/atode/issues/11)), this token
> is optional. When it is set, it becomes the token of the owner's "Migrated
> client", and the length and test-token checks above still apply. M8-AC18
> replaces the "no token" part. See [M8](m8-accounts-tokens.md).

The API server listens on every network interface (Serverpod 3.4.13 has no
bind address setting). This is why no committed token may work outside tests.

## Contracts from `atode_sync`

**M4-AC14.** Given `PostgresLinkStore`, the server's `LinkStore` on the `link`
table, when the M2 `linkStoreContract` suite runs against `atode_test`, then
every test passes (M2-AC1 to M2-AC10 and M2-AC13). `save` and `list` use this
store. Proof: test.

**M4-AC15.** Given `ServerpodSyncBackend` in `atode_client` and a running
server, when we `push` links and then `pullAll`, then we get every pushed link
once, and the last cursor. A second `pullAll` from that cursor returns no
links. `push` sends at most 100 links, and at most 256 KiB of encoded links,
in each `save` call (the server refuses a request over 512 KiB). Proof: test over
HTTP against the real server, and a unit test of the batching that runs on the
VM and in Chrome.

`atode_sync_testing` has no shared `SyncBackend` suite yet. M4-AC15 covers the
server backend on its own. A shared suite is a change to
`atode_sync_testing`, outside M4.

## Out of scope

Updates, deletes, and conflicts
([#7](https://github.com/NakamaDevs/atode/issues/7)). Multi-tenant auth, deploys, the
Chainguard image, and Redis. The server runs without Redis.
