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

## Part 4: the Chrome extension reads from the server

The owner decided on 2026-12-15 that the Chrome extension does not keep
the link library. It reads from the server when the popup needs links,
as the web app does. This part replaces the extension part of GH-76
(GH76-AC1, AC7, AC8) and issue #81. Extension 0.12.0, which has the
per-key store, is the last one with a library in `chrome.storage`.

### Decisions

21. **The server gets `link.recent` and `link.search` for a client
    token.** Before, only the web session could read the newest links,
    and only the remote MCP server could search. Both new methods give
    pages in the order of the list: newest `savedAt` first, then the
    normalized URL. A page has at most 100 links and an opaque cursor.
    A null cursor in the answer says that no link follows.
22. **A page holds link states with no `customAttributes`.** The popup
    shows the title and the host only. The clocks come with each link,
    so the extension can send a change of one field with `link.update`.
    The state that it sends back has an empty attribute map with the
    same clock, and the merge then keeps the map of the server.
23. **Both methods have the build check of GH77-AC10.**
24. **The popup shows the links that are not archived**, as before. The
    search does the same.
25. **The server compresses its answers with gzip** since GH-79. The
    browser asks for it in each request, so the extension needs no
    code for it.
26. **The worker makes each server call.** The popup sends a message.
    The worker is the one place with the client and the tokens.
27. **A save goes to the server at once** with `link.save`, which says
    if the link is new. When the server gives no answer, or no server
    is set, the link goes to the outbox and the popup says so. A link
    that a full account refuses goes to the outbox too, with the message
    of the server (GH40-AC19): it can pass when the account has room. A
    link that the server refuses as not valid does not wait.
28. **The outbox is one list of link states in `chrome.storage.local`**,
    under `atode.outbox.v1`. The worker sends it with `link.update`, in
    batches of 100, when it starts, when the popup opens, after a save
    that got an answer, and each minute by an alarm while the outbox
    has states. A state leaves the outbox only after the server took
    it. The server refuses a state only when it is not valid or the
    account is full; the worker then keeps the outbox and the popup
    shows the error.
29. **The extension keeps a cache of the last first page**, at most 50
    links, under `atode.recent.v1`. The popup shows it when the server
    gives no answer, with a line that says so. It never keeps a search
    result or a later page.
30. **"Mark read", "Mark unread", and "Archive" need the server.** The
    popup sends the state of the row with the change and its time.
    With no answer, nothing changes and the popup says so. These
    changes have no queue: the outbox is for saves only.
31. **The worker has no `delete` command.** The popup has no Delete
    button since GH-69. A person deletes archived links in the web
    app, the desktop app, the phone app, or the CLI.
32. **The first start after the update removes the old library.** The
    worker reads the old single value and each `atode.link/` key. The
    states that the old sync did not send go to the outbox first: those
    in the list of pending changes, or every link when no sync ever
    ran. Then the worker removes the links, the sync cursor, and the
    pending list. A flag under `atode.store.v2` says that this is done,
    so it runs once.
33. **The manifest does not ask for `unlimitedStorage`.** The outbox
    and the cache are far below the 10 MiB of `chrome.storage.local`.
34. **The status line of the popup changes.** It says "Sync is off."
    with no server, "N saves wait for the server." with a full outbox,
    and nothing more when the list came from the server.

35. **The search compares letters as Dart's `toLowerCase` does**, the
    rule of GH77-AC1, so the popup and the MCP search find the same
    links. Postgres first drops the rows that cannot match: for a word
    of printable ASCII, a regular expression takes each letter in both
    cases and each other character as itself. It can pass a row that
    does not match, never drop one that does; the check in Dart stays
    the rule. Without this, the server read 150,000 titles into Dart for
    a search with few matches: 2.7 to 2.9 s on the test server. With it:
    0.4 s.
36. **A sign-out removes the cache of the last list.** The saves that
    wait stay, and go to the next server that the person signs in to.

### Acceptance criteria

