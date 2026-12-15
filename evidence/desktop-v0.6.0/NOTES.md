## Evidence

This release adds the reader to the desktop app (#73, step 1). "Read" in
the details pane opens it. It shows the title, the author, the word count,
the reading time, the summary, and the GoodLinks highlights with their
notes, from the GoodLinks data of an import (#41). The bar of the reader
sets the font (Sans, Serif, Mono), the size (14 to 26 points), the width,
and the theme (Like the app, Light, Dark). The app keeps them in the
profile. The spec is `docs/specs/gh-73-desktop-reader.md`.

The article text is not stored yet. The server table for it is a later
step of #41. Until then the reader says so, and "Open" opens the page in
the browser. The tests give the reader synthetic Markdown through
`ArticleSource`.

The app also builds with `atode_mcp` 0.4.0 (#69) and `atode_cli` 0.7.0
(#41). The desktop app does not run the MCP server and does not import
from GoodLinks, so these do not change what the app does.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 90 desktop tests. They include the GoodLinks facts, a value of the wrong type, the highlight order, the Markdown blocks, the reading time, the reader view, Back, no article text, and the reading settings with their stored values (GH73-AC1 to AC8) | passed | `desktop-check-output.txt` |
| The reader in the light and the dark theme, drawn by the screenshot test with synthetic data on `atode.example` (GH73-AC9) | looked at | `desktop-reader-light.png`, `desktop-reader-dark.png` |

Every file holds synthetic data only. The home folder is written as `~`.

Not verified:

- The reader with real GoodLinks data. The GoodLinks import (#41) is not
  in production yet. The tests use synthetic data in the GH-41 shape.
- The local desktop E2E (`mise run desktop:e2e`). It opens the app window,
  and the rule for this work is no window on the screen of the owner.
- Georgia and Menlo in the built app. The screenshot test loads Georgia
  from the system fonts. The app asks macOS for both by name.
