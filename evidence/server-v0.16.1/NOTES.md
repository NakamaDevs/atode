## Evidence

Production runs this version since 2026-12-22, 06:25 UTC. The deployed build
is `0.16.1-318a2d4e940c`. The tag is on a later commit, which adds this
evidence.

A client with no connection keeps a new save and sends it later. Before this
version, that save cleared a link that the server already had
([#111](https://github.com/NakamaDevs/atode/issues/111), spec
`docs/specs/gh-111-offline-save-merge.md`). The link lost its tags, read time,
archive time, favorite, and `customAttributes`. The merge now keeps them.

The server merges the states of every client. So this version corrects the
installed Chrome extension, mobile app, desktop app, and CLI with no update of
them. There is no migration.

| Check | Result | File |
|---|---|---|
| Before the fix: the new unit tests | failed, as expected | `before-fix-unit-output.txt` |
| Before the fix: an offline save in Chrome and in the CLI, with a real local server | both failed: each field was empty | `before-fix-e2e-output.txt` |
| The same two E2E checks with the fix | passed | `e2e-rerun-output.txt` |
| Full local E2E | 103 passed, 3 skipped, **1 failed**, see below | `e2e-local-output.txt` |
| `mise run verify`, with the Postgres test of GH111-AC5 | passed before the push | none |
| Production before and after the deploy | the same migrations, live links, articles, accounts, and clients | `before.txt`, `after.txt` |
| `mise run deploy` | installed | `deploy-output.txt` |
| `mise run schema:deployed` | passed | `schema-deployed-output.txt` |
| `mise run smoke` | passed | `smoke-output.txt` |
| `mise run e2e:deployed`, with an offline save in Chrome against production | 27 passed, 50 skipped | `e2e-deployed-output.txt` |
| Production after the checks | the same counts, and one more deleted link: the tombstone of the smoke check | `end.txt` |

In `before-fix-unit-output.txt`, the extension test failed to compile, because
an import was missing. With the import and without the fix, it failed on the
lost fields. That second run has no file.

### The failed local check

GH77-AC58 has a limit of 3 s from the sign-in to the first links of the web
app, with 150,000 links. The full run took 3.9 s, while other work ran on the
Mac. The check passed alone with 2.1 s (`e2e-rerun-output.txt`).

### Limits

- A link that lost its fields before this version does not get them back.
- A change that a person makes to the local copy before the sync is a real
  change. For example, new tags replace the stored tags.

### Not checked

- An offline save on a real phone and in the desktop app. Their sync code has
  unit tests for this case (GH111-AC6). The desktop app uses the sync code of
  the CLI.

### Later deploys of 0.16.1

Two more builds of 0.16.1 went to production on 2026-12-22, before this
release. Neither has a migration.

| Build | Change | Deployed (UTC) |
|---|---|---|
| `0.16.1-7a2e1202d617` | The page `/privacy` with the privacy policy ([#84](https://github.com/NakamaDevs/atode/issues/84)) | 07:06:58 |
| `0.16.1-36553e83925c` | The server accepts the sign-in of the Chrome Web Store item `demonegdocanclehldpdkjjfacaddibe` too (#84) | 07:53:47 |

Production runs `0.16.1-36553e83925c`. The later commits change only the
Chrome extension and the evidence, so the server code of this tag is the
code in production.

Checks of these two deploys:

- The unit tests of the privacy page: 13 passed. `mise run verify` passed
  before each push.
- After each deploy, read-only: `/privacy` answered 200 with the effective
  date, and `/livez`, `/`, and `/delete-account` answered 200. After the
  second deploy, `ATODE_EXTENSION_IDS` had both extension IDs.
- Not run after these two deploys: `mise run smoke` and
  `mise run e2e:deployed`. A sign-in through the Store item was not tried.