```gherkin
Scenario: GH77-AC29 The server gives the newest links in pages
  Given an account with 120 links that are not archived, 3 archived links, and 2 deleted links
  When a client calls link.recent with limit 50, then with each cursor that it gets
  Then the calls give 50, 50, and 20 link states, newest savedAt first, then by normalized URL
  And no state is archived or deleted
  And the last answer has no cursor
```

```gherkin
Scenario: GH77-AC30 A page of recent links has clocks and no attributes
  Given a link with a customAttributes map and a read change
  When a client calls link.recent
  Then the state has the clocks of the link
  And its customAttributes is null
```

```gherkin
Scenario: GH77-AC31 The server refuses a bad recent or search request
  Given a client with a valid token
  When it calls link.recent or link.search with limit 0, limit 101, or a cursor that the server did not make
  Then the server throws InvalidListRequest
```

```gherkin
Scenario: GH77-AC32 The server searches titles and URLs in pages
  Given an account where 7 links that are not archived have "dart" in the title or the URL, and one archived link has it too
  When a client calls link.search with "DART" and limit 5, then with the cursor that it gets
  Then the calls give 5 and 2 link states in the order of the list
  And the archived link is in no answer
  And a query with no word gives no link and no cursor
```

```gherkin
Scenario: GH77-AC33 The new methods have the build check
  Given a server with ATODE_MIN_CLIENT_VERSIONS set to chrome-extension=0.13.0
  When a client calls link.recent or link.search with no build, or with chrome-extension/0.12.0
  Then the server throws ClientUpdateRequired
  And the same calls with chrome-extension/0.13.0 give an answer
```

```gherkin
Scenario: GH77-AC34 A change sent back from a page keeps the attributes
  Given a link on the server with a customAttributes map
  When a client takes its state from link.recent, sets it read with a new read clock, and sends it with link.update
  Then the link on the server is read
  And its customAttributes map did not change
```

```gherkin
Scenario: GH77-AC35 The popup lists links from the server
  Given a signed-in extension and a server with 60 links
  When the popup opens
  Then the worker calls link.recent once with limit 50
  And the popup shows those 50 links and a "More" button
  And a click of "More" adds the next 10 links
  And the extension made no link.list and no link.changes call
```

```gherkin
Scenario: GH77-AC36 The popup searches through the server
  Given a signed-in extension
  When the person types a query in the search field and presses Enter
  Then the worker calls link.search with the query
  And the popup shows the answer
  And an empty query shows the newest links again
```

```gherkin
Scenario: GH77-AC37 A save goes to the server at once
  Given a signed-in extension and a server that answers
  When the person saves a page
  Then the worker calls link.save with the link and source chromeExtension
  And the outcome is created for a new link and duplicate for a known link
  And the outbox is empty
```

```gherkin
Scenario: GH77-AC38 A save with no answer waits in the outbox
  Given an extension whose server gives no answer, or an extension with no server
  When the person saves a page
  Then the state of the link is in the outbox
  And the popup says that the save waits for the server
  And a second save of the same page says "Already saved." and adds nothing
```

```gherkin
Scenario: GH77-AC39 The worker sends the outbox
  Given an outbox with 150 states and a server that answers again
  When the worker starts, the popup opens, or the outbox alarm fires
  Then the worker calls link.update with 100 states, then with 50
  And the outbox is empty
  And a batch that the server did not answer stays in the outbox
```

```gherkin
Scenario: GH77-AC40 The popup shows the cache when the server gives no answer
  Given an extension that showed 50 links from the server before
  When the popup opens and the server gives no answer
  Then the popup shows the links of the cache
  And a line says that these are the last links shown
  And the cache never has more than 50 links
```

```gherkin
Scenario: GH77-AC41 A read or archive change goes to the server at once
  Given a popup with a link from the server
  When the person clicks "Mark read", "Mark unread", or "Archive"
  Then the worker sends the state of that link with the change and a new clock in link.update
  And the popup loads the list again
  And with no answer from the server, the popup says so and the outbox stays as it was
```

```gherkin
Scenario: GH77-AC42 The update removes the old library and keeps unsent work
  Given an extension of version 0.12.0 or older with stored links, of which 2 have changes that the sync did not send
  When the worker of the new version starts
  Then those 2 states are in the outbox
  And chrome.storage.local has no atode.links.v1 value, no atode.link/ key, and no sync cursor
  And a second start changes nothing
```

