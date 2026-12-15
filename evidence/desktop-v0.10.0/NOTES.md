## Evidence

This release has these changes.

1. **The article text from the server (#73, step 3).** The reader opens at
   once and shows "Loading the article text…". Then it asks the server for
   the text of the one link with `article.read`. When there is no text, the
   reader says why: no text on the server, no sign-in, a server with no
   `article` endpoint (HTTP 404), or a failed call with **Try again**. A
   late answer for another link is dropped. The app keeps the last 20
   texts in memory, and it writes no text to disk. The spec is
   `docs/specs/gh-73-desktop-reader.md` (GH73-AC25 to AC30).
2. **Two Macs keep the work of both (#82).** Each part of the `atode`
   namespace has its own time. A delete of a highlight leaves a tombstone.
   The sync pulls before it sends the queue, and it merges a pulled value
   into the queue by highlight. The production server merges in the same
   way since deploy `1a04b67b` (#83). The specs are
   `docs/specs/gh-82-atode-attributes-merge.md` and
   `docs/specs/gh-83-server-atode-merge.md`.

3. **Two fixes of the #69 review.** "Open link" opens only an `http` or
   `https` link in the browser (fe8f6f31). The reader sorts the
   highlights in one fixed order, and a highlight with no time comes last
   (ed693d32). Their tests are `apps/desktop/test/open_link_test.dart`
   and `apps/desktop/test/reader_test.dart`, in the desktop check.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, the theme tests and the desktop tests. They include the loading line, the text from the server, no text, no sign-in, HTTP 404, a failed call and Try again, a late answer, and the memory cache (GH73-AC25 to AC30), the times and tombstones of the reader writes (GH82-AC9), and the http and https rule of Open link and the highlight order of the #69 review | passed, 120 desktop tests | `desktop-check-output.txt` |
| `atode_core` merge tests: the writes with times, the note, highlights by id, the merge in both orders, and the end of old tombstones (GH82-AC1 to AC5) | passed, 18 tests | `atode-core-merge-test-output.txt` |
| `atode_cli` tests of the sync order, the merge of a pulled value into the queue, two devices on one fake server (GH82-AC6 to AC8), and `readArticle` (GH73-AC25 to AC28) | passed, 17 tests | `atode-cli-test-output.txt` |
| The reader with the article text from a fake server, in the light and the dark theme, drawn by the screenshot test with synthetic data on `atode.example` | looked at | `desktop-reader-light.png`, `desktop-reader-dark.png` |
| The reader after a failed article call, with Try again | looked at | `desktop-reader-article-failed-light.png`, `desktop-reader-article-failed-dark.png` |
| Server 0.14.0 answers `article.read` with HTTP 404 (`ServerpodClientNotFound`): a local server at the tag `server-v0.14.0` with Postgres | measured | (#73 comment) |
| The server merge on production with a synthetic test account (`mise run e2e:atode-merge:deployed`) | passed | (#83 comment) |

Every file holds synthetic data only. The home folder is written as `~`.

Not verified:

- The article text of a real link. Production has no article text until
  a CLI release with the GH-41 import and a real import run. Until then,
  each link shows "Atode has no text of this article".
- A sync of two real Macs. The tests use two devices on one fake server.
- The local desktop E2E (`mise run desktop:e2e`). It opens the app window,
  and the rule for this work is no window on the screen of the owner.
