# M2 spec: `atode_sync`

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Plan:
[M2](../plans/2026-12-07-chrome-extension.md#m2-atode_sync).

`atode_sync` holds the storage and sync contracts that every client shares. It
is pure Dart and depends only on `atode_core`. Its tests run on the VM and in
Chrome.

Each criterion has a test whose name starts with the criterion ID. M2-AC12 is
the exception: the `mise run verify` output proves it.

`LinkStore` is asynchronous, because the M3 store sits on
`chrome.storage.local`, and that API is asynchronous. The duplicate key is
`Link.normalizedUrl` from `atode_core`.

## `LinkStore` and `InMemoryLinkStore`

The criteria below hold for `InMemoryLinkStore`. Every later `LinkStore` must
pass the same tests. The shared suite is `linkStoreContract` in
`package:atode_sync_testing/link_store_contract.dart`. It takes a store
factory, so M3 can run it against the `chrome.storage.local` store. It lives in
its own package, so `package:test` stays out of the extension's runtime
dependencies.

```gherkin
Scenario: M2-AC1 Save the first link
  Given the store is empty
  When I save a link
  Then the result reports creation and holds the link
  And list() returns the link
```

```gherkin
Scenario: M2-AC2 Keep the original on a duplicate save
  Given a link is in the store
  When I save the same normalized URL with a different URL, title or time
  Then the result reports no creation and holds the original link
  And the store still has one unchanged entry, including savedAt, readAt and tags
```

```gherkin
Scenario: M2-AC3 List the newest links first
  Given the store has links with different and equal save times
  When I call list()
  Then links appear in descending savedAt order
  And ties sort by normalized URL
```

```gherkin
Scenario: M2-AC4 Hide archived links by default
  Given the store has archived and unarchived links
  When I call list()
  Then the result excludes archived links

Scenario: M2-AC4 Include archived links on request
  Given the store has archived and unarchived links
  When I call list(includeArchived: true)
  Then the result includes both kinds
```

```gherkin
Scenario: M2-AC5 Limit the list
  Given the store has more than n links
  When I call list(limit: n)
  Then I get the first n links in list order

Scenario: M2-AC5 Reject a negative limit
  Given a store with a list method
  When I pass a negative limit
  Then list throws ArgumentError
```

```gherkin
Scenario: M2-AC6 Update a link
  Given a link is in the store
  When I call update with a changed copy, for example after markRead
  Then later reads return the changed link
```

```gherkin
Scenario: M2-AC7 Refuse an update to a missing link
  Given no stored link has the supplied normalized URL
  When I call update
  Then it throws LinkNotFoundException
  And the store does not change
```

```gherkin
Scenario: M2-AC8 Delete a link once
  Given a link is in the store
  When I call delete with its normalized URL
  Then the call returns true and the link disappears
  And a second delete returns false
```

```gherkin
Scenario: M2-AC9 Find a link by key
  Given a link store
  When I call find with a normalized URL
  Then the result is the matching stored link or null if none exists
```

```gherkin
Scenario: M2-AC10 Protect list results
  Given list() returned a list
  When I try to change that list
  Then it throws UnsupportedError
  And the store does not change
```

```gherkin
Scenario: M2-AC13 Serialize overlapping saves of the same link
  Given the store is empty
  When two saves of the same normalized URL overlap
  Then exactly one result has created set to true
  And both results hold the stored link

Scenario: M2-AC13 Preserve overlapping saves of different links
  Given the store is empty
  When several saves of different links overlap
  Then the store keeps all the links
```

Stores that read, change and write back the data must serialize those writes.
`InMemoryLinkStore` does not wait between the read and the write.

## `SyncBackend`

> Since M11 ([#7](https://github.com/NakamaDevs/atode/issues/7)),
> `SyncBackend` also has `pushStates` and `pullChanges` for link states, and
> deletes sync as tombstones. See [M11](m11-sync-changes.md).

```gherkin
Scenario: M2-AC11 Exchange links through a backend
  Given a test double implements the SyncBackend interface
  When I call push(links) and pull(cursor)
  Then push sends local links to the server
  And pull returns a SyncPage with changes since the cursor and the next cursor
  And hasMore indicates whether another page follows immediately

Scenario: M2-AC11 Combine pages into a single result
  Given the backend has one or more pages
  When I call pullAll
  Then it follows pages until hasMore is false
  And it returns each link once with the last cursor
  And for a repeated link it keeps the later page's version
  And an empty incremental pull may return its input cursor

Scenario: M2-AC11 Stop a looping pull
  Given a page has hasMore set to true
  When pullAll receives a cursor it has already seen
  Then it throws StateError
```

M2 defines the interface only. Deletes and conflicts are outside its scope.
See [#7](https://github.com/NakamaDevs/atode/issues/7).

## Platforms

```gherkin
Scenario: M2-AC12 Verify sync on both platforms
  Given the atode_sync tests are available
  When I run mise run verify
  Then they pass on the VM and in Chrome (dart2js)
```
