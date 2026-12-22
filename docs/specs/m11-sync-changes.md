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

Since [GH-111](gh-111-offline-save-merge.md), an empty field whose clock is
still the `savedAt` of its own state is not a change, so it never wins
over a field that is set.

```gherkin
Scenario: M11-AC1 Merge the fields of two live states
  Given two live states share a link key
  When they merge
  Then each field takes the value and clock of the later change
  And equal clocks prefer a set time, then a later time and true over false
  And longer tag lists win ties, then tags compare one by one
  And url, title, savedAt and source come from the earlier save
  And equal saves break ties by url, then title, then source

Scenario: M11-AC1 Respect identity and link keys
  Given a live link state
  When I merge it with itself
  Then the state stays unchanged
  And a state with a different key cannot merge with it
```

Proof: unit test, on the VM and in Chrome.

```gherkin
Scenario: M11-AC2 Apply a delete to an earlier save
  Given a tombstone has deletedAt equal to or later than a live state's savedAt
  When the states merge
  Then the tombstone wins even over field changes with later clocks

Scenario: M11-AC2 Restore a link saved after deletion
  Given the live state's savedAt is later than the tombstone's deletedAt
  When the states merge
  Then the live state wins

Scenario: M11-AC2 Combine two deletes
  Given two tombstones have the same key
  When they merge
  Then the result keeps the later deletedAt
```

Proof: unit test.

```gherkin
Scenario: M11-AC3 Merge in any order
  Given live and deleted states share one savedAt
  When I merge them in different orders
  Then every order gives the same result
```

Proof: unit test that merges every order of a set of live states, and many
random orders of a set with tombstones.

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

```gherkin
Scenario: M11-AC4 Preserve M8 feed positions
  Given an M8 database contains links
  When the M11 migration runs
  Then each link gets changeSeq equal to id, clocks equal to savedAt and no deletedAt
  And the link table has an index on (accountId, changeSeq)
  And an M8 cursor lists the same links as before
```

Proof: test that applies the M8 migrations, saves
links, and then applies M11.

### `update`

`update` takes a list of link states (`LinkStateData`: the link, its four
clocks, and `deletedAt`) and returns the merged state for each, in request order.
It takes at most 100 states, like `save`.

```gherkin
Scenario: M11-AC5 Advance the feed on change
  Given a stored link has an older field clock
  When a client sends update with a later clock for that field
  Then the row takes the field and clock and gets a new changeSeq
  And the result holds the merged state

Scenario: M11-AC5 Skip a redundant update
  Given the store has a link
  When update produces no change
  Then the row and changeSeq stay the same
```

Proof: test.

```gherkin
Scenario: M11-AC6 Store a previously unseen state
  Given the key has no stored link
  When update receives a state for it
  Then the server stores and returns the state unchanged, even for a tombstone
```

Proof: test.

```gherkin
Scenario: M11-AC7 Keep deletes in the change feed
  Given the server has a live link
  When update receives a winning tombstone for it under M11-AC2
  Then the row becomes a tombstone
  And list and find omit it while changes returns it
```

Proof: test.

```gherkin
Scenario: M11-AC8 Reject an invalid update as a whole
  Given an update has over 100 states, an invalid atode_core state or a time before savedAt
  And the time check covers field clocks and deletedAt
  When the client calls update
  Then it throws InvalidUpdateRequest with a message and changes nothing

Scenario: M11-AC8 Correct future clocks before merging
  Given a clock, deletedAt or savedAt exceeds server time by more than 5 minutes
  When the server handles update
  Then it sets that time to server time before merging
  And any field clock or deletedAt that would fall below a retained savedAt takes that savedAt

Scenario: M11-AC8 Correct a future save time
  Given savedAt exceeds server time by more than 5 minutes
  When the server handles save
  Then it sets savedAt to server time
```

Proof: test.

```gherkin
Scenario: M11-AC9 Scope updates to one account
  Given two accounts have the same normalized URL
  When a client of the first account sends update
  Then only the first account's row changes
```

Proof: test.

### `changes`

```gherkin
Scenario: M11-AC10 Page through the latest changes
  Given the store has links, changes and tombstones
  When a client calls changes with a cursor and a limit
  Then the page holds at most limit states after the cursor in changeSeq order, including tombstones
  And a link changed twice appears once at its last position
  And the result includes the next cursor and hasMore
  And the cursor uses the list format and M4-AC11 validates both cursor and limit
```

Proof: test.

```gherkin
Scenario: M11-AC11 Preserve deletes through a reset
  Given one client deleted a link
  When another client pulls changes without a cursor and sends update with its old live state
  Then the pull includes the tombstone instead of the live link
  And the link stays deleted after the update
```

Proof: test, and E2E.

### `list` and `save` stay compatible

The extension 0.2.0 and 0.3.0, and any client of the M8 API, keep working.
Neither method changes its parameters or result types.

```gherkin
Scenario: M11-AC12 Expose new values to old clients
  Given a link changed after a cursor
  When a client calls list with that cursor
  Then the link appears again with its new values
  And list uses changeSeq instead of insertion order and omits tombstones
  And saving the link again on an old client changes nothing locally (M2-AC2)
```

