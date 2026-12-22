# GH-94 spec: the desktop app stays small with 150,000 links

Issue: [#94](https://github.com/NakamaDevs/atode/issues/94).
Builds on [gh-108-large-lists.md](gh-108-large-lists.md) (pages),
[gh-95-cli-large-library.md](gh-95-cli-large-library.md) (the scan of the
stored lines), and [gh-71-cloud-backup.md](gh-71-cloud-backup.md).

## Goal

The desktop app never holds the library in memory. The first report of the
issue, 926 MiB to 972 MiB, was from a debug build of 0.11.0.

## What the profile showed

Profile build, 150,000 synthetic links with about 1 KiB of attributes,
macOS, Apple M1 Max, the code of `main` with #108
(`apps/desktop/integration_test/memory_profile.dart`).

| Step | Time | Memory after | Peak |
|---|---|---|---|
| Show the list | 2,433 ms, with a new index | 220 MiB | 237 MiB |
| Search with no server | 5,384 ms | 571 MiB | 605 MiB |
| Backup | 10,360 ms | 1,278 MiB | 2,028 MiB |

- #108 already fixed the list. It holds at most 1,000 links.
- **The backup is the largest owner.** It decodes every record, then makes
  one text of the full `links.json`, then its bytes. The schedule starts it
  with no action of the person. The memory does not go back.
- **The search with no server is the second owner.** It fills the list cache
  of the store, which stays until the app ends.

## Decisions

1. **The target is 400 MiB** for the peak of the process in each step, with
   150,000 links in a profile build.
2. **The backup writes `links.json` as a stream.** It reads the sorted keys,
   then the records in pages of 1,000, and writes each page. The file has the
   same bytes as before, so the format does not change.
3. **Each record is complete, and the count is the count of the file.** A
   link that a sync deletes during the backup is not in it. The CLI holds
   the lock of the profile until the file is written, as before.
4. **The search with no server uses the scan of #95.** The list pages its
   result, as it pages a tab. It decodes only the rows near the screen.

## The numbers after the change

The same method, computer, and library:

| Step | Time | Memory after | Peak |
|---|---|---|---|
| Show the list | 1,606 ms, with a new index | 218 MiB | 237 MiB |
| Search with no server, one match | 116 ms | 209 MiB | 237 MiB |
| Search with no server, every link matches | 132 ms | 216 MiB | 239 MiB |
| Backup | 9,102 ms | 262 MiB | 280 MiB |

Other programs used the computer during both runs, so the times are not
exact. Each number is from one run.

## Not in scope

- The restore. It reads the full backup, and a person starts it by hand.
- The first sync. It already works in pages (#77).

## Acceptance criteria

```gherkin
Scenario: GH94-AC1 The memory stays below the target
  Given a profile build of the app with 150,000 synthetic links with attributes
  When it shows the list, searches with no server, and makes a backup
  Then the peak memory of the process is less than 400 MiB
```

```gherkin
Scenario: GH94-AC2 A streamed backup has the same bytes
  Given records with escapes, unknown fields, and articles
  When the backup is written from pages of any size
  Then each file has the bytes that a backup from memory has
```

```gherkin
Scenario: GH94-AC3 A backup carries each stored record
  Given a library in bucket files, with a record that is not a readable link
  When the store gives its records in pages
  Then the pages have each stored record one time, sorted by the key
```

```gherkin
Scenario: GH94-AC4 A failed read leaves no backup
  Given a library whose read fails after the first page
  When a backup runs
  Then the result is a failure, no partial folder stays, and each older backup stays
```

```gherkin
Scenario: GH94-AC5 A search with no server pages its result
  Given an app with no sign-in and 2,000 links that match
  When the person searches
  Then the list has 2,000 rows, newest first
  And the app holds at most 1,000 links
```
