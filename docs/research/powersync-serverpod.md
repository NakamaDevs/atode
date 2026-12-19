# PowerSync with Serverpod

Date: 2026-12-19. Issue: [#108](https://github.com/NakamaDevs/atode/issues/108).
Question: can PowerSync replace the Atode sync, or give its clients a store
that pages from disk?

This note uses primary sources only. No PowerSync service ran here. The
comparison and the decision are in the
[GH-108 spec](../specs/gh-108-large-lists.md).

## Answer

- PowerSync has an **official guide** for Serverpod and a demo repository
  (S1, S2). It is a **pattern, not a package**: no Serverpod module exists in
  the guide. The PowerSync Service reads Postgres through logical
  replication. A Serverpod endpoint makes a JWT. Other Serverpod endpoints,
  which we write, take the writes of the client.
- The client part is strong: SQLite on disk, SQL queries with pages, and
  streams of changes.
- It does not fit Atode now. It needs a new service and new Postgres
  settings on the VM, a new store in each client, and build hooks that the
  single-file CLI cannot use. The client can page from disk without it.

## Findings

| # | Finding | Source | Confidence |
|---|---|---|---|
| 1 | The guide adds the PowerSync Service container, a `createJwt` endpoint, and one endpoint for each create, update, and delete. | S1 | high |
| 2 | The demo repository had its last commit on 2025-11-03. | S2 | high |
| 3 | Postgres needs `wal_level=logical`, a role with `REPLICATION BYPASSRLS LOGIN` and `SELECT`, and a publication named `powersync`. Postgres 11 or later. A change of `wal_level` needs a restart of Postgres. | S1, S3, S4 | high |
| 4 | The service reads each change in the publication. The docs say to name the tables when the data is large. | S1 | high |
| 5 | The service needs its own bucket storage: MongoDB (a replica set) or Postgres. The docs recommend MongoDB for higher scale. | S5 | high |
| 6 | Smallest development setup: one container with 1 vCPU and 512 MiB. Production start point: API 1 vCPU and 2 GiB, replication 2 vCPU and 4 GiB. | S5 | high |
| 7 | License: the service repository and the Dart SDK are Apache-2.0 at the commits below. | S6, S7 | high |
| 8 | Speed for PowerSync Cloud: 2,000 to 4,000 small rows a second from Postgres to the service, and 2,000 to 20,000 operations a second to one client. Good performance is expected up to 1 million rows for each client. | S8 | medium: cloud numbers, not our VM |
| 9 | The Dart SDK 2.6.5 (2026-12-08) uses `sqlite3` and `sqlite_async`, and bundles native code with build hooks. | S7, S9 | high |
| 10 | Web is in beta. It uses `sqlite3.wasm`, a worker, and OPFS on Chrome, Firefox, and Safari. One connection, with no concurrent reads. | S10 | high |
| 11 | A stream is a SQL query with the user of the JWT, for example `WHERE owner = auth.user_id()`. So each user gets only their rows. | S1 | high |
| 12 | Each synced table needs a stable `id`. The guide prefers a UUID. | S1 | high |
| 13 | `dart compile exe` refuses a package that depends on `sqlite3` 3.9.3: "'dart compile' does not support build hooks, use 'dart build' instead." | Local test, Dart 3.14.1 | high |

## First sync of our data (estimate)

From finding 8. Not measured.

| Links | Postgres to the service, one time | Service to one client |
|---|---|---|
| 142,000 | 36 to 71 s | 7 to 71 s |
| 300,000 | 75 to 150 s | 15 to 150 s |

The large `customAttributes` can make the limit of 5 MB a second apply.
300,000 links of 1.6 kB are about 480 MB, so about 100 s.

The current first sync of 150,000 links took 365 s in the debug desktop app.
A part of that time is the wait for the token limit of M9.

## The VM

- The disk had about 17 GB free on 2026-12-15 (the load test note). The VM
  has 4 GB of memory for the server and Postgres.
- The bucket storage is a second copy of the synced rows, with a history of
  operations until a compact job runs. The size for our data is not measured.
- The production start point (6 GiB) is more than the memory of the VM. The
  one-container setup (512 MiB) is possible, but the docs give it for
  development and testing only.
- A logical replication slot keeps WAL while the service is down. The disk
  can fill unless `max_slot_wal_keep_size` has a limit. When the slot is
  lost, the service must copy all the data again.

## Fit with Atode

| Part of Atode | With PowerSync |
|---|---|
| Merge of changes by field clocks (M11) | Stays on the server, behind the upload endpoints. PowerSync does not merge. |
| Change feed, cursor, and tombstones of `atode_sync` | The download side is replaced. A deleted row must leave the stream, or the client must filter tombstones. |
| Key of a link: account and normalized URL | The row needs a client-side `id`. Two offline saves of one URL make two ids, and the upload endpoint must join them. |
| `LinkStore` and bucket files of the desktop app, CLI, and MCP server | Replaced by SQLite. All three must change together, because they share one folder. |
| Device sessions and API tokens | A new endpoint trades them for a short JWT. |
| Chrome extension | Keeps no library, so it needs no change. |
| Self-hosting (#86, "users keep their data, by default and by design") | Each self-hosted server needs the PowerSync Service and its storage too. |
| Mirror (#86) | The mirror is a physical standby. `wal_level=logical` includes what it needs. After a promotion, the service must point to the new main server, and clients can need a full new sync. |

## Not verified

- A run of the PowerSync Service with our schema, its memory, and its
  storage size with 300,000 links.
- PostgreSQL 19 with the service. The docs say only "11 or greater".
- The service against the promoted mirror.

## Sources

Read on 2026-12-19. The documentation was read in its source repository.

| ID | Source | Version |
|---|---|---|
| S1 | [Serverpod + PowerSync](https://docs.powersync.com/integrations/serverpod) | docs `49ff42d` |
| S2 | [powersync-serverpod-demo](https://github.com/powersync-community/powersync-serverpod-demo) | `042e285`, 2025-11-03 |
| S3 | [Source database setup](https://docs.powersync.com/configuration/source-db/setup) | docs `49ff42d` |
| S4 | [PostgreSQL: `wal_level`](https://www.postgresql.org/docs/current/runtime-config-wal.html) | PostgreSQL documentation, current |
| S5 | [Deployment architecture](https://docs.powersync.com/maintenance-ops/self-hosting/deployment-architecture) | docs `49ff42d` |
| S6 | [powersync-service](https://github.com/powersync-ja/powersync-service) | `236d521`, 2026-12-18 |
| S7 | [powersync.dart](https://github.com/powersync-ja/powersync.dart) | `512d840`, 2026-12-14 |
| S8 | [Performance and limits](https://docs.powersync.com/resources/performance-and-limits) | docs `49ff42d` |
| S9 | [powersync on pub.dev](https://pub.dev/packages/powersync) | 2.6.5, 2026-12-08 |
| S10 | [Flutter web support](https://docs.powersync.com/client-sdks/frameworks/flutter-web-support) | docs `49ff42d` |
