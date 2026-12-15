## Evidence

This release keeps each link in one of 256 bucket files
([#77](https://github.com/NakamaDevs/atode/issues/77)). Before, the app
kept all links in one file, and each save wrote that file again: 3.1 s
with 150,000 links. The app now reads the library one time at its start.
After that the list and the search read only the bucket files that
changed. The first start after the update moves the links of the old
file. The sign-in and the unsent changes stay. A backup has the same
records as before. The spec is `docs/specs/gh-77-scale.md`, Part 5
(GH77-AC46 to AC57).

The release also keeps the article text in a backup (#41 step 3).

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check` (analyze and widget tests): 123 passed, 23 skipped. | Passed | `desktop-check-output.txt` |
| `mise run desktop:e2e` (macOS, the app window on a local server, bundled binary `atode 0.8.0`): 3 passed. | Passed | `desktop-e2e-output.txt` |
| `mise run desktop:scale`: the app window, debug build, on a local server with 150,000 synthetic links. First sync 365 s, save 0.67 s, mark read 0.30 s, search 0.22 s to 0.36 s, archive 0.43 s, second start 7.4 s, memory 926 MiB to 972 MiB, 256 bucket files of 165.3 MiB. | Measured | `desktop-scale-output.txt` |
| `dart run tool/profile_scale.dart`, the store alone with 150,000 links: one save 62 ms to 64 ms, first list 3.9 s, list again 11 ms, move of the old file 16.3 s. | Measured | `profile-scale-output.txt` |

`mise run verify` passed on the version commit.

Known limits:

- The memory is high with 150,000 links: about 950 MiB. The app keeps
  each link with its attributes in memory.
- The first sync of 150,000 links took 365 s. The server allows 300
  calls in 60 seconds for one token, and the sync is 300 calls. The part
  that is the wait was not measured. A stopped sync continues.
- The scale run is from a debug build and from the code before the last
  change of the first list (fewer file calls). A release build was not
  measured.
- Update the CLI and the MCP server too. An older version shows no links
  in a profile that a new version moved. It loses no data.
- The first start after the update moves the old file: about 16 s for
  150,000 links.
- The tests of the move, the private file modes, and the two-program
  case (GH77-AC46, AC47, AC50, AC53, AC54) were written after the code.
  They passed on their first run.
- The commit line in each file is a local commit before the rebase on
  `main`. The code of this component is the same, but for the scale run
  as said above.
