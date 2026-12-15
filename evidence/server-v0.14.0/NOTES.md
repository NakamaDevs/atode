## Evidence

This folder collects the evidence of the deploys that go into the server
release 0.14.0. Each change adds its own section, and its files have its
issue number as a prefix.

## #77: 150,000 links in one account

Issue: [#77](https://github.com/NakamaDevs/atode/issues/77). Spec:
[GH-77](../../docs/specs/gh-77-scale.md). Results note:
[load test with 150,000 links](../../docs/research/2026-12-15-load-150k-links.md).

Two deploys of #77 went to production on 2026-12-15, before the 0.14.0
release. The image tags still say `0.13.0`, because the version of the
server was 0.13.0 then.

### First deploy: the remote MCP queries and the index

Commit `08584bea`. The remote MCP tools `search_links`, `list_links`, and
`get_link` no longer load every link of the account. The migration
`20261215022900183-link-saved-at-index` adds the index
`link_account_saved_at_idx`.

| Check | Result | File |
|---|---|---|
| `mise run load:links` on `98841757`, before the fix, 150,000 links | MCP search 4.7 s to 6.9 s, server peak 722 MiB | `gh77-load-before.txt` |
| `mise run load:links` on the fix, 150,000 links | `Load check passed.` MCP search at most 0.3 s, server peak 70 MiB | `gh77-load-after.txt` |
| `mise run verify`, in the pre-push hook | exit 0 | not kept |
| Production before: `0.13.0-0f9d94145520`, migration `20261215003620486-mcp-clients`, 20 live links, 11 tombstones, no index | recorded | `gh77-index-before.txt` |
| `mise run deploy`: image `0.13.0-08584bea0626`, GitHub deployment 8556071074 | deployed | `gh77-index-deploy-output.txt` |
| The install made `before-0.13.0-08584bea0626.dump` (102,246 bytes) first. `pg_restore --list` reads it. It was not restored | readable | `gh77-index-dump.txt` |
| Production after: migration `20261215022900183-link-saved-at-index`, the index exists, the same counts of links, tombstones, accounts, clients, and device sessions | passed | `gh77-index-after.txt` |
| `mise run schema:deployed`: 7 checks, with the new index, the `customAttributes` column, and its GIN index | passed | not kept |
| Server log after the start: `Remote MCP: on.` and only the two known `customAttributes` warnings | passed | checked with `docker compose logs` |
| `mise run smoke` | 27 passed | `gh77-index-smoke-output.txt` |
| `mise run e2e:deployed` | 20 passed, 21 skipped | `gh77-index-e2e-deployed-output.txt` |

### Second deploy: the minimum client version

Commit `0780a1ce`. With the setting `ATODE_MIN_CLIENT_VERSIONS`,
`link.changes` and `link.list` refuse a client build below a minimum
version. The deploy has no migration.

**The setting is off in production.** `shared/guard.env` has no
`ATODE_MIN_CLIENT_VERSIONS` line, so the server checks no build. No
installed client sends a build yet. With the setting on, each of them
stops its pull at once.

| Check | Result | File |
|---|---|---|
| The unit tests and the HTTP tests of the guard (GH77-AC8 to AC14) | passed in `mise run verify` | not kept |
| `mise run verify` on the pushed head | exit 0, in the pre-push hook. One earlier run failed in `test_gh48_ac6`, a test of the development stack that lost a port to another process; it passed alone | not kept |
| Production before: `0.13.0-08584bea0626` | recorded | `gh77-guard-before.txt` |
| `mise run deploy`: image `0.13.0-0780a1ce8d9f`, GitHub deployment 8557268538 | deployed | `gh77-guard-deploy-output.txt` |
| Production after: the same migration, schema, and counts as before | passed | `gh77-guard-after.txt` |
| `mise run schema:deployed` | passed | not kept |
| `mise run smoke`. It calls `link.list` with no build, so the feed still answers a client of today | 27 passed | `gh77-guard-smoke-output.txt` |
| `mise run e2e:deployed` | 20 passed, 21 skipped | `gh77-guard-e2e-deployed-output.txt` |

## #79: gzip on the server answers

Issue: [#79](https://github.com/NakamaDevs/atode/issues/79). Spec:
[GH-79](../../docs/specs/gh-79-gzip-answers.md).

Commit `ab35d22f`. A middleware compresses each answer of at least 1,024
bytes of a text, JSON, JavaScript, XML, or SVG type with gzip, when the
client asks for it. The deploy has no migration. Rollback step, not used:
`mise run rollback -- 0.13.0-0780a1ce8d9f`.

| Check | Result | File |
|---|---|---|
| `mise run load:links` on `6e3f88e2`, before, 150,000 links | first sync 244.5 MB on the wire, page median 48 ms, P95 65 ms, peak 97 MiB | `gh79-load-before.txt` |
| `mise run load:links` with the change, 150,000 links | first sync **13.0 MB** on the wire of 244.5 MB of JSON, page median 51 ms, P95 69 ms, peak 100 MiB | `gh79-load-after.txt` |
| Unit and HTTP tests GH79-AC1 to AC5, and the load tool tests GH79-AC6 | passed in `mise run verify`, in the pre-push hook of `ab35d22f` | not kept |
| `mise run deploy`: image `0.13.0-ab35d22f9f88`, GitHub deployment 8557904220, status `success` | deployed | `gh79-deploy-output.txt` |
| `mise run schema:deployed` | passed | `gh79-schema-output.txt` |
| `mise run smoke` | passed | `gh79-smoke-output.txt` |
| `mise run e2e:deployed`. The Dart client and the extension sync through the compressed answers | 20 passed, 21 skipped | `gh79-e2e-deployed-output.txt` |
| Production sizes before and after: `main.dart.js` 393,610 bytes to 117,117 on the wire, a weak ETag, `304` with it, and no gzip when the client does not ask | passed | `gh79-sizes.txt` |

The deployed E2E deletes its own synthetic test account
(00000000-0000-4000-8000-000000006101) with SQL, as before. No other row
was deleted.

### Not checked

- The guard with the setting on in production.
- The load test on the VM. It ran on a Mac with a local database.
- `mise run e2e` on these commits.
- A sync page of a real account in production with gzip. A page of the
  synthetic test account is under 1,024 bytes, and the owner's token was
  not used. The local load test measures the sync pages.
