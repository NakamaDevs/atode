# GH-76 spec: a Chrome extension store for 150,000 links

Issue: [#76](https://github.com/NakamaDevs/atode/issues/76). Release:
`chrome-extension-v0.12.0`. The #41 import of the owner's GoodLinks library
(148,120 links) waits for this release.

> **Replaced for the Chrome extension.** Since extension 0.13.0 the
> extension keeps no link library (owner decision of 2026-12-15, spec
> `gh-77-scale.md`, Part 4). GH76-AC1, AC7, and AC8 applied to extension
> 0.12.0 only. The keyed store and the page writes of the sync
> (GH76-AC2 to AC6, AC9) stay: the phone app uses them.

## Goal

The Chrome extension keeps a library of 150,000 links with GoodLinks
`customAttributes`, and syncs it from the server in reasonable time. A
change of one link stays fast at that size.

## What exists today

Read on `main` at `198e199` on 2026-12-15.

- `StorageAreaLinkStore` (`packages/atode_local`) keeps every link under one
  key, `atode.links.v1`. Each save, change, or delete reads and writes the
  whole map.
- The manifest asks for `storage`, not `unlimitedStorage`, so Chrome limits
  `chrome.storage.local` to 10 MiB (`QUOTA_BYTES`).
- A pull applies each pulled state alone (`LinkSyncer._apply`): one store
  read and one store write for each link.

## Measurements

Headless Chrome, the extension of `main`, 150,000 synthetic links of 1,354
bytes each with a `goodlinks` namespace (fields and one highlight).

| Store | Write all | Change one link | Read all |
|---|---|---|---|
| One value, no `unlimitedStorage` | refused: `Resource::kQuotaBytes quota exceeded` | — | — |
| One value, with `unlimitedStorage` (207,416,685 bytes) | 12.1 s | 13.7 s | — |
| One key for each link (208,466,670 bytes), pages of 500 | 10.6 s | 34 ms | 3.7 s (`get(null)`); key list 280 ms (`getKeys`) |

A pull of 148,120 links with one write for each link takes 148,120 whole-map
writes with one value, and about 84 minutes at 34 ms with one key for each
link. Both are too slow.

## Decisions

1. **`unlimitedStorage`.** The manifest asks for it. Chrome shows no install
   warning for it (checked with
   `chrome.management.getPermissionWarningsByManifest`).
2. **One key for each link in the extension.** A new `KeyedLinkStore` keeps
   each link under `atode.link/<normalizedUrl>`, with the `Link.toJson`
   value. It needs a `KeyedStorageArea`: read many keys, read every key with
   a prefix, write many keys, and remove many keys in one call each.
3. **Migration.** The first call of a `KeyedLinkStore` moves the links of
   `atode.links.v1` to their own keys, in writes of 500, and then removes
   `atode.links.v1`. Every other call waits for it. An entry that
   `Link.fromJson` rejects moves as it is, so a later fix can still read it
   (M3-AC3). If the worker stops before the end, the next start moves the
   links again: the old value is still there and nothing changed meanwhile.
4. **Batches.** A `BatchLinkStore` has `findAll(keys)` and
   `writeAll(put:, remove:)`. `KeyedLinkStore` and `StorageAreaLinkStore`
   have both. `StorageAreaLinkStore` does one read and at most one write for
   a batch. `LinkSyncer` uses them when the store has them: it reads the
   local links of a push and applies pulled or merged states in batches of
   500, each with one read of the sync state, one store read, at most one
   store write, and at most one sync state write. A store without batches
   keeps the old path.
5. **Same merge.** A batch applies each state as `_apply` does today: a key
   with no unsent local work takes the server's state, and a key with
   unsent work merges it. A batch runs inside the store lock.
6. **One page at a time.** The sync applies each pulled page when it comes,
   and then saves the cursor of that page. A first sync of 150,000 links
   reads 300 pages: about 5 minutes with the call pacer of GH-38. Before,
   it applied nothing until the last page came, and a worker that stopped
   in that time lost every page. Now the next sync continues after the
   last saved page. A key in two pages takes the later page, as before.
7. **The other apps.** The mobile app keeps `StorageAreaLinkStore` in one
   file, and gets the batches of decision 4. A per-key store for mobile is
   follow-up work. The CLI has its own store and does not change.

## Out of scope

- A store for the mobile app with one record for each link.
- An index for the popup: the popup reads every link when it opens (3.7 s at
  150,000 links of 1,354 bytes).

## Acceptance criteria

```gherkin
Scenario: GH76-AC1 The manifest asks for unlimitedStorage with no new warning
  Given the built extension
  When the build check reads the manifest
  Then the permissions are storage, unlimitedStorage, alarms, contextMenus, activeTab, and identity
  And Chrome gives the same install warnings for it as for the manifest without unlimitedStorage
```

```gherkin
Scenario: GH76-AC2 The keyed store keeps each link under its own key
  Given an empty keyed storage area
  When a KeyedLinkStore saves, changes, finds, lists, and deletes links
  Then it behaves as StorageAreaLinkStore does
  And each link is under the key atode.link/ and its normalized url
  And a change of one link writes only that key
```

```gherkin
Scenario: GH76-AC3 The keyed store moves the old single value once
  Given atode.links.v1 holds 1,001 links and 1 entry that Link.fromJson rejects
  When a KeyedLinkStore lists the links
  Then it lists the 1,001 links
  And the area has 1,002 link keys in writes of at most 500
  And atode.links.v1 is gone
  And a second KeyedLinkStore lists the same 1,001 links with no write
```

```gherkin
Scenario: GH76-AC4 A batch reads and writes the store once
  Given a StorageAreaLinkStore and a KeyedLinkStore with 3 links each
  When writeAll puts 2 links and removes 1
  And findAll reads 4 keys
  Then StorageAreaLinkStore did at most one read and one write for writeAll
  And KeyedLinkStore did one set call and one remove call for writeAll
  And findAll returns the 3 links that are there
```

```gherkin
Scenario: GH76-AC5 A pull applies its states in batches
  Given a batch store and a server with 1,200 new links
  When the client syncs
  Then the store has the 1,200 links
  And the store got 3 batch writes
  And the sync state got at most 1 write for each batch and 1 for the cursor
```

```gherkin
Scenario: GH76-AC6 A batch keeps unsent local work
  Given a local link with an unsent read change, a local tombstone, and a link with no local work
  When a pull brings a later tag change for each
  Then the read change and the tag change are both kept
  And the tombstone stays
  And the link with no local work takes the server's state
```

```gherkin
Scenario: GH76-AC9 A stopped pull continues after the last saved page
  Given a server with 1,200 new links in pages of 500
  And the third page fails
  When the client syncs
  Then the store has the 1,000 links of the first two pages
  And the sync state holds the cursor of the second page
  And the next sync asks the server only for the pages after that cursor
  And after it the store has the 1,200 links
```

```gherkin
Scenario: GH76-AC7 The extension syncs 150,000 links with GoodLinks attributes
  Given a local server account with 150,000 links with a goodlinks namespace
  And the built extension connected to that account
  When the extension syncs
  Then chrome.storage.local has 150,000 link keys
  And a later save of one page takes less than 1 second
```

```gherkin
Scenario: GH76-AC8 An extension with the old store keeps its links after the update
  Given the extension of chrome-extension-v0.11.0 data with links in atode.links.v1
  When the new worker starts
  Then the popup lists the same links
  And atode.links.v1 is gone
```
