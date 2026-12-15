# GH-71 spec: scheduled full backup to the cloud storage of the user

Issue: [#71](https://github.com/NakamaDevs/atode/issues/71).
Spike: [2026-12-14-cloud-backup.md](../research/2026-12-14-cloud-backup.md).
Status: step 1 (macOS) done in desktop 0.4.0. Step 4 is in production
with server 0.15.0. Step 1b (a folder that the person chooses) is in
progress. Steps 2 and 3 wait for owner steps.

## Goal

A complete copy of the library exists outside the Atode server. Then a
lost database, a failed server, or a lost local copy does not lose data.
Restore is a separate issue.

## Design

The server cannot write to iCloud Drive or to the Google Drive of a
person, so a device writes the backup. Each device writes the copy that it
has after its last sync.

### Steps

| Step | Platform | Where | Owner step |
|---|---|---|---|
| 1 | macOS desktop app | `~/Library/Mobile Documents/com~apple~CloudDocs/Atode Backups/` | Approve the first real write in iCloud Drive (GH71-AC10) |
| 1b | macOS desktop app | `Atode Backups` in a folder that the person chooses | None |
| 2 | iPhone app | The `Documents` folder of the iCloud container `iCloud.com.nakamadevs.atode` | Make the container in the Apple developer portal |
| 3 | Android app | Google Drive, folder `Atode Backups`, scope `drive.file` | A Google Cloud project and an OAuth client for Android |
| 4 | Server and web app | The web app shows the last report of each device | None |

This spec has the criteria of the format, of step 1, and of step 4.
Steps 2 and 3 get their criteria when they start. Step 4 needs no owner
step. Its server part deploys only after #22, #69, #41, and #51, as the
coordinator set (2026-12-14).

### The format (all steps)

A backup is one folder:
`atode-backup-<UTC time>-<device>/`, for example
`atode-backup-20261214T210000Z-desktop-macos/`.

- `links.json`: a JSON array. It has one object for each stored link,
  exactly as the store of the device keeps it, sorted by the normalized
  URL. The backup does not pick fields. So a field that a later version
  adds, such as `customAttributes` of #41, is in the backup with no change
  to the backup code.
- `manifest.json`: `format` (`atode-backup`), `formatVersion` (1),
  `createdAt`, `device`, `appVersion`, `linkCount`, and for each other
  file its `name`, `bytes`, and `sha256`.
- With #41 step 3, the article text goes in `articles/` as one
  Markdown file for each link with an article, and the manifest lists
  each file. See GH-41 Decision 15 and GH41-AC43 to AC45.

JSON and Markdown are open formats. `shasum -a 256` checks each file with
no Atode code.

### Write, keep, and delete

- The writer makes the folder under a temporary name that starts with a
  dot. It writes each file, reads it back, and checks its size and
  checksum. Then it renames the folder to its final name. A rename is one
  step, so no reader sees half a backup under a final name.
- A failure removes the temporary folder and changes no older backup.
- After a good backup, the writer keeps the newest 7 complete backups of
  this device and deletes the older ones. A backup of another device is
  never deleted.

### Schedule on macOS

The desktop app runs the schedule while it is open. It checks at start
and then each hour. A backup is due when backups are on and the last good
backup is older than the interval: one day or one week. "Back up now"
makes a backup at once. The app first tries a sync, so the backup has the
newest data. A failed sync does not stop the backup.

The app has no launchd agent. A closed app makes no backup. The next start
makes the backup that is due.

### Limits

- The desktop app sees when the files are complete on the Mac. It does not
  see when iCloud finishes the upload.
- The desktop app has no App Sandbox and no iCloud entitlement. It writes
  in the iCloud Drive folder as in any folder, with no
  `NSFileCoordinator`. The temporary name and the rename keep a reader
  from half a backup.
- A device backs up its own copy. Links that a device did not sync yet
  are not in its backup.

## Acceptance criteria

### The format

```gherkin
Scenario: GH71-AC1 The backup carries each stored link exactly
  Given a store with synthetic links that have every field, also fields that the Link model does not know
  When the device makes a backup
  Then links.json has one object for each stored link
  And each object is equal to the stored record, key by key
```

```gherkin
Scenario: GH71-AC2 The manifest describes the backup
  Given a backup of 3 synthetic links
  When a reader opens manifest.json
  Then it has format atode-backup, formatVersion 1, createdAt, device, appVersion, and linkCount 3
  And it has the name, the size, and the SHA-256 of links.json
```

```gherkin
Scenario: GH71-AC3 A check finds a damaged backup
  Given a complete backup
  When one byte of links.json changes, or a file is missing
  Then the check of the backup fails and names the file
```

### Write, keep, and delete

```gherkin
Scenario: GH71-AC4 A backup appears only when it is complete
  Given the folder Atode Backups
  When a backup is written
  Then the files go to a folder whose name starts with a dot
  And only a complete and checked folder gets the final name
```

```gherkin
Scenario: GH71-AC5 A failed backup keeps the older backups
  Given 2 older complete backups
  When a new backup fails while it writes
  Then the temporary folder is gone
  And the 2 older backups are not changed
  And the result is a failure with the reason
```

```gherkin
Scenario: GH71-AC6 Keep the newest 7 backups of this device
  Given 8 complete backups of this device and 1 of another device
  When a new backup is good
  Then the 7 newest backups of this device stay
  And the backup of the other device stays
```

### macOS desktop app

```gherkin
Scenario: GH71-AC7 The desktop app finds iCloud Drive
  Given the folder ~/Library/Mobile Documents/com~apple~CloudDocs exists
  When the app looks for the backup place
  Then the place is the folder Atode Backups in it
  And when the folder does not exist, the app says that iCloud Drive is off on this Mac and makes no backup
```

```gherkin
Scenario: GH71-AC8 The schedule makes a due backup
  Given backups are on, once a day, and the last good backup is 25 hours old
  When the app starts, or the hourly check runs
  Then the app syncs and makes a backup
  And when the last good backup is 23 hours old, no backup is made
```

```gherkin
Scenario: GH71-AC9 The settings show the backup
  Given the settings of the desktop app
  When a person opens them
  Then they show a switch for backups, the interval, a button "Back up now", the place, and the time and result of the last backup
  And a failed backup shows its reason
```

```gherkin
Scenario: GH71-AC10 Evidence in iCloud Drive
  Given the owner approved one write of synthetic data in the iCloud Drive of this Mac
  When the schedule of a test profile makes a backup
  Then the backup folder is in iCloud Drive
  And the check of GH71-AC3 passes on it
```

### Step 4: devices report, the web app shows

The web app cannot read iCloud Drive or Google Drive. So each device tells
the server about each backup, and the web app shows the last report of
each device.

- A device calls `backup.report` with its device token after each backup,
  good or failed. The server keeps one row for each client: the last
  report. The report has the time, the result, the link count, the folder
  name, the SHA-256 of `links.json`, the app version, the format version,
  and for a failure the reason. It never has a link, a title, or a URL.
- The account endpoint, with the web session, gets `listBackupReports`:
  the last report of each client of the account that is not revoked, with
  the label of the client.
- The web app shows a "Backups" section on the account page.
- The desktop app sends the report when it is signed in. A report that
  fails, for example on a server without the method, does not change the
  result of the backup. The reason of a failure has the home folder as
  `~`.

```gherkin
Scenario: GH71-AC11 A device reports a backup
  Given a client with a device token
  When it calls backup.report with a good backup
  Then the server keeps the report as the last report of that client
  And a newer report replaces it
  And a report older than the kept one changes nothing
```

```gherkin
Scenario: GH71-AC12 The server refuses a report that is not valid
  Given a client with a device token
  When it calls backup.report with a negative link count, a text that is too long, a SHA-256 that is not 64 hex digits, or a time more than 5 minutes in the future
  Then the server answers InvalidBackupReport
  And it keeps nothing
```

```gherkin
Scenario: GH71-AC13 The account sees only its own reports
  Given two accounts whose clients reported backups
  When the web session of one account calls account.listBackupReports
  Then it gets the last report of each of its clients that is not revoked, with the client label
  And no report of the other account
```

```gherkin
Scenario: GH71-AC14 The web app shows the backups
  Given the account page of the web app
  When the account has backup reports
  Then the Backups section shows for each device the time, good or failed with the reason, and the link count
  And with no report it says that no device reported a backup yet
```

```gherkin
Scenario: GH71-AC15 The desktop app reports each backup
  Given the desktop app is signed in
  When a backup ends, good or failed
  Then the app calls backup.report with the result and no link data
  And a failed report does not change the result of the backup
```

### Step 1b: a folder that the person chooses (macOS)

iCloud Drive is the default place, but a person can choose another folder.
Examples are a folder that Google Drive for desktop syncs, a folder that
iCloud Drive syncs, or an external disk. The sync client of that folder
uploads the backup, so Atode needs no Google account and no API key for
it. This step needs no owner step.

- **Choose.** "Choose folder…" in the Backup section shows the folder
  picker of macOS. The backups then go in the folder `Atode Backups` in
  the chosen folder. When the chosen folder has the name `Atode Backups`,
  the backups go in it directly, so no second level is made.
- **Default.** "Use iCloud Drive" sets the place back to iCloud Drive.
  With no choice, the place is iCloud Drive, as in step 1.
- **Keep.** The profile keeps the path of the chosen folder with the other
  backup settings. The setting stays after a restart.
- **A folder that is not there.** Atode never makes the chosen folder. When
  it is not there, for example a disk that is not connected or a Google
  Drive that is not mounted, the backup fails with
  `The backup folder <path> is not there.`, with the home folder as `~`.
  It writes nothing, and it does not write to iCloud Drive in its place.
  The older backups stay.
- **A change of place.** The backups in the old place stay. The rule of
  the newest 7 backups applies to the place of each backup.
- **Restore.** "Restore…" lists the backups of the current place, so a
  backup in the chosen folder can be restored. "Open a backup folder…"
  of GH-72 stays for a backup in any other place.
- **Same format.** A backup in the chosen folder has the same files as in
  iCloud Drive: `links.json`, `manifest.json`, and `articles/` with the
  article texts (GH-41 step 3).
- **Limits.** Atode sees when the files are complete on the Mac. It does
  not see when Google Drive or iCloud Drive finishes the upload. The
  Linux build has no backup yet: it has no folder picker in this step.

```gherkin
Scenario: GH71-AC16 The person chooses a backup folder
  Given the Backup section with iCloud Drive as the place
  When the person chooses a folder in the folder picker of "Choose folder…"
  Then the place is the folder Atode Backups in the chosen folder
  And the next backup is written there and not in iCloud Drive
  And the setting stays after a restart of the app
```

```gherkin
Scenario: GH71-AC17 A chosen folder with the name Atode Backups is the place
  Given the Backup section
  When the person chooses a folder with the name Atode Backups
  Then the place is that folder, with no second Atode Backups folder in it
```

```gherkin
Scenario: GH71-AC18 A chosen folder that is not there stops the backup
  Given a chosen backup folder that is not there
  When a backup runs
  Then the backup fails with "The backup folder <path> is not there." with the home folder as ~
  And no folder is made, nothing is written in iCloud Drive, and the older backups stay
```

```gherkin
Scenario: GH71-AC19 Use iCloud Drive again
  Given a chosen backup folder
  When the person clicks "Use iCloud Drive"
  Then the place is Atode Backups in iCloud Drive
  And the backups in the chosen folder stay
```

```gherkin
Scenario: GH71-AC20 Cancel in the folder picker changes nothing
  Given the Backup section
  When the person cancels the folder picker of "Choose folder…"
  Then the place does not change
```

```gherkin
Scenario: GH71-AC21 Restore lists the backups of the chosen folder
  Given a backup in the chosen folder
  When the person clicks "Restore…"
  Then the list has that backup
```

```gherkin
Scenario: GH71-AC22 A backup in the chosen folder has the article texts
  Given links with article texts and a chosen backup folder
  When a backup runs
  Then the backup in the chosen folder has articles/ with the texts, listed in manifest.json
  And the check of GH71-AC3 passes on it
```

## Validation plan

- Unit tests in `packages/atode_backup` for GH71-AC1 to AC6, with a
  temporary folder and synthetic links.
- Widget and controller tests of the desktop app for GH71-AC7 to AC9.
- GH71-AC10 after the owner approves the write.
- Server integration tests for GH71-AC11 to AC13, web app tests for
  GH71-AC14, and desktop tests for GH71-AC15.
- Desktop tests for GH71-AC16 to AC22, with temporary folders and
  synthetic links. Evidence: a scheduled backup of a test profile in a
  temporary folder, and the check of GH71-AC3 on it. No write in a real
  Google Drive or iCloud Drive folder.
