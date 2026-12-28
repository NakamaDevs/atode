## Evidence

This release corrects the keyboard focus of the reader
([#151](https://github.com/NakamaDevs/atode/issues/151)). The spec is
`docs/specs/gh-151-desktop-reader-focus.md`.

| Criterion | Evidence | Result |
|---|---|---|
| GH151-AC1: the open reader has the focus | Widget tests: open with "Read" and with Return after a search | Passed |
| GH151-AC2: Escape closes the reader and returns the focus to the selected row | Widget tests: Escape, "Back", the list keys after Escape, a row far down the list, the last row, and a selected row far from the screen | Passed |
| GH151-AC3: a widget test covers AC1 and AC2 | `apps/desktop/test/reader_focus_test.dart`, 7 tests on the full app | Passed |

The list also keeps its place while the reader is open. Before, it could go
back to the top.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

The checks ran on `b4120ca6` plus the version bump of this release.

| Check | Result | File |
|---|---|---|
| The script of `mise run desktop:check` (analyze, format, and widget tests): 200 passed, 29 skipped | Passed | `desktop-check-output.txt` |
| `mise run desktop:e2e`: sign-in, save, sync, read, archive, settings, sign-out, and the bundled MCP server, against a local server: 3 passed | Passed | `desktop-e2e-output.txt` |
| A local build and its self-check in an empty folder | Passed | `local-build-output.txt` |

`local-build-output.txt` is about a build on a Mac, **not about the files
of this release**. Its SHA-256 is not the sum of a release file.

Known limits:

- When the person scrolls far from the selected row before the reader opens,
  the list takes the focus after Escape, not the row. The list keeps its
  place, and its keys still start at the selected link.

### Not checked

- The focus and Escape in a real app window. The E2E does not open the
  reader, so only the widget tests cover #151.
- The update of an installed 0.13.0.
- Speed and memory with 150,000 links. The last measurement is in
  `evidence/desktop-v0.12.0/list-profile-macos.txt`.
- The Linux package. The release workflow builds it and runs its self-check.
