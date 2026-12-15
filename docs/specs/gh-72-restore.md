# GH-72 spec: restore the library from a backup

Issue: [#72](https://github.com/NakamaDevs/atode/issues/72).
Backup format: [gh-71-cloud-backup.md](gh-71-cloud-backup.md).
Status: step 1 (shared restore, CLI, desktop) is done on its branch.
Google Drive and the phone apps come in later steps.

## Goal

A person can bring the library back from a backup. Examples are a lost
server database, a new account, or links that were lost by mistake. The
restore never loses a link, and it never makes a second copy of a link.
It shows what it will change before it writes.

## Design

### What a backup holds

A backup folder of GH-71 has `links.json` and `manifest.json`.
`links.json` has each live link of one device, as `Link.toJson` writes
it, with `customAttributes`. It has no sync clocks and no tombstones.
So a restore treats a backup as a set of live links at one time.

### Where the restore writes

The restore writes to the account on the server. The local copy of each
device then gets the links with its next sync. So the app must be signed
in. A comparison with the local copy is not enough: after a lost server
database, the local copy still has every link, but the server has none.

### Steps

| Step | Where | Source of the backup |
|---|---|---|
| 1 | Shared code, the `atode` CLI, and the macOS desktop app | A backup folder in iCloud Drive, or any backup folder on the computer |
| 2 | iPhone app | The iCloud container of GH-71 step 2 |
| 3 | Android app | Google Drive, after GH-71 step 3 |

Steps 2 and 3 wait for the owner steps of GH-71. This spec has the
criteria of step 1.

### The plan

A restore first reads the backup and the account, and makes a plan. It
writes nothing until the person accepts the plan.

1. **Read the backup.** The manifest check of GH-71 must pass. A backup
   that fails the check is refused, and nothing is written.
2. **Read each record.** `Link.fromJson` reads it. A record that is not
   valid is skipped and counted. The key of a record is
   `normalizeUrl(url)`, not the key in the file. Two records with one key
   become one link: the earlier `savedAt` and the fields of that record,
   with the namespaces merged by the namespace rule below.
3. **Read the account.** All the states of the account, tombstones
   included, with `pullAllChanges`.
4. **Sort each backup link into one group:**

   | Group | When | What the restore does |
   |---|---|---|
   | Add | The account has no link with the key | Writes the link with every field of the backup |
   | Merge | The account has a live link with the key, and the namespace rule changes its `customAttributes` | Keeps the link and its fields, and writes the merged `customAttributes` |
   | Same | The account has a live link with the key, and the namespace rule changes nothing | Nothing |
   | Deleted | The account has a tombstone with the key | Nothing. A link that someone deleted stays deleted (GH-41 Decision 8) |
   | Not valid | `Link.fromJson` refused the record | Nothing |

   A link of the account that the backup does not have does not change.
   The restore never deletes a link.

### The namespace rule

This is the merge rule of GH-41 (Decision 6 and Decision 10) for each
namespace of `customAttributes`:

- A namespace that only the account has stays.
- A namespace that only the backup has is added.
- A namespace that both have: the one with the later `importedAt` wins
  whole. When the times are equal, or one has no `importedAt`, the
  account wins.
- The link's own fields never change.

When the merged object breaks a GH-41 limit (64 KiB, 32 namespaces), the
link goes to "Same", and the restore counts it as "too large".

### The write

- **Add:** a `LinkState` with every clock at the link's `savedAt`, sent
  with `pushStates`. A state with old clocks cannot win over a newer
  change: the server merges by the clocks (M11).
- **Merge:** the account state with the merged `customAttributes` and
  `attributesChangedAt` at the time of the restore, so the merged object
  wins (GH-41 Decision 7). The other clocks stay the same.
- `pushStates` sends at most 100 states in one call. A failed call stops
  the restore. The states of earlier calls stay, and a second restore
  finishes the work: a link that is in the account is "Same".

### Article text

With #41 step 3, a backup can hold article text in `articles/`. The
restore sends each article of a link that is live after the restore,
and only when the account has no article for that link. So it never
replaces newer text. The plan counts `articles {add, kept, noLink}`.
See GH-41 Decision 16 and GH41-AC46 to AC47.

### What a restore cannot bring back

- A field that this version of `Link` does not know. The server cannot
  store it.
- A link that was deleted in the account after the backup (group
  "Deleted").
- The sync clocks of the backup time. An added link has the clocks of
  its `savedAt`.

### The CLI

- `atode backup <folder>` writes a backup of the local copy of the
  profile into `<folder>`, as the desktop app does. It syncs first when
  the profile is signed in. It keeps the newest 7 backups of the profile.
- `atode restore <backup folder>` prints the plan and asks before it
  writes. `--yes` writes with no question. `--dry-run` prints the plan
  and writes nothing. `--json` prints the plan and the result as JSON.

### The desktop app

The Backup section of Settings gets "Restore…". It opens a restore view:

- The backups in the backup folder of iCloud Drive, newest first, with
  the time, the device, and the link count.
- "Open a backup folder…" for any backup folder on the computer.
- After the choice: the plan, with the count of each group.
- "Restore N links" writes. Then the view shows the result, and the app
  syncs.
- When the app is signed out, the view says to sign in first.

## Acceptance criteria

### The plan

```gherkin
Scenario: GH72-AC1 A damaged backup is refused
  Given a backup whose links.json does not match the manifest
  When a restore reads it
  Then the restore says the backup is damaged
  And it writes nothing
```

```gherkin
Scenario: GH72-AC2 Each backup link goes into one group
  Given a backup and an account with live links and tombstones
  When the restore makes the plan
  Then each valid backup link is in exactly one of Add, Merge, Same, and Deleted
  And each record that is not valid is counted as Not valid
  And a link of the account that the backup does not have is in no group
```

```gherkin
Scenario: GH72-AC3 No link is doubled
  Given a backup with two records whose URLs have one normalized URL
  And an account link with the same normalized URL
  When the restore makes the plan
  Then the plan has one link for that normalized URL
  And it is in Merge or Same, not in Add
```

```gherkin
Scenario: GH72-AC4 The namespace rule merges customAttributes
  Given an account link with the namespaces goodlinks and notes
  And a backup link with a goodlinks of an older importedAt, a pocket, and no notes
  When the restore makes the plan
  Then the merged link has the goodlinks and notes of the account and the pocket of the backup
  And the title, tags, read, archive, and favorite fields of the account link do not change
```

```gherkin
Scenario: GH72-AC5 A deleted link stays deleted
  Given an account with a tombstone for a link of the backup
  When the restore runs
  Then the link is in Deleted
  And the account still has the tombstone
```

### The write

```gherkin
Scenario: GH72-AC6 A restore into an empty account brings back every field
  Given a backup of synthetic links with tags, read and archive times, favorites, and customAttributes
  And an empty account
  When the restore runs
  Then the account has each link of the backup with the same fields
  And the plan said Add for each of them
```

```gherkin
Scenario: GH72-AC7 A second restore changes nothing
  Given a restore that ran
  When the same restore runs again
  Then each link is in Same or Deleted
  And no state is sent
```

```gherkin
Scenario: GH72-AC8 Nothing is written before the person accepts
  Given a plan with links to add
  When the person does not accept it
  Then nothing is sent to the server
```

### The CLI

```gherkin
Scenario: GH72-AC9 atode backup writes a checked backup
  Given a CLI profile with synthetic links
  When the person runs atode backup with a folder
  Then the folder has a new backup that passes the manifest check
  And the backup has each link of the local copy
```

```gherkin
Scenario: GH72-AC10 atode restore shows the plan and asks first
  Given a signed-in CLI profile and a backup folder
  When the person runs atode restore without --yes
  Then the CLI prints the count of each group
  And it writes only after the person answers yes
  And with --dry-run it writes nothing
```

### The desktop app

```gherkin
Scenario: GH72-AC11 The desktop app lists the backups and shows the plan
  Given the desktop app is signed in and the backup folder has backups
  When the person opens Restore
  Then the app lists the backups newest first with the time, the device, and the link count
  And after the choice it shows the count of each group before it writes
```

```gherkin
Scenario: GH72-AC12 The desktop app restores and syncs
  Given the restore view shows a plan with links to add
  When the person selects Restore
  Then the app writes the plan, shows the result, and syncs
  And when the app is signed out, the view says to sign in first and writes nothing
```

### End to end

```gherkin
Scenario: GH72-AC13 A lost database comes back from a backup
  Given a local test server and a CLI profile with synthetic links, some with customAttributes
  When the profile makes a backup
  And the server database is dropped and made again
  And the profile restores the backup into the new account
  Then the account has each link of the backup with the same fields
  And a second restore changes nothing
```

## Validation plan

- Unit tests of the plan in `packages/atode_backup` on the VM and in
  Chrome (GH72-AC1 to AC5, AC7).
- Tests of the write with the fake server of `atode_sync_testing`
  (GH72-AC6 to AC8).
- CLI tests with the test harness of `atode_cli` (GH72-AC9, AC10).
- Desktop widget tests (GH72-AC11, AC12). No window opens.
- The E2E scenario on a local server with synthetic data (GH72-AC13). It
  is headless.

## Risks

- A restore of 150,000 links sends 1,500 calls. The pacer of the sync
  backend paces them, and a second restore finishes a stopped one.
- A restore merges `customAttributes` with the clock of the restore. A
  change of one namespace on another device in the same minute can lose
  to it. The next import of that source writes it again.
