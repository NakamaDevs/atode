# GH-108 spec: the apps stay fast with hundreds of thousands of links

Issue: [#108](https://github.com/NakamaDevs/atode/issues/108).
Builds on [gh-77-scale.md](gh-77-scale.md) (bucket files, the list cache),
[gh-97-desktop-search.md](gh-97-desktop-search.md), and
[gh-99-web-search.md](gh-99-web-search.md).
Research: [PowerSync with Serverpod](../research/powersync-serverpod.md).

## Goal

A person with 300,000 links opens the app, scrolls anywhere, and comes back
to the same place. The app holds only the rows near the screen. Search,
filters, and type-ahead come later, on top of this.

## What the profile showed

Synthetic links with about 1 KiB of `customAttributes`. MacBook, Apple M1
Max. "Compiled" is `dart compile exe` of
`packages/atode_local_io/tool/list_scale.dart`.

### Finding 1: a far scroll builds every row that it passes

The lists of the desktop and mobile apps used `ListView.builder` and
`ListView.separated`. They are lazy, as `UITableView` and `RecyclerView` are.
But the rows had no fixed height. Then Flutter must lay out each row between
the old and the new position to find the new position. It does that in one
frame, and it keeps those rows until the frame ends.

- Desktop, debug build, headless: a jump over 2,000 rows was one frame of
  14.4 s, with 857 MiB more memory.
- An installed desktop app 0.3.0 with a large library showed the same
  pattern: one frame that did not end, one full CPU core, and 14.4 GB of
  memory. The stack had a repeated build recursion. Its trigger was not
  observed, so the link to this finding is probable, not proved.

### Finding 2: the data layer holds and reads the full library

| Step, compiled | 150,000 links | 300,000 links | 300,000, no attributes |
|---|---|---|---|
| First list of every link | 4,871 ms | 9,840 ms | 3,200 ms |
| Mark one link read, and list | 89 ms | 189 ms | 157 ms |
| Sync page: find 500 stored links | 1,171 ms | 2,359 ms | 825 ms |
| Sync page: write 500 links | 94 ms | 99 ms | 80 ms |
| List after that sync page | 4,239 ms | 8,205 ms | 2,715 ms |
| Peak memory | 818 MiB | 1,667 MiB | 465 MiB |

- The work runs on the UI isolate, so the window does not answer during it.
- A sync page of 500 links touches almost each of the 256 bucket files. So
  one page makes the next list read the full library again.
- `find` of 500 stored links reads and decodes full bucket files. During an
  import, each link changes two times, so each page pays this.

### Finding 3: the web app does not break, but it stops at the newest links

It reads the newest 500 links with `account.recentLinks`. Older links show
only through a search. "Show more" adds rows to the page and never removes
them.

## Decisions

### The source of the pages

1. **The desktop and mobile apps keep the full local copy and page from
   it.** The app must work with no network (GH30-AC8), and users keep their
   data by default and by design (#86). A page from the server would need
   the network for each scroll.
2. **The web app pages from the server**, with the cursor of
   `account.findLinks` (#99). A web page has no local copy.

### The local store: options

| | Catalog on the bucket files | Own SQLite (`sqlite3` or drift) | PowerSync |
|---|---|---|---|
| First page and a far page, 300,000 links | 68 ms with the open of the index, and 4.5 ms | 0.8 ms and 3.8 ms (prototype) | SQLite, so the same class |
| Offline title search, 300,000 links | Reads the files | 121 ms scan (prototype); FTS5 possible | As SQLite |
| New dependency | None | `sqlite3` with native code and build hooks | SDK, `sqlite3`, and a service |
| CLI, one file from `dart compile exe` | Works | **Refused: no build hooks** | **Refused** |
| Move of the stored library | None; the index can be deleted at any time | Each client, and the CLI, MCP server, and desktop app together | The same, and a full new sync |
| Server and VM | No change | No change | New service, storage, `wal_level=logical`, a slot, JWTs |
| Merge rules, change feed, mirror | No change | No change | New upload endpoints; the feed goes; the mirror needs new steps |
| Web | Not used | Possible with wasm and OPFS | Beta |

The SQLite numbers come from a prototype with Python's `sqlite3` and one
index on state and time, not from a Dart client.

3. **Recommendation: the catalog on the bucket files, now.** It removes the
   cost that breaks the apps, with no new dependency, no move of the stored
   library, and no change of the CLI release.
4. **PowerSync: not now.** It is a good product with an official Serverpod
   guide. But it solves a problem that Atode already solved, the sync, and it
   needs owner-approved changes on the VM. Its production start point is
   6 GiB of memory; the VM has 4 GB.
5. **SQLite stays open.** It is the better base for offline type-ahead. The
   cost is the release of the CLI as a folder (`dart build cli`) and one
   move of each library. The search issue decides it. The interface of
   Decision 6 hides the store, so that change does not touch the screens.

### The catalog

6. **`PagedLinkStore` in `atode_local`.** It gives an immutable
   `LinkSnapshot` of one view: live, unread, read, or archived. A snapshot
   has a length, reads a range of rows, and finds the index of an anchor.
7. **A compact index, not links.** For each link the catalog keeps the saved
   time, a hash of the key, the state, and the place of its line: the bucket,
   the offset, and the length. This is at most 32 bytes a link, so about
   10 MB for 300,000. A page reads only its lines.
8. **The order is the order of `compareForList`.** Links with one saved time
   are in the order of their keys.
9. **The first index is made in background isolates.** The UI isolate never
   decodes the full library.
10. **The index is kept in the file `links.index`.** At a start, the catalog
    compares the size and the time of each bucket file with the index. It
    reads only the files that changed, and only the new lines when the file
    grew. A missing or damaged index file is made again. It holds no URL and
    no title.
11. **A read checks the line.** When another program made a bucket file
    small again, the old place can hold another link. The read compares the
    key hash, and reads the bucket again when it is different.
12. **The storage area finds a key without a decode of the file.** It keeps
    the place of each key, so `getMany` reads only the lines that it needs.
    The first use of a bucket file in a process still scans it for its keys.
    So the first sync page after a start costs more: about 0.4 s with
    150,000 links and 0.6 s with 300,000, one time.

### The list

13. **Each row of a list has one height**, from a prototype row with the
    tallest content. It follows the text size of the system. On the phone, a
    title of one line is in the middle of a row with room for two.
14. **The list has the length of the view, and the rows load by index.** So
    the scrollbar is correct and a far jump is possible. A row that is not
    loaded shows an empty placeholder of the same height.
15. **Page size 100, with one page of prefetch on each side.** The app keeps
    at most 10 pages, 1,000 links, and drops the page that is farthest away.
16. **A sync does not move the rows.** A snapshot does not change. When a new
    one comes, the app finds the first visible link in it and keeps that link
    at the same pixel. At the top of the list, the list stays at the top, so
    new links show.
17. **While a sync runs, the list reads a new snapshot every two
    seconds.** Before, a first sync showed no link until its end.

### The scroll position

18. **The anchor is the first visible link, its saved time, and the pixel
    offset in it**, with the query of the list. When the link is gone, the
    anchor is the next link in the order.
19. **The anchor stays on the device.** The desktop and mobile apps keep it
    with their settings, and the web app in `sessionStorage`. Each view has
    its own anchor. It is written 500 ms after the last scroll.
20. **No sync of the anchor.** Each device has a different screen and a
    different task, and a write to the server for each scroll costs more than
    it gives. A "continue on another device" feature needs its own issue.

### Web

21. **Windowed rows with spacers.** The rows of the main list have one
    height. The page holds the visible rows and 1,000 px above and below, in
    steps of 10 rows. Two spacers hold the other height. Rows are keyed by
    link, so the browser keeps an element that stays in the window. This is
    the method of Keikaku decision 0009, without its estimated heights.
22. **A spacer is an empty `svg` with a `height` attribute.** The Content
    Security Policy of the server refuses a `style` attribute, and it stays
    as it is.
23. **A full page loads ahead.** The next page of 100 links loads when the
    window is less than 100 rows from the last known row. The server cursor
    is the saved time and the key of a link, so new links do not move it.
24. **The page table keeps the cursor, the last link, and the size of each
    page.** It keeps the links of at most 10 pages. A page that comes back
    on the screen loads again, from its cursor to its last link. So a new
    link makes the first page longer, and no link is missing or shows two
    times. A reload restores the page table and the place. A sign-out
    removes them.
25. **Search results and the archive keep "Show more"** (GH99-AC7,
    GH69-AC18). They can take the same window later.
26. **Accepted limits.** The find command of the browser sees only the rows
    in the window. The scrollbar shows the known pages, not the full list,
    because the server gives no count.
27. **A server with no `account.findLinks` gives the newest 500 links**, as
    before. So the web app does not need the server deploy to work, and it
    uses the pages when the server has them.

## Steps

1. One row height in the desktop and mobile lists. It can ship alone.
2. The catalog, the paged store, and the direct reads.
3. The window and the anchor, then the mobile and desktop screens.
4. The web list.
5. The numbers after the change, for each client, in `evidence/`.

## Acceptance criteria

```gherkin
Scenario: GH108-AC1 A far scroll builds only the rows near its end
  Given a list with 150,000 links
  When the list jumps from the top to the end in one frame
  Then it shows the last link
  And it builds fewer than 60 rows
```

```gherkin
Scenario: GH108-AC2 The pages give the list of before
  Given links in each state, some with one saved time
  When the store reads a view page by page
  Then the pages hold the links of LinkStore.list for that view, in the same order
```

```gherkin
Scenario: GH108-AC3 A snapshot does not change
  Given a snapshot of the unread links
  When a sync adds, changes, and deletes links
  Then the snapshot has the same length and the same order
  And a new snapshot has the changes
```

```gherkin
Scenario: GH108-AC4 A start reads only what changed
  Given a library with a stored index
  When another program saves one link, and the app starts again
  Then the catalog reads the new lines of one bucket file
  And the new link is in its place in the list
```

```gherkin
Scenario: GH108-AC5 A damaged or missing index is made again
  Given a library whose links.index is missing, cut short, or of another version
  When the app starts
  Then the list is complete, and the file links.index is valid
```

```gherkin
Scenario: GH108-AC6 A bucket file that got small again gives the right links
  Given an open snapshot
  When another program writes a bucket file again with one line for each key
  Then each row of the snapshot still shows its own link
```

```gherkin
Scenario: GH108-AC7 The budgets with 150,000 links
  Given 150,000 synthetic links with attributes and a stored index
  When the compiled scale tool opens the library
  Then the first page shows in less than 500 ms
  And a page at any place takes less than 16 ms at the median
  And after the first sync page, a page of 500 stored links with a new snapshot takes less than 250 ms at the median of five, without the disk flushes
  And the process uses less than 200 MiB
```

```gherkin
Scenario: GH108-AC8 The app holds only the pages near the screen
  Given a list with 150,000 links
  When the person scrolls through 5,000 rows
  Then the app never holds more than 1,000 links
```

```gherkin
Scenario: GH108-AC9 New links do not move the rows
  Given a person who reads in the middle of the list
  When a sync adds 50 newer links
  Then the first visible link is the same, at the same pixel
```

```gherkin
Scenario: GH108-AC10 The list opens where the person left it
  Given a person who scrolled to a link and closed the app
  When the app starts again
  Then that link is the first visible link, at the same pixel
```

```gherkin
Scenario: GH108-AC11 The link of the anchor is gone
  Given a stored anchor whose link was deleted
  When the app starts
  Then the first visible link is the next link in the order
```

```gherkin
Scenario: GH108-AC12 The web list loads pages and keeps a window
  Given a signed-in web app and an account with 5,000 links
  When the person scrolls to the end
  Then each page loads before the person reaches it
  And the list never has more than 100 rows in the page
```

```gherkin
Scenario: GH108-AC13 The web list restores its place
  Given a person who scrolled to link 3,000
  When the person reloads the page
  Then that link is the first visible link, at the same pixel
```

## Not in scope

- Search, filters, and type-ahead. An offline search still reads every link.
- `atode list` and `atode search` in the CLI (#95).
- Any server, database, or VM change.
