## Evidence

This release adds the restore of a backup in the desktop app (#72), and
reports each backup to the server when the app is signed in (#71).

- "Restore…" in the backup section of Settings lists the backups in
  `iCloud Drive/Atode Backups`, newest first, with the time, the device,
  and the link count. "Open a backup folder…" takes any other backup
  folder. The view checks the backup against its manifest, reads the
  account, and shows the plan before it writes. "Restore N links" writes
  the plan, and then the app syncs. A restore never deletes a link and
  never makes a second copy of one. The spec is
  `docs/specs/gh-72-restore.md`.
- When the app is signed in, it reports each backup to the server, good
  or failed. The report holds no link data. The server method is not in
  production yet, so the server refuses the report, and the backup stays
  good.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 74 desktop tests. They include the restore view, the plan, the write and sync, a damaged backup, Cancel in the picker, and signed out (GH72-AC1, AC11, AC12), and the backup report (GH71-AC15) | passed | `desktop-check-output.txt` |
| `packages/atode_backup` tests on the VM and in Chrome: the backup format, the folder, the list of all backups, and the restore plan and write (GH72-AC1 to AC8, AC11) | passed (49 of 49) | `backup-package-test-output.txt` |
| The GH72-AC13 E2E on a local server with 40 synthetic links: a backup, the loss of the database, a restore of all 40 links equal in every field, and a second restore that writes nothing | passed | `gh72-restore-e2e-output.txt` |

Every file holds synthetic data only: links on `example.com`. The home
folder is written as `~`.

Not verified:

- The local desktop E2E (`mise run desktop:e2e`) did not run. It opens
  the app window, and the rule for this work is no window on the screen
  of the owner. The widget tests cover the restore view.
- The macOS folder picker of "Open a backup folder…". It is a system
  dialog. The tests use an injected picker.
- A restore from the built app against the production server. The E2E
  used the CLI and a local server with the same restore code.
