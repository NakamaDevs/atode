## Evidence

This release adds the note and the tags of a link to the desktop reader
(#73, step 4a). Under the summary, "Write a note" keeps a note of up to
4,000 characters, and "Add a tag" and the × of a tag change the tags. A
list is a tag. The spec is `docs/specs/gh-73-desktop-reader.md`
(GH73-AC15 to AC21).

The note goes into the `atode` namespace of `customAttributes`. The
`goodlinks` namespace never changes. The note is saved on the Mac first.
The local sync keeps the last `atode` value of each link in a queue, and
sends it with `link.putAttributes` before it pushes the link states. The
server then replaces only that namespace. A server before 0.13.0 does
not know the call: it answers HTTP 400. The queue then waits, the other
changes still sync, and the status line says "Synced. Notes wait for a
newer server." A queued note counts in "not synced". The tags use the
tags field and its own clock, as before.

The macOS build is still **not signed with a Developer ID and not
notarized**. `docs/desktop.md` tells you how to open it.

| Check | Result | File |
|---|---|---|
| `mise run desktop:check`: analysis, format, 6 theme tests and 106 desktop tests. They include the note in the atode namespace with the goodlinks namespace unchanged, an empty note, the 4,000 character limit, the 64 KiB limit of the link, the tags, and a server with no `putAttributes` (GH73-AC15, AC16, AC18, AC20, AC21) | passed | `desktop-check-output.txt` |
| The `atode_cli` sync tests: the queue, calls of 100 and 50 before the push, `notFound`, a value changed during the call, a pull that keeps the queued value, HTTP 400, another error, and the existing sync tests (GH73-AC15 to AC20) | passed, 35 tests | `atode-cli-sync-test-output.txt` |
| The reader with a note and two tags, in the light and the dark theme, drawn by the screenshot test with synthetic data on `atode.example` | looked at | `desktop-reader-notes-light.png`, `desktop-reader-notes-dark.png` |

Every file holds synthetic data only. The home folder is written as `~`.

Not verified:

- A sync of a note with a real server. The tests use a fake
  `putAttributes` with the rules of GH-41 Decision 8. I did not check
  which server version production runs.
- The HTTP 400 of an old server, end to end. The answer comes from the
  Serverpod 3.4.13 and 4.2.0 source (`MethodNotFoundException` gives
  `Response.badRequest`). The tests throw that error.
- Two devices that change the note of one link before they sync. The
  later `putAttributes` call wins the namespace. Only the desktop app
  writes it now.
- The local desktop E2E (`mise run desktop:e2e`). It opens the app window,
  and the rule for this work is no window on the screen of the owner.