```gherkin
Scenario: GH77-AC43 An extension that never synced keeps every link in the outbox
  Given an extension of version 0.12.0 or older with 3 stored links and no server
  When the worker of the new version starts
  Then the 3 states are in the outbox
  And the stored links are removed
```

```gherkin
Scenario: GH77-AC44 The manifest does not ask for unlimitedStorage
  Given the manifest of the extension
  When its permissions are read
  Then unlimitedStorage is not one of them
```

```gherkin
Scenario: GH77-AC45 The extension works with a library of 150,000 links
  Given a server with 150,000 links with GoodLinks attributes and a signed-in extension
  When the popup opens, the person searches, and the person saves a page
  Then each step ends in less than 3 seconds
  And chrome.storage.local uses less than 1 MiB
  And the extension made no link.list and no link.changes call
```

Proof: `packages/atode_server/test/integration/link_recent_test.dart`
(GH77-AC29 to AC34), the unit tests of `apps/chrome_extension`
(GH77-AC35 to AC44), and
`e2e/scenarios/gh77_extension_on_demand_test.dart` (GH77-AC45, with
AC35 to AC38 and AC42 in a real Chrome).

## Part 5: the CLI, the local MCP server, and the desktop app

These three clients share the code of `packages/atode_cli` and one
profile folder format. Before this part they kept every link in one
file, `atode.links.v1.json`. With 150,000 links one save took 3.1 s, and
the process used about 1.2 GiB, because each save read and wrote the full
file. The owner uses the desktop app, so the #41 import waits for this
part.

### Decisions

37. **The profile folder uses the bucket files of Part 3.** `atode_cli`
    opens its folder with `BucketFileStorageArea` and keeps the links in
    the `KeyedLinkStore` of `atode_local`. The settings and the sync
    queue stay plain files with the same names, so a sign-in stays.
38. **The files stay private.** The folder has mode `0700`. Each bucket
    file and each plain file has mode `0600`, set while the file is
    empty (GH34-AC9, GH77-AC26).
39. **The first use after the update moves the old file.** The store
    moves each entry of `atode.links.v1.json` to its own key, 500 at a
    time, and then removes the file. An entry that is not readable moves
    as it is. The unsent queue is not part of that file and does not
    change. A move that stops starts again at the next use.
40. **The move never replaces a link that has its own key.** An older
    program can run on a profile after the move: an older `atode`, or an
    older desktop app. It sees no links, and a save in it makes the old
    file again. The next newer program moves those entries, but an entry
    whose link already has a key stays out, because the keyed link is the
    newer one. The same rule makes a second move after a stop safe. This
    changes `KeyedLinkStore` for every client that uses it.
41. **Update the three programs together.** An older program on a moved
    profile shows an empty list until its next full pull. It loses no
    data, but it is not a supported state. The release notes say so.
42. **A sync reads only the links that it changes.** The sync loop of the
    CLI read every link three times in each run. It now reads the keys
    of its queue and of each answer. It applies each pulled page when it
    comes and saves its place, as the phone does, so a first sync of
    150,000 links does not hold them all in memory, and a stopped sync
    continues.
43. **A list, a search, and a ref still read every bucket** (decision
    18). `atode read <ref>` finds the link by a part of a hash, so it
    reads the library too. A URL in place of a ref reads one bucket.
45. **A program that stays open reads the library one time.** The
    desktop app reads the list after each action, and the local MCP
    server for each tool call. With 150,000 links one list was 4.0 s and
    about 0.9 GiB, so a save of 62 ms was followed by a list of 4 s.
    `KeyedLinkStore` now keeps the links of each bucket file in memory
    with the size and the time of the file. A list reads again only the
    files that changed, also when another program changed them. The
    storage area offers this through `PartitionedStorageArea`; an area
    without it, such as `chrome.storage`, lists as before. The first
    list of a program still reads every file. A command that runs one
    time, such as `atode list` or `atode search`, is such a first list.
    The memory for the links stays in use while the program runs; the
    split of decision (b) for the phone makes it smaller.
