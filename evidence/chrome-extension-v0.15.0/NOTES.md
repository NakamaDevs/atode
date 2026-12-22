## Evidence

Three reports from Kei ([@kei-kusanagi](https://github.com/kei-kusanagi)).

- A click on the Atode button opens the panel and saves nothing. "Save this
  page" saves the page ([#101](https://github.com/NakamaDevs/atode/issues/101),
  spec `docs/specs/gh-101-open-without-save.md`).
- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  ([#102](https://github.com/NakamaDevs/atode/issues/102), spec
  `docs/specs/gh-102-youtube-parameters.md`). `ybp` stays on `/premium`,
  where YouTube uses it to select the plan.
- "Search" next to the search field runs the search, as Enter does. An
  empty field shows the newest links again
  ([#103](https://github.com/NakamaDevs/atode/issues/103), spec
  `docs/specs/gh-103-search-button.md`).

| Check | Result | File |
|---|---|---|
| Unit tests of the extension | 178 passed | none |
| Local E2E (`mise run e2e`) on `8c007a12`, the 0.15.0 build, headless Chrome | 108 passed, 3 skipped | `e2e-output.txt` |
| GH101-AC1, AC2, AC4, GH102-AC6, GH103-AC1, AC2 in that run | passed | `e2e-output.txt` |
| GH102-AC5: two `ybp` values are one link on the server | passed | none |
| The panel after a click, and after "Save this page" | looked at | `panel-open.png`, `panel-saved.png` |

The checks of #101 and #103 use the real toolbar popup, which
`chrome.action.openPopup()` opens. GH102-AC6 failed on the build before the
change: the second save made a new link.

`8c007a12` is a local commit from before the last rebase, so it is not on
`main`. The release has the same product code. Only changelogs, evidence, and
the self-hosting compose file changed after the run. The two images are from
an earlier build of 0.15.0.

Known limits:

- Links that are stored already keep their old key. A YouTube link with one
  of these parameters gets a second entry one time, when a person saves it
  again ([#122](https://github.com/NakamaDevs/atode/issues/122)).
- Another client, such as the CLI, gets the YouTube rule in its next
  release. Until then it can still add a second link.

Not checked:

- A real press of the toolbar button.
- The desktop acceptance (`mise run acceptance:desktop`). Its script has the
  new steps, but it opens a visible Chrome window and did not run.
- The deployed E2E. It restarts the production server.
- YouTube pages while signed in. The measurements of `ybp` are signed out.
