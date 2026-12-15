## Evidence

This release adds keys and search in the text to the desktop reader (#73,
step 2). In the list, Down or `j` and Up or `k` move the selection, and
Return opens the reader. The list keys act after a click on a link; a key
in the search field of the list types in the field. In the reader, Escape
closes it, and Command-= and Command-- change the size. Command-F finds
words in the title, the summary, the highlights, the notes, and the
article text, with any case. The reader marks each match, shows "N of M"
or "No match", and scrolls to the current match. Return and Command-G go
to the next match, and Shift-Return and Command-Shift-G to the previous
one. The spec is `docs/specs/gh-73-desktop-reader.md`.

The article text is still not stored (a later step of #41). The search
reads the other texts of the reader.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 98 desktop tests. They include the list keys, a key in the search field of the list, the size keys and Escape, Command-F, the match count, the next and the previous match with wrap, and no match (GH73-AC10 to AC14) | passed | `desktop-check-output.txt` |
| The reader with a search for "local copy", 2 of 4, in the light and the dark theme, drawn by the screenshot test with synthetic data on `atode.example` | looked at | `desktop-reader-search-light.png`, `desktop-reader-search-dark.png` |

Every file holds synthetic data only. The home folder is written as `~`.

Not verified:

- The keys in the built app on a real keyboard. The widget tests send the
  key events.
- The local desktop E2E (`mise run desktop:e2e`). It opens the app window,
  and the rule for this work is no window on the screen of the owner.
