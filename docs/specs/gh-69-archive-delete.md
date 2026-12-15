# GH-69 spec: archive first, then delete one or many archived links

Issue: [#69](https://github.com/NakamaDevs/atode/issues/69). The owner
asked for it on 2026-12-14.

Releases, one at a time: `server-v` (with the web app in its image),
`web-v`, `chrome-extension-v`, `cli-v`, `mcp-v`, `desktop-v`, `mobile-v`.

## Goal

A link is always archived first. A user can then delete archived links, one
at a time or many at once, from an archive view. A delete asks for
confirmation, says how many links it deletes, and cannot be undone. It is a
tombstone that every other client receives at its next sync. No client and
no server path runs SQL `DELETE` on a link.

## What exists today

Read on `main` at `3a52296` on 2026-12-14.

- **Server.** `link.update(states)` takes at most 100 states
  (`LinkEndpoint.maxUpdateBatch`). A state with `deletedAt` is a tombstone.
  `PostgresLinkStore.mergeAll` merges it into the row and keeps the row,
  with `deletedAt` set (M11). `link.changes` gives tombstones to the other
  clients. Every `link.*` call needs an API token or a device session.
- **Web app.** It shows the newest 500 links read-only
  (`account.recentLinks`, M10-AC6). It signs in with a web session cookie,
  so it cannot call `link.update`. It has no archive or delete action.
- **Chrome extension.** The popup has `Archive` and `Delete` for each
  live link (`popup_view.dart`). `Delete` removes a live link in one step.
- **CLI and desktop.** `AtodeService.archive` archives. `LinkSync.deleteLocal`
  exists, but nothing calls it. The desktop app has an `Archived` tab with
  no actions.
- **MCP.** `set_link_state` sets read, unread, or archived. No delete tool.
- **Mobile app.** One list of all links, archived ones included. No
  archive or delete action.
- **Store cost.** `StorageAreaLinkStore.delete` reads and writes the whole
  stored map for each link, and `LinkSyncer.recordDelete` writes the sync
  state once for each link. A delete of 1,000 links in a loop is 2,000
  full writes.

## Scope and non-goals

In scope: the rule "archive first", the archive views, single and bulk
delete in the web, desktop, and mobile apps, `atode delete` in the CLI,
and the popup change in the Chrome extension.

Not in scope:

- An undo after delete. The confirmation says that it cannot be undone.
- An archive action in the web app and the mobile app. They get links into
  the archive from the other clients. A later issue can add it.
- A purge of tombstone rows on the server.
- A delete tool in the MCP server (decision 7).

## Decisions

1. **Archive first is a client rule.** Every client deletes only archived
   links: the UI offers delete only in the archive view, and the client
   library (`LinkSyncer.deleteArchived`, `AtodeService.deleteArchived`)
   skips a link that is not archived. The server still takes a tombstone of
   a live link in `link.update`. Released clients of 0.4.x and older send
   one, and two clients can see the archive at different times. So the
   sync protocol does not change.
2. **The web app deletes through a session endpoint.** The web app has no
   API token, so it cannot call `link.update`. The new
   `account.deleteArchivedLinks(normalizedUrls)` makes the tombstones on
   the server, and gives them to `PostgresLinkStore.mergeAll`, the same
   merge as `link.update`. It takes at most 100 keys
   (`LinkEndpoint.maxUpdateBatch`). It skips a key that is missing, live,
   or already deleted, and returns the keys that it deleted. The tombstone
   time is the server time.
3. **The web archive view reads with `account.archivedPage(cursor,
   limit)` (GH69-AC18).** The order is `archivedAt` newest first, then
   the row id newest first. The cursor holds the `archivedAt` time in
   microseconds and the row id of the last link of a page, so a delete
   or a new archive between two pages skips and repeats no row. The
   limit is 1 to 500. The view reads the first page, and "Show more"
   reads the next one. "Select all" selects the links that the view
   shows. The index `link_account_archived_at_idx` (`accountId`,
   `archivedAt`, `id`) keeps each page under 1 ms with 142,000 archived
   links. `account.archivedLinks(offset, limit)` stays for web builds
   from before 0.6.0; the web app no longer calls it.
4. **Bulk delete sends batches of 100.** The web app sends
   `deleteArchivedLinks` calls of 100 keys, one after the other: 10 calls
   for 1,000 links. The other clients record all tombstones in one state
   write and push them through the normal sync, which already sends
   batches of 100 (`pushChunk`). The exe.dev proxy lets a first burst of
   10 to 30 POSTs through (`docs/deployment.md`), and the clients already
   back off after a `429` (GH-38).
5. **One write for many deletes.** `StorageAreaLinkStore.deleteAll(keys)`
   removes many links with one read and one write.
   `LinkSyncer.deleteArchived(keys)` holds the store lock, deletes the
   archived links with `deleteAll`, records all tombstones in one state
   write, and starts one sync. The CLI store already has `apply(remove:)`.
6. **Confirmation text.** "Delete 1 archived link?" or "Delete N archived
   links?", then "This cannot be undone." The buttons are "Delete" and
   "Cancel". The count is the number of selected archived links.
7. **No delete tool in MCP.** An MCP tool call comes from a model, and the
   user sees no confirmation dialog in the client of the tool. A delete
   cannot be undone, so it stays in the apps and the CLI, where a person
   asks for it. The MCP server keeps `set_link_state` with `archived`.
8. **CLI.** `atode delete <ref-or-url>...` deletes archived links only. It
   refuses the whole command, and changes nothing, when one argument names
   a link that is not archived: "<ref> is not archived. Archive it first:
   atode archive <ref>". The CLI asks no question, like the other CLI
   commands. The person who types the command is the confirmation.
9. **Mobile.** The main list shows live links only. An "Archived" button
   opens the archive screen with single delete, selection, "Select all",
   and bulk delete. The controller uses `LinkSyncer.deleteArchived`, the
   same as for one link.
10. **Chrome extension.** The popup shows only `Archive`. The worker
    command `delete` refuses a link that is not archived, so an old popup
    page that is still open cannot delete a live link.
11. **Desktop.** The `Archived` tab has a `Delete` button on each row, a
    check box on each row, "Select all", and "Delete selected".

## Acceptance criteria

### Shared library

```gherkin
Scenario: GH69-AC1 Delete only archived links, with one store write
  Given a store with 3 archived links and 1 live link
  When LinkSyncer.deleteArchived gets the 4 keys
  Then the 3 archived links are gone from the store
  And the live link stays
  And the store and the sync state are each written once
  And the sync state holds 3 tombstones
  And it returns 3
```

```gherkin
Scenario: GH69-AC2 Push the tombstones of a large archive in batches
  Given 1,000 archived links that the server has
  When the user deletes all of them and the client syncs
  Then the client sends 10 link.update calls of 100 tombstones
  And the server has 1,000 rows with deletedAt set
```

### Server

```gherkin
Scenario: GH69-AC3 List the archived links of the web session
  Given an account with 3 archived links, 2 live links, and 1 deleted link
  When the web app calls account.archivedLinks(0, 500)
  Then it gets the 3 archived links, newest savedAt first
  And a limit below 1 or above 500, or an offset below 0, gives InvalidListRequest
```

```gherkin
Scenario: GH69-AC4 Delete archived links from the web session
  Given an account with 2 archived links, 1 live link, and 1 deleted link
  When the web app calls account.deleteArchivedLinks with the 4 keys and 1 unknown key
  Then it returns the 2 archived keys
  And the 2 rows stay with deletedAt set and a new changeSeq
  And the live link and the deleted link do not change
  And link.changes gives the 2 tombstones to a client of the account
```

```gherkin
Scenario: GH69-AC5 Refuse a bad delete request
  Given a request with no web session, or with 101 keys
  When it calls account.deleteArchivedLinks
  Then the server refuses it and changes nothing
```

### Web app

```gherkin
Scenario: GH69-AC6 Delete one archived link in the web app
  Given a signed-in account with archived links
  When the user opens the archive view and selects Delete on one row
  Then the page asks "Delete 1 archived link?" and says "This cannot be undone."
  And after Delete the row is gone and the server has a tombstone for it
  And after Cancel nothing changes
```

```gherkin
Scenario: GH69-AC7 Delete many archived links in the web app
  Given a signed-in account with 1,000 archived links, all shown after "Show more"
  When the user selects all and selects "Delete selected"
  Then the page asks "Delete 1,000 archived links?"
  And after Delete it sends 10 deleteArchivedLinks calls
  And the archive view is empty
```

### CLI, desktop, and MCP

```gherkin
Scenario: GH69-AC8 Delete archived links in the CLI
  Given a profile with 2 archived links and 1 live link
  When the user runs atode delete with the 2 archived refs
  Then the 2 links are gone and the queue holds 2 tombstones
  But atode delete with the live ref fails with "is not archived. Archive it first"
  And that command changes nothing
```

```gherkin
Scenario: GH69-AC9 Delete one or many archived links in the desktop app
  Given the desktop app with archived links
  And each row of the Archived tab has Delete and a check box
  And the tab has "Select all" and "Delete selected"
  When the user deletes one row, or selects rows and selects "Delete selected"
  Then the app asks for confirmation with the count
  And after Delete the links are gone and a sync is queued
```

```gherkin
Scenario: GH69-AC10 The MCP server has no delete tool
  Given the MCP server
  When a client lists the tools
  Then no tool deletes a link
```

### Mobile app

```gherkin
Scenario: GH69-AC11 The mobile list shows live links, the archive screen shows archived links
  Given the mobile app with 2 live links and 2 archived links
  And the main list shows the 2 live links and an "Archived" button
  When the user opens the archive screen
  Then it shows the 2 archived links
```

```gherkin
Scenario: GH69-AC12 Delete one or many archived links in the mobile app
  Given the archive screen with archived links
  When the user deletes one row, or selects rows or all rows and deletes them
  Then the app asks for confirmation with the count
  And after Delete the links are gone and one sync pushes the tombstones
```

### Chrome extension

```gherkin
Scenario: GH69-AC13 The popup only archives
  Given the extension with a live link
  When the user opens the popup
  Then the row has Archive and no Delete
```

```gherkin
Scenario: GH69-AC14 The worker does not delete a live link
  Given a live link and an archived link in the extension
  When the worker gets the delete command for each
  Then it refuses the live link with "Archive the link first." and keeps it
  And it deletes the archived link and records its tombstone
```

### End to end

```gherkin
Scenario: GH69-AC15 A second client drops the deleted links
  Given a local server, client A, and client B of one account
  And client A archived 3 links, and client B synced them
  When client A deletes 1 archived link, then the other 2 in one bulk delete
  And client B syncs
  Then client B has none of the 3 links
  And the server still has the 3 rows, with deletedAt set
```

### Against production and on a phone (added after the release)

The release left two gaps: the web delete was not checked against
production, and the mobile delete was checked only with widget tests.

Decisions:

1. The deployed run signs in to the web app with a web session of the
   synthetic test account (00000000-0000-4000-8000-000000006101).
   `scripts/e2e-deployed.sh` makes a random session value, stores only its
   SHA-256 hash in `web_session`, and gives the value to the E2E in
   `ATODE_E2E_WEB_SESSION`, as it does with the token. The leak check
   covers the value. The account delete at the end removes the session
   (`onDelete=Cascade`), and the check of rows that are left counts it.
2. A scenario never writes SQL to production. Locally, the scenario makes
   the session with `server.sql()`, so the same steps run in both modes.
3. The run deletes 121 archived links: 1 alone, then 120 in one bulk
   delete, which is two `deleteArchivedLinks` calls of at most 100. The
   local GH69-AC15 keeps the large case of 1,001 links.
4. The mobile check runs in `mise run mobile:e2e:sync ios`: the simulator
   boots with `xcrun simctl boot`, which opens no window, and Maestro taps
   the labels of the archive screen.

```gherkin
Scenario: GH69-AC16 The web app deletes archived links on the deployed server
  Given the deployed server and the synthetic test account with a web session
  And another client archived 121 links and 1 live link of that account
  When the web app deletes 1 archived link, then the other 120 in one bulk delete
  Then the CLI as a second client syncs and has only the live link
  And the server has 121 tombstones of the run
  And no evidence file holds the token or the session value
```

Proof: `mise run e2e:deployed`, and the same scenario in `mise run e2e`.

```gherkin
Scenario: GH69-AC17 The mobile app deletes archived links on the iOS simulator
  Given the mobile app on the iOS simulator, synced with a local server
  And another client archived 3 links of the account
  When the app deletes 1 archived link, then the other 2 with Select all
  Then the archive screen shows "No archived links."
  And the server has 3 tombstones of the run
```

```gherkin
Scenario: GH69-AC18 The web archive reads one page at a time and skips no row
  Given an account with 142,000 archived links
  When the person opens the archive in the web app
  Then the app reads only the first 500 links with archivedPage, newest archive first
  And "Show more" reads the next 500 after the cursor of the last page
  And a link that is deleted or archived between two pages makes no other link skip or repeat
  And the cursor holds the archive time to the microsecond and the row id, so equal times keep one order
```

Proof: `mise run mobile:e2e:sync ios`, headless.
