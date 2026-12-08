## Evidence

This release is M11 (#7): read, archive, and deletes now sync between the
extension and the Atode server, not only new links. Tags and favorite sync
too when another client changes them; the extension has no editor for them
yet. When two clients change the same field before they sync, the later
change wins. A deleted link stays deleted, also after a server URL change.

It needs server 0.3.0 or later (`link.update` and `link.changes`). With an
older server the sync fails and local saves still work.

The first sync after the update sends every local link once, so read and
archive changes made with 0.3.0 or older reach the server.

Both E2E runs are on commit `98415ed`, which has every extension change in
this release.

| Check | Result | File |
|---|---|---|
| Unit tests (`apps/chrome_extension`, in `mise run verify`) | 106 passed | none |
| Local E2E (`mise run e2e`, real Chrome and a local server) | 21 passed | `e2e-output.txt` |
| Deployed E2E (against production server 0.4.0) | 19 passed, 2 skipped (they need the local stub GitHub) | `e2e-deployed-output.txt` |
| M11-AC20 (1) to (5): changes and deletes both ways, and a reset | passed locally and in production | both files |
| M11-AC19: version 0.4.0, the permissions do not change | passed | `extension_build.py` tests in verify |

The local code review found two defects before this release, and both are
fixed with tests:

- A link that you deleted while sync failed, and then saved again, was
  deleted on every client at the next sync.
- A state from the server could overwrite a popup change that was being
  written at the same moment. The popup and the sync now share one lock.

What I did not check:

- The upgrade path from an installed 0.3.0 in a real browser profile. A
  unit test covers it (M11-AC18).
- A sync with very many changes through the exe.dev proxy, which allows
  about one POST each second. That is #38.
