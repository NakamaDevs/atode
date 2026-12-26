## Evidence

This release gives the desktop app the navigation of the web app: Saved
links, Sessions, and Settings
([#135](https://github.com/NakamaDevs/atode/issues/135)). It adds the
Sessions view and the session label on each row
([#126](https://github.com/NakamaDevs/atode/issues/126)). The specs are
`docs/specs/gh-133-global-navigation.md` and
`docs/specs/gh-126-app-sessions-view.md`.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

The checks ran on `fcca74b2` plus the version bump of this release.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check` (analyze, format, and widget tests): 193 passed, 29 skipped | Passed | `desktop-check-output.txt` |
| `mise run desktop:e2e`: sign-in, save, sync, read, archive, settings, sign-out, and the bundled MCP server, against a local server: 3 passed | Passed | `desktop-e2e-output.txt` |
| A local build and its self-check in an empty folder | Passed | `local-build-output.txt` |

`local-build-output.txt` is about a build on a Mac, **not about the files
of this release**. Its SHA-256 is not the sum of a release file.

Known limits:

- After you select a link, the focus stays in the search field, so Escape
  does not close the reader
  ([#151](https://github.com/NakamaDevs/atode/issues/151)). This defect is
  older than this release.
- The reader has less height than in 0.12.0, because the bar is above it.

### Not checked

- The owner's check of the app window (#135).
- The Sessions view against a real server in this run. The E2E does not open
  Sessions.
- The update of an installed 0.12.0.
- Speed and memory with 150,000 links. The last measurement is in
  `evidence/desktop-v0.12.0/list-profile-macos.txt`.
- The Linux package. The release workflow builds it and runs its self-check.
