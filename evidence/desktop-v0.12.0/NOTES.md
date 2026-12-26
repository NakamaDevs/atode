## Evidence

This release keeps only the links near the screen in memory
([#108](https://github.com/NakamaDevs/atode/issues/108)) and searches all
links on the server ([#97](https://github.com/NakamaDevs/atode/issues/97)).
A far scroll in a library of 150,000 links no longer stops the app. The
specs are `docs/specs/gh-108-large-lists.md` and
`docs/specs/gh-97-desktop-search.md`.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check` (analyze and widget tests): 155 passed, 23 skipped | Passed | `desktop-check-output.txt` |
| `mise run desktop:check` again on `f7a4be87`, with the #95, #102, #111 changes: 155 passed, 23 skipped | Passed | `desktop-check-output-f7a4be87.txt` |
| `mise run desktop:check` again on `dcb07e16` (commit `655da76d`), with the #94 paged backup, the local search, and #131: 157 passed, 23 skipped | Passed | `desktop-check-output-dcb07e16.txt` |
| `mise run desktop:e2e` on commit `655da76d`: sign-in, save, sync, read, archive, settings, sign-out, and the bundled MCP server, against a local server: 3 passed | Passed | `desktop-e2e-output.txt` |
| `mise run desktop:check` on `d64e146b`, the commit of the release, with #133: 157 passed, 23 skipped | Passed | `desktop-check-output-d64e146b.txt` |
| `mise run desktop:e2e` on `d64e146b`: 3 passed. A first run in parallel with `desktop:check` stopped in the build: both wrote `packages/atode_theme/build/`. The second run alone passed | Passed | `desktop-e2e-output-d64e146b.txt` |
| Release run of `d64e146b` | Passed | https://github.com/NakamaDevs/atode/actions/runs/51918302769 |
| Profile build, 150,000 links: load 14 ms (before 1,415 ms); 20 far jumps end (before: no end, 11.7 GiB) | Measured | `list-profile-macos.txt` |
| Update from the released 0.3.0 with 142,000 links: all links, the unsent changes, and the sync position stay; the bundled `atode` syncs and serves MCP | Passed | `upgrade-output.txt` |
| A local build of `b6ea3bdf` and its self-check in an empty folder | Passed | `local-build-output.txt` |

`local-build-output.txt` is about a build on a Mac, **not about the files
of this release**. Its SHA-256 is not the sum of a release file.

### Update from 0.10.0 or earlier

- The first start moves the links of the old file to bucket files: 25.7 s
  and 28.4 s for 142,000 links in two runs, with 420 MiB at the peak. The
  next start takes 0.3 s.
- A forced end during the move loses nothing. The next start ends the
  move.
- **An older version must not open a moved profile.** It shows no links,
  and its next sync clears the unsent changes and does not send them. Copy
  the profile folder before the update (`docs/desktop.md`).
- Version 0.3.0 does not store the GoodLinks data. A link that it already
  has gets this data only after a change on the server, or after a sign-out
  and a sign-in. That full sync took 317 s for 142,000 links, and the
  folder was then 197 MiB.

Known limits:

- The search without a server, and the backup, still read every link.
- The first sync page after a start reads each bucket file one time.
- A jump to a far place takes one frame of 36 to 50 ms.

### Not checked

- The update from 0.3.0 on `dcb07e16`. The update test ran on `b6ea3bdf`, before the #94 paged backup and the #111 merge rule.
- The search against the production server, with a real account.
- The Keychain question of macOS after the update. The code of the
  Keychain item did not change since 0.3.0, but each build has another
  signature, so macOS can ask for the login password.
- The Linux package. The release workflow builds it and runs its
  self-check.