Proof: test.

```gherkin
Scenario: M11-AC13 Recreate a deleted link
  Given a tombstone has a given key
  When save receives that key with savedAt later than deletedAt (M11-AC2)
  Then the result has created: true and every clock equals savedAt

Scenario: M11-AC13 Ignore a stale save
  Given a tombstone has a given key
  When save receives that key with savedAt at or before deletedAt
  Then the result reports no creation and holds the stored link
  And the row stays a tombstone
```

Proof: test.

## Client

```gherkin
Scenario: M11-AC14 Exchange states through the client
  Given ServerpodSyncBackend connects to a running server
  When a client calls pushStates and then pullChanges
  Then pushStates returns merged states and sends at most 100 states and 256 KiB per update
  And pullChanges returns one page of changes including tombstones
  And pullAllChanges(backend, since:) in atode_sync follows all pages
  And it returns each changed state once and the last cursor
```

Proof: test over HTTP against the real
server, and a unit test of the batching on the VM and in Chrome.

## Extension

The worker records each local change with its time. Sync state
(`atode.sync.v1`) gets `changes`: for each normalized url with an unsent
change, the clocks of the changed fields, and for a delete, the deleted
link and `deletedAt`. A new link still joins `pending` (M5-AC4).

```gherkin
Scenario: M11-AC15 Record popup changes before replying
  Given the extension has sync settings
  When I mark a link read or unread, archive it or delete it in the popup
  Then the popup writes the store before recording the change and time in changes
  And both writes use one lock shared with sync
  And it replies after recording the change and schedules a sync

Scenario: M11-AC15 Combine pending edits
  Given the popup has pending edits
  When I edit the link again before sync
  Then the later change to a field wins
  And a delete replaces all earlier changes for that link
  And a new save replaces an unsent delete
```

Proof: unit test.

Since #38 the sync after a popup change waits 2 s for more changes, at most
10 s (GH38-AC10).

```gherkin
Scenario: M11-AC16 Send states before pulling
  Given the worker has links and changes to push
  When a sync runs
  Then pushStates sends one state per key, with a tombstone for a delete
  And live links use changed clocks and savedAt for unchanged fields
  And the worker applies each merged state locally and removes the sent keys and changes
  And it then calls pullChanges from the stored cursor
```

Proof: unit test with a fake backend.

```gherkin
Scenario: M11-AC17 Apply the server result directly to a clean key
  Given a key has no unsent save, change or delete
  When the worker applies a pulled or merged state under the M11-AC15 lock
  Then a live state replaces or creates the local link
  And a tombstone removes the link

Scenario: M11-AC17 Merge local work under the shared lock
  Given a key has unsent local work
  When the worker applies a pulled or merged state
  Then it calls mergeLinkStates with recorded change times and savedAt for unchanged fields
  And a later local field change keeps its value
  And a local save after a remote or pending local delete survives
  And the M11-AC15 lock protects popup changes between the read and write
```

M11-AC17 replaces the M5-AC3 rule that a pulled link leaves a stored key unchanged.

Proof: unit test.

```gherkin
Scenario: M11-AC18 Reset the change feed for a new server
  Given the server URL changes as in M5-AC4
  When the sync state resets
  Then pushStates sends every local link as a state
  And links deleted on the server stay deleted as in M11-AC11

Scenario: M11-AC18 Upgrade local state to 0.4.0
  Given a pre-M11 sync state has no changes and keeps read and archive changes only locally
  When 0.4.0 runs for the first time with the same server URL
  Then the worker pushes every local link once so the server merges those fields
```

Proof: unit test, and E2E.

```gherkin
Scenario: M11-AC19 Package extension version 0.4.0
  Given the M11 extension is ready
  When I build it
  Then the manifest has version 0.4.0 with unchanged permissions
  And the archive is build/atode-chrome-extension-0.4.0.zip

Scenario: M11-AC19 Keep saving against an older server
  Given extension 0.4.0 connects to a server without update and changes
  When a sync runs
  Then it fails with "the server answered with error 404" or a similar status
  And local saves still work
```

Proof: `extension_build.py` tests.

## End to end

```gherkin
Scenario: M11-AC20 Sync edits and deletes in both directions
  Given a fresh Chrome profile has the built extension and a real server with Postgres in Docker
  When the E2E changes links in the popup and through another client's update
  Then marking read and then archiving in the popup sets both fields in the server's changes
  And the local store receives another client's read state, tags and favorite flag
  And the reopened popup shows the new read state
  And a popup delete produces a tombstone in changes
  And another client's delete removes the link from the popup

Scenario: M11-AC20 Recover missed deletes on reset
  Given the E2E writes both deleted links back into the extension store to simulate missed deletes
  When it turns sync off and on again as in M5-AC5 and M11-AC18
  Then the links stay deleted on the server and disappear from the extension again
```

Proof: local E2E (`mise run e2e`).

```gherkin
Scenario: M11-AC21 Verify the deployed sync protocol
  Given the server is deployed at https://atode-hdd.exe.xyz
  When I run mise run e2e:deployed
  Then the M5 and M11 E2E scenarios pass
  And mise run smoke passes
```

Proof: E2E and smoke output in the release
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
