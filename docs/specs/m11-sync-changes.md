# M11 spec: sync changes and deletes

Issue: [#7](https://github.com/NakamaDevs/atode/issues/7).
Releases: the next `server-v*` after M8, and `chrome-extension-v0.4.0`.

Until M11 the server has `save` and `list`, so clients sync new links only
(M5, "What syncs"). A change to read state, archive state, tags, or the
favorite flag stays in the client that made it. A delete stays there too,
and a reset sync cursor brings the deleted link back.

M11 adds a server `update` method, tombstones for deletes, and a `changes`
feed. `list` returns changed links, not only new ones. Two clients that
change the same link before they sync agree on one result: the last write
wins for each field.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. Server tests run against the real Postgres in Docker.

## What syncs

These fields sync, each with its own change time (its clock):

| Field | Clock | Changed by |
|---|---|---|
| `readAt` | `readChangedAt` | mark read, mark unread |
| `archivedAt` | `archivedChangedAt` | archive, unarchive |
| `tags` | `tagsChangedAt` | a tag edit |
| `favorite` | `favoriteChangedAt` | a favorite toggle |
| the link itself | `deletedAt` | delete, and a new save after a delete |

`url`, `title`, `savedAt`, and `source` do not change after the first save
(M4-AC5). A title edit is out of scope.

A clock is the time on the client's clock when the user made the change, in
UTC. A new link starts with every clock equal to its `savedAt`.

## The merge rule

`atode_sync` has one merge function. The server and the extension both use
it, so they cannot disagree. It merges a stored state and an incoming state
of the same normalized url.

**M11-AC1.** Given two live states of one link, when they merge, then for each
field the value with the later clock wins, with its clock. When the clocks are
equal, a fixed order of values picks the winner: a set time beats no time and
a later time beats an earlier one, `true` beats `false`, and more tags beat
fewer, then tag by tag. `url`, `title`, `savedAt`, and `source` come from the
earlier save; equal saves pick by url, then title, then source. Merging a
state with itself changes nothing. Two states of different keys do not merge.
Proof: unit test, on the VM and in Chrome.

**M11-AC2.** Given a tombstone (a state with `deletedAt`) and a live state,
when they merge, then the tombstone wins when its `deletedAt` is the same as
or later than the live state's `savedAt`. A delete beats every change to a
link saved before the delete, also a change with a later clock. The live
state wins only when its `savedAt` is later than `deletedAt`: the user saved
the link again after the delete. Two tombstones keep the later `deletedAt`.
Proof: unit test.

**M11-AC3.** Given states of one save (the same `savedAt`), live and deleted,
when they merge in any order, then the result is the same. Proof: unit test
that merges every order of a set of live states, and many random orders of
a set with tombstones.

## Server

### Storage

The `link` row gets the four clocks, `deletedAt`, and `changeSeq`.
`changeSeq` is the row's position in the change feed. Every write that
changes a row gives it a new `changeSeq` from the `link_id_seq` sequence,
under the M4 write lock. `link_id_seq` stays the one source of cursor
positions, so every M4 cursor stays valid, and the M4-AC11 check of a cursor
past the last given-out position still works.

A delete keeps the row as a tombstone: it sets `deletedAt` and a new
`changeSeq`. The row keeps its last values, so the tombstone has the url.

**M11-AC4.** Given an M8 database with links, when the M11 migration runs, then
each link gets `changeSeq` equal to its `id`, each clock equal to its
`savedAt`, and no `deletedAt`. The `link` table has an index on
(`accountId`, `changeSeq`). An M8 cursor lists the same links after the
migration as before it. Proof: test that applies the M8 migrations, saves
links, and then applies M11.

### `update`

`update` takes a list of link states (`LinkStateData`: the link, its four
clocks, and `deletedAt`) and returns the merged state for each, in request order.
It takes at most 100 states, like `save`.

**M11-AC5.** Given a stored link, when a client calls `update` with a state
that has a later clock for a field, then the stored row takes that field and
its clock, gets a new `changeSeq`, and the result holds the merged state.
A state that changes nothing leaves the row and its `changeSeq` as they are.
Proof: test.

**M11-AC6.** Given no stored link for a key, when `update` gets a state for
it, then the server stores the state as it is, also a tombstone, and returns
it. So a delete from a client that the server never saw is not lost.
Proof: test.

**M11-AC7.** Given a stored link, when `update` gets a tombstone for it, then
the row becomes a tombstone (M11-AC2). `list` and `find` no longer return it,
and `changes` returns the tombstone. Proof: test.

**M11-AC8.** Given more than 100 states, a state that `atode_core` rejects, or
a clock or `deletedAt` before the link's `savedAt`, when `update` runs, then
it throws `InvalidUpdateRequest` with a message and changes nothing. A clock,
`deletedAt`, or `savedAt` more than 5 minutes after the server's clock is
set to the server's clock before the merge, so a client with a fast clock
cannot win every later merge. A clock or `deletedAt` is never set before a
`savedAt` that stays: then it gets that `savedAt`. `save` sets a `savedAt`
more than 5 minutes after the server's clock to the server's clock too,
because `savedAt` is a merge clock since M11. Proof: test.

**M11-AC9.** Given two accounts, when one account's client sends `update` for a
normalized url that the other account also has, then only the first account's
row changes. Proof: test.

### `changes`

**M11-AC10.** Given stored links, changes, and tombstones, when a client calls
`changes` with a cursor and a limit, then it gets the states with a
`changeSeq` after the cursor, in `changeSeq` order, tombstones included,
at most `limit`, with the next cursor and `hasMore`. A link that changed
twice comes once, at its last position. The cursor is the same kind as the
`list` cursor, and the limit and cursor checks of M4-AC11 apply. Proof:
test.

**M11-AC11.** Given a client that deleted a link, when another client pulls
`changes` from no cursor (a reset), then it gets the tombstone, not the live
link. When that client then sends `update` with its old live state (saved
before the delete), the link stays deleted. Proof: test, and E2E.

### `list` and `save` stay compatible

The extension 0.2.0 and 0.3.0, and any client of the M8 API, keep working.
Neither method changes its parameters or result types.

**M11-AC12.** Given a link that changed after a cursor, when a client calls
`list` with that cursor, then the link comes again, with its new values.
`list` reads the change feed (`changeSeq`), not the insert order, and skips
tombstones. An old client saves the link again, which changes nothing for
it (M2-AC2). Proof: test.

**M11-AC13.** Given a tombstone, when `save` gets a link with that key, then
the link comes back as new (`created: true`, every clock equal to its
`savedAt`) only when its `savedAt` is later than `deletedAt` (M11-AC2).
Otherwise the result is not created and holds the stored link, and the
row stays a tombstone. Proof: test.

## Client

**M11-AC14.** Given `ServerpodSyncBackend` and a running server, when a client
calls `pushStates` and then `pullChanges`, then `pushStates` returns the
merged states and sends at most 100 states and at most 256 KiB in each
`update` call, and `pullChanges` returns one page of changed states, with
tombstones. `pullAllChanges(backend, since:)` in `atode_sync` follows the
pages and returns every changed state once, and the last cursor. Proof: test over HTTP against the real
server, and a unit test of the batching on the VM and in Chrome.

## Extension

The worker records each local change with its time. Sync state
(`atode.sync.v1`) gets `changes`: for each normalized url with an unsent
change, the clocks of the changed fields, and for a delete, the deleted
link and `deletedAt`. A new link still joins `pending` (M5-AC4).

**M11-AC15.** Given sync settings, when the user marks a link read or unread,
archives it, or deletes it in the popup, then the change and its time join
`changes`, and a sync starts. Two changes of one field before a sync keep
the later one. A delete replaces the earlier changes of that link. A new
save of a link replaces an unsent delete of it. The popup records the change
after its store write, inside one lock that it shares with the sync, and
replies after the record. Proof: unit test.

Since #38 the sync after a popup change waits 2 s for more changes, at most
10 s (GH38-AC10).

**M11-AC16.** Given links to push and changes, when a sync runs, then the
worker sends one state for each key with `pushStates`: the local link with
its changed clocks, and `savedAt` for each clock that did not change, or the
tombstone for a delete. It applies each merged state to the local store,
removes the sent keys and changes, and then pulls with `pullChanges` from the
stored cursor. Proof: unit test with a fake backend.

**M11-AC17.** Given a pulled or merged state, when the worker applies it,
then for a key with no unsent local work (no new link to push, no change, no
delete), the server's state replaces the local link, or a tombstone deletes
it. The server has merged it already. For a key with unsent local work, the
worker merges the local state with `mergeLinkStates`: the local clocks are the
recorded change times, and `savedAt` for a field that did not change. So a
field with a later local change keeps the local value, and a tombstone keeps a
link that was saved again after the delete. A local link saved after an
unsent local delete wins over that delete too. A live state for a key with no
local link creates it. The worker applies each state inside the lock of
M11-AC15, so a popup change is never lost between the read of the local link
and the write. This replaces the M5-AC3 rule that a pulled link with a stored
key leaves the local link unchanged. Proof: unit test.

**M11-AC18.** Given a server URL change (M5-AC4), when the state resets, then
every local link is pushed as a state with `pushStates`, so a link that was
deleted on the server stays deleted (M11-AC11). A sync state stored before
M11 has no `changes`, because those versions kept read and archive changes
only in the extension. The first run of 0.4.0 then pushes every local link
once with the same server URL, so the server merges those fields and does
not replace them. Proof: unit test, and E2E.

**M11-AC19.** Given the build, then the manifest has version `0.4.0`, and the
zip is `build/atode-chrome-extension-0.4.0.zip`. The permissions do not
change. The extension 0.4.0 needs a server with `update` and `changes`. A
server without them fails the sync with "the server answered with error
404" or a similar status; local saves still work. Proof: `extension_build.py`
tests.

## End to end

**M11-AC20.** Given a fresh Chrome profile with the built extension, a real
server, and its Postgres in Docker, when the E2E runs, then:

1. a link marked read and then archived in the popup is read and archived in
   the server's `changes`;
2. a link that another client marks read, tags, and favorites through
   `update` shows as read in the popup after the popup opens, and the
   local store holds the tags and the favorite flag;
3. a link deleted in the popup is a tombstone in `changes`;
4. a link that another client deletes through `update` leaves the popup;
5. after the deleted links are written back into the extension's store (a
   client that missed the deletes) and sync is turned off and on again (a
   reset, as M5-AC5 and M11-AC18 describe), the deleted links stay deleted
   on the server and leave the extension again.

