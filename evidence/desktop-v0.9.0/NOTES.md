## Evidence

This release makes highlights in the desktop reader (#73, step 4b). The
article text is selectable. Select text with the mouse, then press
Command-Shift-H or the highlighter button in the bar. The app adds a
highlight of 1 to 2,000 characters, with an id (`h` and 16 hexadecimal
digits) and the time. Each highlight of the person has "Note…" and
"Delete". A GoodLinks highlight says "From GoodLinks", and the app does
not change it. Both kinds come oldest first. The spec is
`docs/specs/gh-73-desktop-reader.md` (GH73-AC22 to AC24).

The highlights go into the `atode` namespace with the note of the link,
and they sync with `link.putAttributes`, as in desktop 0.8.0. The
`goodlinks` namespace never changes.

The app has no source of article text yet. The server table for it is a
later step of #41. Until then, the reader has no article text to select
in the app. The tests give the text through `ArticleSource`.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 115 desktop tests. They include a mouse drag over the article text and Command-Shift-H, the highlighter button, no highlight with no selection, the 2,000 character limit, a note on one highlight and a delete of another, no controls on a GoodLinks highlight, the new id, and the order of both kinds (GH73-AC22, AC23) | passed | `desktop-check-output.txt` |
| A GoodLinks highlight and a highlight of the person with a note, in the light and the dark theme, drawn by the screenshot test with synthetic data on `atode.example` (GH73-AC24) | looked at | `desktop-reader-highlights-light.png`, `desktop-reader-highlights-dark.png` |

Every file holds synthetic data only. The home folder is written as `~`.

Not verified:

- A selection with a real mouse or trackpad in the built app. The widget
  test drags a test mouse.
- A highlight with real article text. The app has no article source yet.
- A sync of a highlight with a real server. The tests use a fake
  `putAttributes`.
- The local desktop E2E (`mise run desktop:e2e`). It opens the app window,
  and the rule for this work is no window on the screen of the owner.
