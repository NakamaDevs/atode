# GH-77: Atode works with 150,000 links in one account

Issue: [#77](https://github.com/NakamaDevs/atode/issues/77).
Status: part 1 is built and tested on a local stack. Not deployed.
Results: [2026-12-15 load test](../research/2026-12-15-load-150k-links.md).

## Goal

The GoodLinks import of #41 brings about 142,000 links with
`customAttributes` into one account. Each part of Atode must work at
150,000 links. This spec has the measured criteria. The work has parts,
and each part adds its criteria here:

1. The server, the database, and the first sync (this part).
2. The web app.
3. The desktop and mobile apps.
4. The VM: disk, and the memory of the server container.

## Part 1: what the baseline showed

The load test gives one account 150,000 synthetic links, each with about
1 KiB of `customAttributes`, and runs the server as a compiled bundle.

- The sync paths are good as they are. The change feed reads its index.
  The first full sync is 300 pages and 245 MB, takes 15 seconds of work,
  and the server stays below 100 MiB. One page is about 0.8 MB.
- The token limit of M9 (300 requests in 60 seconds) stops the first sync
  one time, for about 38 seconds. A client waits and goes on. This spec
  does not change the limit.
- `save` and `putAttributes` of 100 links take about 0.2 seconds each, so
  the import of #41 has no blocker on the server.
- **Defect 1.** The remote MCP tools `search_links`, `list_links`, and
  `get_link` by ref loaded every link of the account, with its
  `customAttributes`, for each call. A call took 5 to 7 seconds, and the
  server grew from 41 MiB to 722 MiB.
- **Defect 2.** The newest-first lists (`account.recentLinks`,
  `account.archivedLinks`) had no index. Each call read and sorted every
  link of the account.

## Decisions

1. **Search reads light pages.** `search_links` reads only the id, the
   title, and the two URLs, in pages of 5,000 rows in list order, and
   stops at the limit. It reads a full row only of a link that it returns.
   The comparison stays in Dart (`toLowerCase` and `contains`), so the
   remote tool gives exactly what the local tool gives, for every
   language, whatever the collation of the database.
2. **The database filters a list.** `list_links` sends its state filter
   and its limit to the database.
3. **The database finds a ref.** A ref is the start of the SHA-256 of the
   normalized URL. Postgres computes that hash for the rows of the
   account. This reads the keys of the account, not the full rows. An
   index on the hash is not necessary at this size.
4. **One new index: `link_account_saved_at_idx` on `(accountId,
   savedAt)`.** Postgres reads it backward for the newest-first order and
   sorts only links with the same saved time. It is a normal index of the
   model. The migration only creates the index: about 60 ms and 6 MB for
   150,000 links, with writes to `link` stopped for that time.
5. **Not changed, on purpose.**
   - The count of live links for the link limit reads the rows of the
     account (21 ms). It runs one time for each `save` that adds links.
   - `account.archivedLinks` with a large offset reads and sorts the
     archived links (53 ms at offset 50,000). The web app now reads
     `account.archivedPage` with a keyset cursor instead (GH69-AC18).
   - `get_link` by ref takes 75 ms.
6. **A repeatable load test.** `mise run load:links` runs
   `scripts/load_links.py --check`. It is not part of `verify`, because
   it takes more than one minute. It uses only a new local database and a
   local server, with a new random token.

## Acceptance criteria

```gherkin
Scenario: GH77-AC1 Search gives the same links as a filter of the full list
  Given an account with links in each state, links with one saved time, deleted links, and titles with non-ASCII letters
  When search runs for a query, a limit, and a page size
  Then the result is the first matches of the full list, in list order
  And a query with no word gives no link
  And a link in the result has its customAttributes
```

```gherkin
Scenario: GH77-AC2 A filtered list comes from the database
  Given an account with unread, read, and archived links
  When the list runs for saved, unread, read, or archived links with a limit
  Then the result is the first links of that state, newest first
```

```gherkin
Scenario: GH77-AC3 A ref finds its links
  Given an account with live, archived, and deleted links
  When a lookup runs for the start of the SHA-256 of a normalized URL
  Then it gives each live or archived link whose hash starts with that text
  And it gives no deleted link and no link of another account
  And text that is not lower-case hexadecimal is refused
```

```gherkin
Scenario: GH77-AC4 A query reads a full row only of a link that it returns
  Given an account with more links than the limit of a call
  When search, the filtered list, and the ref lookup run
  Then each one reads no more full rows than it returns
```

```gherkin
Scenario: GH77-AC5 The newest-first lists have an index
  Given a database with every migration
  When a test reads the indexes of the link table
  Then the index link_account_saved_at_idx is on accountId and savedAt
  And the definition of the newest migration keeps the customAttributes column and its GIN index
```

```gherkin
Scenario: GH77-AC6 The load test is local and repeatable
  Given the local Postgres container
  When mise run load:links runs
  Then it makes a new database, starts the server of the checkout on a loopback port with a new token, and seeds 150,000 synthetic links
  And it measures the database size, the query plans, the first full sync, single calls, and the remote MCP tools
  And it drops only a database that it made
  And verify does not run it
```

```gherkin
Scenario: GH77-AC7 The load test fails when a path reads every link again
  Given the results of a run
  When a query that has an index reads the whole link table
  Then the check fails and names the query
  And the check fails when a page, a call, or the memory of the server is over its limit
```

Proof: `test/integration/link_queries_test.dart` (GH77-AC1 to AC5),
`scripts/test_migration_hand_lines.py` (GH77-AC5),
`scripts/test_load_links.py` (GH77-AC6 and AC7), and the run of
`mise run load:links` in the results note.

## Part 2: the server refuses an old client

The clients before the per-link store keep every link under one storage
key (`StorageAreaLinkStore`). Each link that sync pulls reads and writes
the whole value. With 150,000 links, one pulled link takes about 3 s, and
the Chrome extension passes the 10 MiB limit of `chrome.storage.local`
(#76). The numbers are in the
[results note](../research/2026-12-15-load-150k-links.md). So an old
client must not start a full pull of a large account.

### Decisions

7. **The feed calls take a build.** `link.changes` and `link.list` get an
   optional named parameter `build`, of the form `<name>/<version>`, such
   as `mobile/0.7.0`. An old client sends none. A header is not possible:
   the preflight answer of the server does not allow a new header, so a
   browser client cannot send it.
8. **The setting.** `ATODE_MIN_CLIENT_VERSIONS` is a comma-separated list
   of `<name>=<major>.<minor>.<patch>`. Unset or empty means no check;
   this is the default, so a deploy of the server changes nothing for the
   installed clients. The owner turns it on before a large import.
9. **The rule, when the setting is on.** A call with no build, or with a
   build that is not `<name>/<version>`, gets `ClientUpdateRequired`. A
   build below the minimum of its name gets it too, with the minimum. A
   pre-release of the minimum version is below it. A name with no minimum
   passes, so a tool such as the smoke check needs no entry.
10. **Only the feed is closed.** `link.save`, `link.update`, and
    `link.putAttributes` still work for a refused client. A link that the
    user saves in an old extension still reaches the server when that
    client sends before it pulls; if it pulls first, the link stays in the
    client until the update.
11. **What an old client shows.** An installed client does not know
    `ClientUpdateRequired`, so it shows its usual sync error. The message
    "Update Atode" is for the clients from this change on, which show it.
12. **The build is a claim.** A client can send any build. The check
    protects a client from a pull that it cannot do; it is not a security
    control.

```gherkin
Scenario: GH77-AC8 The server reads the minimum versions at start
  Given the variable ATODE_MIN_CLIENT_VERSIONS
  When the server starts
  Then an unset or empty variable gives no minimum
  And a list of name=version entries gives one minimum for each name
  And a bad entry stops the server with an error that names the variable
```

```gherkin
Scenario: GH77-AC9 With no minimum, every client reads the feed
  Given a server with no minimum versions
  When a client calls link.changes or link.list with or without a build
  Then the server answers as before this change
```

```gherkin
Scenario: GH77-AC10 A call with no build is refused
  Given a server with a minimum version
  When a client calls link.changes or link.list with no build or with a build that is not name/version
  Then the server answers ClientUpdateRequired
  And the message tells the user to update Atode
```

```gherkin
Scenario: GH77-AC11 A build below the minimum is refused
  Given a server with the minimum 0.10.0 for the name mobile
  When a client calls the feed with the build mobile/0.9.0
  Then the server answers ClientUpdateRequired with the minimum version 0.10.0
  And the build mobile/0.10.0 reads the feed
  And the numbers compare as numbers, so 0.9.12 is below 0.10.0
```

```gherkin
Scenario: GH77-AC12 A name with no minimum reads the feed
  Given a server with a minimum for the name mobile only
  When a client calls the feed with the build smoke/1.0.0
  Then the server answers the page
```

```gherkin
Scenario: GH77-AC13 A refused client can still save
  Given a server with a minimum version and a client that sends no build
  When the client calls link.save with a new link
  Then the server stores the link
```

```gherkin
Scenario: GH77-AC14 The sync backend sends the build of the client
  Given a sync backend with the build mobile/0.7.0
  When it pulls links or changes
  Then each call carries that build
  And a backend with no build sends none
```

```gherkin
Scenario: GH77-AC27 Each client sends its build
  Given the Chrome extension, the phone app, the CLI, and the desktop app
  When one of them opens its sync backend or checks the server
  Then the call carries chrome-extension, mobile, cli, or desktop with the version of that client
  And the version in the code is the version in pubspec.yaml
```

```gherkin
Scenario: GH77-AC28 The smoke check sends a build
  Given the smoke check of a deployed server
  When it calls link.list
  Then each call carries the build smoke/1.0.0
```

The names for `ATODE_MIN_CLIENT_VERSIONS` are `chrome-extension`,
`mobile`, `cli`, and `desktop`. The local MCP server and the Alfred
workflow run the CLI, so they send the build of the CLI. The sign-in of
the desktop app uses the CLI code and sends the build of the CLI library
for its one check call. The end-to-end scenarios send `e2e/1.0.0`, and
the smoke check `smoke/1.0.0`; a name with no minimum passes.

Proof: `packages/atode_client/test/serverpod_sync_backend_test.dart`
(GH77-AC14), `apps/chrome_extension/test/server_check_test.dart`,
`apps/mobile/test/version_test.dart`, and
`packages/atode_cli/test/version_test.dart` (GH77-AC27),
`scripts/test_smoke.py` (GH77-AC28), `test/client_versions_test.dart` (GH77-AC8 to AC12) and
`test/integration/client_versions_http_test.dart` (GH77-AC10 to AC13).
The feed tests from before this change send no build to a server with no
minimum (GH77-AC9).

## Part 3: the per-link store of the clients

The store code is shared in `atode_local`. The Chrome extension part
comes from [GH-76](gh-76-extension-storage.md): `KeyedLinkStore` keeps
each link under its own key of a `KeyedStorageArea`, moves the old single
value at the first start, and the sync loop applies each pulled page as
one batch and saves its place after each page.

This part adds the storage area for clients with files: the phone app,
and later the CLI and the desktop app.

### Decisions

13. **Bucket files, no database.** `BucketFileStorageArea`, in the new
    package `atode_local_io`, keeps the link
    keys in 256 files. A hash of the key (FNV-1a) selects the file. A new
    dependency for a database needs native code on five platforms; plain
    files need none. `atode_local` stays pure Dart (GH17-AC1), so the code
    with `dart:io` has its own package. `dart run
    tool/store_scale.dart --keyed` in that package gives the numbers.
14. **Each bucket file is a list of changes.** A line `["key",value]`
    stores a value, and a line `["key"]` removes it. A write adds lines.
    The first design wrote the full file again for each write. A pulled
    page of 500 links has keys in almost every bucket, so each page wrote
    almost the full library again: 458 s for a first sync of 150,000
    links. With added lines it is 14 s.
15. **The keys of a bucket stay in memory** after its first read. A write
    of new keys then reads no file. This is about 100 bytes for each link
    that the process touched.
16. **A file gets small again** when it has more than two lines for each
    key, plus 64.
17. **Other keys stay plain files** (`<key>.json`), so the settings, the
    sync state, and the old single link value stay readable, and
    `KeyedLinkStore` moves the old value as in the extension.
19. **Two processes can use one folder.** The CLI, the local MCP server,
    and the desktop app share one profile folder. Before each use of a
    bucket, the area compares the size and the time of its file with what
    it remembers, and reads the file again after a change. It does not
    lock: the caller holds the lock between processes, as the CLI does
    with its profile lock. A first sync of 150,000 links takes 17.5 s with
    this check, from 14.4 s.
20. **Hooks for private files.** The CLI gives its files mode `0600`. The
    area calls a hook for each new bucket file while it is empty, and it
    can send the keys outside the buckets to the area of the client.
18. **A list of every link still reads every bucket** (about 4 s for
    150,000 links with attributes on a Mac, 1.4 s with none). A list view
    that does not read the full library is later work.

```gherkin
Scenario: GH77-AC15 A key outside the buckets is one plain file
  Given a bucket file storage area with the bucket prefix atode.link/
  When a value is stored for the key atode.sync.v1
  Then the folder has the file atode.sync.v1.json with that value
  And the area reads a plain file that an earlier version wrote
```

```gherkin
Scenario: GH77-AC16 Bucket keys go to at most 256 files
  Given 2,000 keys with the bucket prefix and with any characters
  When they are stored
  Then the folder has at most 256 files, each named bucket-<two hex digits>.jsonl
  And every value is read again by key, by many keys, and by prefix
```

```gherkin
Scenario: GH77-AC17 A write of one key changes one file
  Given an area with 2,000 bucket keys
  When one key gets a new value
  Then exactly one file changes
```

```gherkin
Scenario: GH77-AC18 A removed key is gone and an empty bucket has no file
  Given an area with three bucket keys
  When they are removed with remove and removeMany
  Then no key is read again
  And the folder has no file
```

```gherkin
Scenario: GH77-AC19 Writes are whole and do not lose a value
  Given an area with bucket keys
  When a second area opens the folder, or 200 writes overlap
  Then the folder has no temporary file
  And every value is read
```

```gherkin
Scenario: GH77-AC20 The keyed link store works on bucket files
  Given a folder with the old single link file atode.links.v1.json
  When a keyed link store on a bucket file storage area lists the links
  Then it returns the links of the old file
  And the old file is gone
```

```gherkin
Scenario: GH77-AC21 A file does not grow without limit
  Given one bucket key
  When it gets a new value 400 times
  Then its file stays smaller than 100 values
```

```gherkin
Scenario: GH77-AC22 A part of a line at the end is left out
  Given a bucket file that ends with a part of a line
  When an area reads it and then writes a key of that file
  Then the readable values are returned
  And the new value is read by a new area
```

```gherkin
Scenario: GH77-AC23 A write of new keys does not write a file again
  Given an area that stored 2,000 bucket keys
  When 500 keys that are not stored are looked up and then stored
  Then no file gets smaller
  And all 2,500 values are read
```

```gherkin
Scenario: GH77-AC25 An area sees a write of another process
  Given two bucket file storage areas on one folder
  When one area stores or removes a key after the other area read that file
  Then the other area reads the new state
  And its next write keeps the change of the first area
```

```gherkin
Scenario: GH77-AC26 A client with private files gets its hooks
  Given an area with a plain area, a folder hook, and a file hook
  When it stores bucket keys and a plain key
  Then each new bucket file goes through the file hook while it is empty
  And the plain key goes to the plain area and to no file of the folder
```

```gherkin
Scenario: GH77-AC24 The phone app keeps each link in a bucket file
  Given a phone app folder with the old single link file
  When the app loads its links
  Then it shows the links of the old file
  And the old file is gone and the folder has bucket files
  And the app shows the same links after a restart
```

Proof: `packages/atode_local_io/test/bucket_file_storage_area_test.dart`
(GH77-AC15 to AC23, AC25, and AC26) and
`apps/mobile/test/file_storage_area_test.dart`
(GH77-AC24).
The tests for GH77-AC21 to AC23 came with the second design, after its
first code.

## Limits of the load test

- The data is synthetic. Each link has about 1 KiB of `customAttributes`.
  Real GoodLinks data has a few large links, up to 64 KiB.
- The server and Postgres run on a Mac, not on the VM (2 CPUs, 4 GB).
  Times on the VM are longer.
- One client runs at a time. The test does not measure two first syncs
  together.
