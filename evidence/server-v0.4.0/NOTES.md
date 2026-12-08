## Evidence

This release fixes two M11 (#7) problems that the local code review found
after server 0.3.0 was cut:

- `link.update` failed with error 500 when a client clock was 4 to 5 minutes
  fast. The state kept its `savedAt`, but a later clock was set back to the
  server's clock, which was before that `savedAt`. Each later sync from that
  client then failed the same way. Now such a clock gets the `savedAt`.
- `link.save` kept a `savedAt` far in the future. Since M11 `savedAt` is a
  merge clock, so a fast clock could win every later merge and keep a link
  from being deleted. Now `save` limits it like `update` does (M11-AC8).

The 0.3.0 notes said that no deployed scenario checked M11. This release
adds one: `e2e/scenarios/m11_sync_changes_test.dart` (M11-AC20 and AC21)
runs the extension against production and checks `link.update`,
tombstones, and `link.changes`.

Deployed `0.4.0-98415edb5f63` to https://atode-hdd.exe.xyz on 2026-12-08 at
about 10:27 UTC (GitHub deployment 8375473611). That is the commit before
this release's evidence and changelog commits. See `deploy-output.txt`.

| Check | Result | File |
|---|---|---|
| Smoke against production | passed | `smoke-output.txt` |
| Deployed E2E (`mise run e2e:deployed`, extension 0.4.0 against production) | 19 passed, 2 skipped (they need the local stub GitHub) | `e2e-deployed-output.txt` |
| M11-AC20 (1): read and archive in the popup reach the server | passed in production | `e2e-deployed-output.txt` |
| M11-AC20 (2): read, tags, and favorite from another client reach the popup | passed in production | `e2e-deployed-output.txt` |
| M11-AC20 (3): a delete in the popup is a tombstone on the server | passed in production | `e2e-deployed-output.txt` |
| M11-AC20 (4): a delete from another client leaves the popup | passed in production | `e2e-deployed-output.txt` |
| M11-AC20 (5): after a reset the deleted links stay deleted | passed in production | `e2e-deployed-output.txt` |
| M11-AC8: the two fixes above | integration tests in `mise run verify` | `link_sync_test.dart` |

The run deletes the links it saved when it ends, tombstones included.

Known limits, also in `docs/specs/m11-sync-changes.md`:

- When two offline clients send states from different saves of one link,
  a stale delete can still remove the new save.
- Every write takes one lock for all accounts, so a large sync after a
  reset makes other writers wait.
- A rollback below `server-v0.3.0` needs the `before-<release>.dump`
  restore. See `docs/deployment.md`.

What I did not check in production:

- The two fixes themselves. A fast client clock is hard to make in the
  deployed run; the integration tests cover both.
- A web app write through `link.update`. The web session can only read
  (M10-AC6).
