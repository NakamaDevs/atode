## Evidence

### The newest links and a search for a client with a token (#77)

A client with a token can read its newest links and search them, in pages:
`link.recent` and `link.search`
([#77](https://github.com/NakamaDevs/atode/issues/77), spec
`docs/specs/gh-77-scale.md`, Part 4). The Chrome extension 0.13.0 uses
them in place of a full sync. The search lets Postgres drop the rows that
cannot match before the check in Dart.

The deploy of `437bfaef` also carried the web archive cursor (`dad5b97c`)
with the migration `20261215074340835-link-archived-at-index`, and the
iOS GitHub hand-off (`e04e1932`). Their own evidence is not in the
`gh77-` files.

| Check | Result | File |
|---|---|---|
| The server tests of the two calls (`link_recent_test.dart`, GH77-AC29 to GH77-AC34) | passed in `mise run verify` on `437bfaef` | none |
| Production before: `0.14.0-1a04b67bfea1`, migration `20261215053420144-article-text`, 22 live links, 15 tombstones, 1 account, 6 clients, no `link_account_archived_at_idx`, no deploy in progress | recorded | `gh77-ondemand-before.txt` |
| `mise run deploy` of `437bfaef`: release `0.14.0-437bfaef4c3b`, GitHub deployment 8565566473. The install made `before-0.14.0-437bfaef4c3b.dump` first | deployed | `gh77-ondemand-deploy-output.txt` |
| Production after: migration `20261215074340835-link-archived-at-index`, the index exists, the same counts of live links, accounts, and clients. The dump has 110,778 bytes and `pg_restore --list` reads it. It was not restored | passed | `gh77-ondemand-after.txt` |
| `mise run schema:deployed` | passed | `gh77-ondemand-schema-deployed-output.txt` |
| `mise run smoke` | passed | `gh77-ondemand-smoke-output.txt` |
| `mise run e2e:deployed`, with the built extension 0.13.0 | 21 passed, 23 skipped | `gh77-ondemand-e2e-deployed-output.txt` |

The tombstones went from 15 to 16. The smoke check saves one link and
deletes it.

The server log had two error lines after the start, both on the `device`
endpoint at the time of the smoke check: a refused refresh and a token
that was not traded. They agree with the negative checks of the smoke
check. This was not proved line by line.

Not checked on production: the two calls with a large account. The
production account has 22 links. The numbers for 150,000 links are from a
local server, in `docs/research/2026-12-15-load-150k-links.md`.

To go back to `0.14.0-1a04b67bfea1`: stop the server, restore
`before-0.14.0-437bfaef4c3b.dump`, then run
`mise run rollback -- 0.14.0-1a04b67bfea1`. The older server does not
start on a database with a migration that it does not know.

### The archive view in pages (#69 review fix)

`account.archivedPage(cursor, limit)` gives the archived links of the web
session one page at a time, newest archive first, with a keyset cursor on
`("archivedAt", id)`. The migration
`20261215074340835-link-archived-at-index` adds
`link_account_archived_at_idx`. `account.archivedLinks` stays for older
web builds. The web app 0.6.0 uses the new call. Commit `dad5b97c`,
deployed with `437bfaef` above.

| Check | Result | File |
|---|---|---|
| `test/integration/account_endpoint_test.dart` on `437bfaef`, a private local database: GH69-AC18 (each archived link once, newest archive first; a delete between two pages skips no row; a bad cursor or limit, or no session, is refused) | 28 passed | `gh69-archive-cursor-tests.txt` |
| Production after the deploy: the migration and the index exist | passed | `gh77-ondemand-after.txt` |
| The web E2E with "Show more" (500, 1,000, then 1,001 archived links) | 3 passed | `evidence/web-v0.6.0/` |

Not checked on production: `archivedPage` itself. The deployed E2E cannot
sign in to the web app through GitHub, and the production account has few
archived links.

### The deploy before the GoodLinks import (#77, #97)

`main` at `30e84098` went to production before the import of #41. It is
later than the tag `server-v0.15.0`, so its release name is
`0.15.0-30e840985c11`. It carries `omit` on `link.changes` (#77),
`link.find` (#97), `account.findLinks` (#99), and the mirror mode (#86).
The one new migration is `20261215183000000-link-search`.

| Check | Result | File |
|---|---|---|
| Production before: `0.14.0-437bfaef4c3b`, migration `20261215074340835-link-archived-at-index`, 30 live links, 16 tombstones | recorded | `gh77-preimport-before.txt` |
| `mise run deploy`: GitHub deployment 8593938866. The install made `before-0.15.0-30e840985c11.dump` first | deployed | `gh77-preimport-deploy-output.txt` |
| Production after: the new migration, the function `atode_link_search`, and the valid indexes `link_search_idx` and `article_search_idx`; the same link counts. The dump has 120,628 bytes and `pg_restore --list` reads it. It was not restored | passed | `gh77-preimport-after.txt` |
| `mise run schema:deployed` | passed | `gh77-preimport-schema-deployed-output.txt` |
| `mise run smoke` | passed | `gh77-preimport-smoke-output.txt` |
| `mise run e2e:deployed`, with the `link.find` check | 26 passed, 34 skipped | `gh77-preimport-e2e-deployed-output.txt` |
| `link.changes` with and without `omit: ["goodlinks"]`, pages of 500 links in a synthetic account that the check deleted | 296,590 and 811,548 bytes of JSON; 321 and 401 ms (median of 10) | `gh77-preimport-phone-page.txt` |

`schema:deployed` does not check the two new indexes yet (#98). They were
checked with SQL. The tombstones went from 16 to 17: the smoke check saves
one link and deletes it.

The server log had 8 errors: 4 "Not authorized" and 4 `TokenNotTraded`.
They agree with the negative checks of the smoke check and the E2E. This
was not proved line by line.

Not checked on production: the mirror mode, and `account.findLinks`
with a large account.

To go back to `0.14.0-437bfaef4c3b`: stop the server, restore
`before-0.15.0-30e840985c11.dump`, then run
`mise run rollback -- 0.14.0-437bfaef4c3b`. The restore removes every link
that was saved after the deploy.
