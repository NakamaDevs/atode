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

**M2-AC1.** Given an empty store, when we save a link, then the result says it
was created and holds that link, and `list()` returns it.

**M2-AC2.** Given a store with a link, when we save another link with the same
normalized url (a different url, title, or time), then the result says it was
not created and holds the stored link. The store still has one entry, and the
stored link is unchanged, including `savedAt`, `readAt`, and tags.

**M2-AC3.** Given links saved at different times, when we call `list()`, then
they come newest first by `savedAt`. Links with the same `savedAt` are ordered
by normalized url.

**M2-AC4.** Given archived and unarchived links, when we call `list()`, then
archived links are left out. When we call `list(includeArchived: true)`, then
they are included.

**M2-AC5.** Given more links than `limit`, when we call `list(limit: n)`, then
we get the first `n` in list order. A negative `limit` throws `ArgumentError`.

**M2-AC6.** Given a stored link, when we call `update` with a changed copy (for
example `markRead`), then later reads return the changed link.

**M2-AC7.** Given no link with that normalized url, when we call `update`, then
it throws `LinkNotFoundException` and the store does not change.

**M2-AC8.** Given a stored link, when we call `delete` with its normalized url,
then it returns true and the link is gone. A second `delete` returns false.

**M2-AC9.** Given a store, when we call `find` with a normalized url, then we
get the stored link, or null if there is none.

**M2-AC10.** Given a list that `list()` returned, when someone tries to change
it, then it throws `UnsupportedError`, and the store does not change.

**M2-AC13.** Given an empty store, when calls start before earlier calls
finish, then no write is lost. Two overlapping saves of the same normalized url
give exactly one result with `created` true, and both results hold the stored
link. Overlapping saves of different links store all of them. A store whose
writes read, change, and write back the stored data must serialize them to
pass. `InMemoryLinkStore` passes because its methods do not wait between the
read and the write.

## `SyncBackend`

> Since M11 ([#7](https://github.com/NakamaDevs/atode/issues/7)),
> `SyncBackend` also has `pushStates` and `pullChanges` for link states, and
> deletes sync as tombstones. See [M11](m11-sync-changes.md).

**M2-AC11.** `SyncBackend` is an interface with no implementation yet. It has
`push(links)`, which sends local links to a server, and `pull(cursor)`, which
returns a `SyncPage`. The page has the links changed since the cursor, the
next cursor, and `hasMore`, which says whether more pages follow at once. A
test double can implement it.

`pullAll` pulls pages until `hasMore` is false and returns each link once,
with the last cursor. A link that comes in more than one page is kept as the
later page has it. A pull with nothing new may return the cursor it got; that
is the normal end of an incremental sync. When a page with `hasMore` true
returns a cursor that the loop already saw, `pullAll` throws `StateError`, so
a faulty backend cannot loop forever. Deletes and conflicts are out of scope; see
[#7](https://github.com/NakamaDevs/atode/issues/7).

## Platforms

**M2-AC12.** Given the `atode_sync` tests, when `mise run verify` runs, then
they pass on the VM and in Chrome (dart2js).