44. **A backup reads the keyed links.** `atode backup` and the backup of
    the desktop app write the same records as before, from the buckets.

### Acceptance criteria

```gherkin
Scenario: GH77-AC46 A save in a profile writes one bucket file
  Given a profile folder with 2,000 links
  When one link is saved through the service
  Then one bucket file and the sync queue change
  And no other bucket file changes
  And the folder has no file atode.links.v1.json
```

```gherkin
Scenario: GH77-AC47 The first use moves the old file and loses nothing
  Given a profile folder of an older version with links in atode.links.v1.json
  And one link has custom attributes, and one entry is not readable
  And the sync queue has an unsent save, an unsent change, and an unsent delete
  When a command of the new version uses the profile
  Then each link is read again with every field
  And the entry that is not readable is stored as it was
  And the sync queue is the same
  And the file atode.links.v1.json is gone
```

```gherkin
Scenario: GH77-AC48 A move that stopped starts again
  Given a profile folder where some entries of the old file already have their own key
  When a command of the new version uses the profile
  Then each link of the old file is stored one time
  And the file atode.links.v1.json is gone
```

```gherkin
Scenario: GH77-AC49 The move never replaces a link that has its own key
  Given a store with a link under its own key
  And an old single value with another state of that link and with a second link
  When the store is used
  Then the first link is the one under its own key
  And the second link is stored
```

```gherkin
Scenario: GH77-AC50 The files of a profile are private
  Given a new profile folder
  When a link is saved
  Then the folder has mode 0700
  And each file in it has mode 0600
```

```gherkin
Scenario: GH77-AC51 A sync reads only the links that it changes
  Given a profile with 2,000 links and one unsent change
  When a sync runs and the server sends one changed link
  Then the store reads the two links by key
  And it does not read every link
```

```gherkin
Scenario: GH77-AC52 A sync applies each page and saves its place
  Given a server that sends three pages of changes and fails on the fourth call
  When a sync runs
  Then the links of the three pages are stored
  And the next sync starts at the cursor of the third page
```

```gherkin
Scenario: GH77-AC53 Two programs share one profile folder
  Given two services on one profile folder, as the CLI and the desktop app
  When the first saves a link
  Then the second finds it
  And a save in the second is read by the first
```

```gherkin
Scenario: GH77-AC54 A backup has every link of the keyed store
  Given a profile with links in bucket files, one with custom attributes
  When a backup is written by the CLI and by the desktop app
  Then the backup has one record for each link, with every field
```

```gherkin
Scenario: GH77-AC55 A profile with 150,000 links stays fast
  Given a profile folder with 150,000 links with GoodLinks attributes
  When one link is saved, and one link is marked read by its URL
  Then each step takes less than 0.5 s
  And the process uses less memory than the old store did
```

```gherkin
Scenario: GH77-AC56 A second list reads only the bucket files that changed
  Given a store on bucket files with 2,000 links, and one list was made
  When one link is saved and the list is made again
  Then the store reads one bucket file
  And the list has the new link, in the order of the first list
```

```gherkin
Scenario: GH77-AC57 A list sees the change of another program
  Given two stores on one folder, and each made one list
  When the first store saves a link, changes a link, and deletes a link
  Then the next list of the second store has the three changes
```

```gherkin
Scenario: GH77-AC58 The web app works with 150,000 links on the server
  Given a local server with 150,000 links, 30,000 of them archived
  When a person signs in to the web app in Chrome
  Then the newest links show in less than 3 s, at most 500 of them
  And the archive opens in less than 3 s with its first page
  And "Show more" adds the next page in less than 3 s
```

GH77-AC58 has the scenario `e2e/scenarios/gh77_web_scale_test.dart`.
`mise run desktop:scale` drives the desktop app window on a local server
with 150,000 links and prints the time of each step; it is a
measurement too.

GH77-AC55 is a measurement, not a part of `mise run verify`:
`dart run tool/profile_scale.dart` in `packages/atode_cli`. Its numbers
are in `docs/research/2026-12-15-load-150k-links.md`. The other criteria
have tests in `packages/atode_cli/test`, `packages/atode_local/test`, and
`apps/desktop/test`.

