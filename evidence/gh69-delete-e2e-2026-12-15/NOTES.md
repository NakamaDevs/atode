## Evidence

This folder has the evidence for the two #69 gaps that the release left:
the web delete against production (GH69-AC16), and the mobile delete on
the iOS simulator (GH69-AC17). It is not the evidence of a release.

- Spec: `docs/specs/gh-69-archive-delete.md`, section "Against production
  and on a phone".
- Each run used synthetic links on `atode-e2e.example`.
- The production run wrote only to the synthetic test account
  `00000000-0000-4000-8000-000000006101`. `scripts/e2e-deployed.sh` made
  the account, a token, and a web session with SQL. It deleted them with
  SQL at the end. This is the one SQL delete on production that the
  coordinator allows. Only the SHA-256 hashes of the token and the session
  went to the database.

| Check | Result | File |
|---|---|---|
| GH69-AC16 on https://atode.nakamadevs.com/, commit `8fdd0c6` | 21 passed, 21 skipped | `e2e-deployed-output.txt` |
| The web app deleted 1 archived link, then 120 with "Select all" | 3 `deleteArchivedLinks` calls (1, 100, 20) | `gh69-web-deployed-archive.png`, `gh69-web-deployed-empty.png` |
| The CLI as a second client synced after the delete | 122 links of the run before, 1 (the live link) after | `e2e-deployed-output.txt` |
| The server kept a tombstone for each deleted link | 121 tombstones | `e2e-deployed-output.txt` |
| No evidence file holds the token or the web session | PASS, PASS | `e2e-deployed-output.txt` |
| The cleanup deleted the account, its token, its web session, and its links | INFO line | `e2e-deployed-output.txt` |
| GH69-AC17 on the iPhone 18 Pro simulator, iOS 27.2, headless, local server | PASS | `mobile-sync-ios-output.txt` |
| The archive screen deleted 1 link, then 2 with "Select all" | "No archived links." | `ios-3b-archive-empty.png` |
| The server kept 3 tombstones of the run | ok | `mobile-sync-ios-output.txt` |

The iOS run booted the simulator with `xcrun simctl boot`. The Simulator
app did not start, so no window opened. The run used the mobile 0.6.1
simulator build from the tree of commit `930de02` with local changes; the
changes are the flow fixes of commit `8fdd0c6`.

Before the flow fixes, the iOS sync run failed at GH20-AC3. The Sync screen
changed in #22 (GH22-AC19): the default URL is longer, and the keyboard
covers the result line. Commit `8fdd0c6` changes only the Maestro flows.