Proof: local E2E (`mise run e2e`).

**M11-AC21.** Given the deployed server, when `mise run e2e:deployed` runs,
then the M5 and M11 E2E scenarios pass against `https://atode-hdd.exe.xyz`,
and `mise run smoke` passes. Proof: E2E and smoke output in the release
notes.

## Notes for the web app (#12)

The link API stays backward compatible. What changes for a client of it:

- `list` now returns a link again after it changes (M11-AC12). Treat a
  link you already have as an update, not a duplicate. `list` never
  returns deleted links, but it cannot tell you that one was deleted. To
  show deletes, use `changes`.
- `changes(cursor, limit)` returns `ChangePage` with `states`
  (`List<LinkStateData>`), `cursor`, and `hasMore`. A `LinkStateData` has `link`
  (`LinkData`), `readChangedAt`, `archivedChangedAt`, `tagsChangedAt`,
  `favoriteChangedAt`, and `deletedAt` (null for a live link). The cursor
  works with `list` too.
- `update(states)` writes changes and deletes. Send the full `LinkStateData`,
  with a new clock (now, in UTC) on each field you changed and the old
  clock on the others. To delete, set `deletedAt` to now. Use the merged
  states that it returns.
- The merge function is `mergeLinkStates` in `atode_sync`, on its
  `LinkState` type. Use it rather than writing your own rule.
