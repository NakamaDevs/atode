## Evidence

This release adds a scheduled backup to iCloud Drive on macOS (#71). It is
off until you turn it on in Settings. Each backup is a folder in
`iCloud Drive/Atode Backups` with `links.json`, which holds each stored
link record as it is, and `manifest.json`, which holds the size and
SHA-256 of each file. The newest 7 backups of the Mac stay. A failed
backup keeps the older ones. The spec is
`docs/specs/gh-71-cloud-backup.md`.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 56 desktop tests. They include the backup place, the schedule (due after 24 hours, not after 23, a week interval, a clock change, iCloud Drive that comes on later), the stored status, and the settings section (GH71-AC1, AC7 to AC9) | passed | `desktop-check-output.txt` |
| `packages/atode_backup` tests on the VM and in Chrome: each record kept key by key, the manifest, the check of a damaged backup, the temporary folder and the rename, a failure that keeps older backups, and keeping 7 (GH71-AC1 to AC6) | passed (20 of 20) | `backup-package-test-output.txt` |
| A scheduled backup of 25 synthetic links in the real iCloud Drive of a Mac, with the test device name `desktop-macos-gh71-evidence`. The manifest check passed, each of the 25 records equals the stored record, and `shasum -a 256` of `links.json` equals the manifest (GH71-AC10) | passed | `icloud-backup-output.txt`, `manifest.json` |
| The backup section of Settings, light and dark, drawn by a widget test with synthetic data | looked at | `desktop-backup-settings-light.png`, `desktop-backup-settings-dark.png` |

The iCloud Drive run used commit `00a6463d`, before the version bump, so
its manifest says `appVersion` 0.3.0. The backup code did not change
after that commit.

Every file holds synthetic data only: links on `example.com` and a test
device name. The home folder is written as `~`.

Not verified:

- The local desktop E2E (`mise run desktop:e2e`) did not run for this
  release. It opens the app window, and the rule for this work is no
  window on the screen of the owner. The widget tests cover the settings
  section and the schedule.
- That iCloud finished the upload. The app and the test see the complete
  files on the Mac; the upload is the job of macOS. `brctl status` did not
  answer.
- A backup from the built app. The evidence run used the same
  `DesktopBackup` code from a test.