## Part 6: the phone leaves the GoodLinks data out

The import of #41 puts the GoodLinks data of each link in the
`goodlinks` namespace of `customAttributes`. With 150,000 links that is
most of the first sync and most of the store: 205 MB with it, 46 MB
without it. The phone app shows none of it.

### Decisions

46. **`link.changes` takes `omit`, a list of namespace names.** Each
    state of the page then has its `customAttributes` without those
    namespaces. Every other field and every clock stay the same. With
    no `omit` the page is as before, so each released client still
    works.
47. **The server checks `omit`.** It takes at most 8 names, each in the
    form of a namespace name. If not, it throws `InvalidListRequest`.
48. **The database removes the namespaces**, so the server does not read
    them for the page.
49. **`ServerpodSyncBackend` takes `omitNamespaces`.** It sends them
    with each `link.changes` call. It also removes them from each link
    and each state that the server sends, in the answers of `link.list`
    and `link.update` too. So the store of the client never gets them,
    also from a server that does not know `omit`.
50. **The phone app leaves out `goodlinks`.** It keeps the other
    namespaces, such as `atode` with the notes and the highlights.
51. **The server keeps the data.** The phone sends a state with the
    smaller map and the same attributes clock. On equal clocks the merge
    keeps the longer text (GH41-AC6), which is the map of the server.
    The phone writes no `customAttributes`, so its clock is never later.
52. **A link that the phone already has keeps its `goodlinks` data**
    until the server sends a state of it again. The import comes after
    this release, so the phone has none now.
53. **Nothing loads on demand yet.** No screen of the phone shows
    GoodLinks data. A screen that needs it later reads it for one link
    from the server. That read is not a part of this change.

### Acceptance criteria

```gherkin
Scenario: GH77-AC59 The server leaves namespaces out of a changes page
  Given a link with the namespaces "goodlinks" and "atode"
  When a client calls link.changes with omit ["goodlinks"]
  Then the state of the link has the "atode" namespace only
  And its attributes clock is the same as with no omit
  And a call with no omit gives both namespaces
```

```gherkin
Scenario: GH77-AC60 The server refuses an omit list that is not valid
  Given a signed-in client
  When the client calls link.changes with 9 names in omit, or with the name "Not A Name"
  Then the server throws InvalidListRequest for each call
```

```gherkin
Scenario: GH77-AC61 The backend sends the list and removes the namespaces
  Given a ServerpodSyncBackend with omitNamespaces ["goodlinks"]
  When it pulls changes
  Then the call has omit ["goodlinks"]
  And a state that the server sends with "goodlinks" comes back without it
  And the answer of a push comes back without it
  And a backend with no omitNamespaces sends no omit and removes nothing
```

```gherkin
Scenario: GH77-AC62 The phone app leaves the GoodLinks data out
  Given the phone app with a server connection
  When the app opens its sync backend
  Then the backend has omitNamespaces ["goodlinks"]
```

```gherkin
Scenario: GH77-AC63 A state with a namespace left out removes nothing
  Given a stored state with the namespaces "goodlinks" and "atode"
  And an incoming state of the same link with "atode" only, at the same attributes clock, and a later read clock
  When the two states merge
  Then the result has both namespaces
  And the result has the read change of the incoming state
```

The tests are in `packages/atode_server/test/integration/custom_attributes_test.dart`
(GH77-AC59, AC60), `packages/atode_client/test/serverpod_sync_backend_test.dart`
(GH77-AC61), `apps/mobile/test/server_connection_test.dart` (GH77-AC62), and
`packages/atode_sync/test/custom_attributes_merge_test.dart` (GH77-AC63).

## Limits of the load test

- The data is synthetic. Each link has about 1 KiB of `customAttributes`.
  Real GoodLinks data has a few large links, up to 64 KiB.
- The server and Postgres run on a Mac, not on the VM (2 CPUs, 4 GB).
  Times on the VM are longer.
- One client runs at a time. The test does not measure two first syncs
  together.