- Limits: `update` takes at most 100 states, and refuses with
  `InvalidUpdateRequest` a state that `atode_core` rejects or a clock or
  `deletedAt` before `savedAt`. A time more than 5 minutes after the server's
  clock is set to the server's clock (M11-AC8). `changes` takes a limit from
  1 to 500, and refuses a bad limit or cursor with `InvalidListRequest`
  (M11-AC10).
- The link endpoint still takes a bearer token. A web session can only read:
  `PostgresLinkStore.reader` (M10-AC6) has no client id, and its writes throw.
  It can read changes with `feed(includeDeleted: true)`. A write from the web
  app needs a client id, which is a decision for #12.

## Security and limits

The clocks come from client clocks, which can be wrong. A slow clock loses
merges it should win. The server limits a fast clock (M11-AC8). Tombstones
stay forever; purging them is a later issue. A tombstone keeps the url and
title of the deleted link, so "delete" in Atode removes the link from every
client but not from the server's database.

The merge does not always give the same result in every order when the
states come from different saves of one link. A live state from the first
save that arrives after a save again keeps the first `savedAt`. Then an old
tombstone that arrives later still can delete the link again. This needs two
clients that were offline across a delete and a save again. A later issue
can make a live state saved after a `deletedAt` win as a whole.

Every write to the `link` table takes one advisory lock for all accounts, so
the change feed positions commit in order. A large `update` after a reset
holds it for about one database round trip for each state.

## Out of scope

Title edits, purging tombstones, sync on a timer, a tag or favorite editor in
the extension, and server-side URL normalization.
