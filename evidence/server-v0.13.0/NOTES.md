## Evidence

This release lets the iOS app sign in with a passkey and get a device
session ([#22](https://github.com/NakamaDevs/atode/issues/22)). It also
holds the `customAttributes` of links
([#41](https://github.com/NakamaDevs/atode/issues/41)) and the archive
delete ([#69](https://github.com/NakamaDevs/atode/issues/69)). A second
deploy added the remote MCP endpoint `/mcp` with MCP authorization
([#51](https://github.com/NakamaDevs/atode/issues/51)) and the backup
reports ([#71](https://github.com/NakamaDevs/atode/issues/71)).

Production runs `0.13.0-0f9d94145520`, from the second deploy. The first
table is the deploy of `ddb3d5c`. The section "Second deploy" is the
deploy of `0f9d941`, and its files start with `gh51-`.

**The iOS sign-in is refused on purpose.** `ATODE_IOS_PASSKEY_ORIGINS` is
empty. The server refuses each iOS passkey sign-in, and logs the origin
that the passkey signed. A sign-in on a real iPhone measures that origin
(GH22-AC1). A later deploy sets it.

| Check | Result | File |
|---|---|---|
| `mise run verify` on `ddb3d5c`, in the pre-push hook | exit 0 | not kept |
| `mise run deploy` of `ddb3d5c`: image `0.13.0-ddb3d5ce1f2f` on `https://atode.nakamadevs.com`, GitHub deployment 8552958223. The install made `before-0.13.0-ddb3d5ce1f2f.dump` first | deployed | `deploy-output.txt` |
| Server log after the start: migrations `20261214205842728-custom-attributes` and `20261214221021772-ios-passkey-client` applied | passed | checked with `docker compose logs` |
| Schema after the deploy: `link.customAttributes` is `jsonb`, the GIN index `link_custom_attributes_idx` exists, `auth_challenge.clientId` is `text` | passed | `database-checks.txt` |
| Data before and after the deploy: 20 live links, 8 tombstones | the same | `database-checks.txt` |
| `mise run smoke`: the Apple file names `SZP43QR59Q.com.nakamadevs.atode` (200), the iOS challenge (200), the refusal of a made-up iOS answer (403), and the earlier checks | passed | `smoke-output.txt` |
| Apple CDN `app-site-association.cdn-apple.com/a/v1/atode.nakamadevs.com` | 200, names the app | checked with `curl` |
| `mise run e2e:deployed`, in the test account of #61 | 20 passed, 20 skipped | `e2e-deployed-output.txt` |

Each smoke run deletes its link with a tombstone, so the tombstone count
grows by one for each smoke run after the deploy.

### Second deploy: `0f9d941` (#51 and #71)

| Check | Result | File |
|---|---|---|
| `mise run verify` on the branch, two rebases before `0f9d941` | exit 0 | not kept |
| Script tests for the smoke check, the schema check, and the hand-made migration lines, on the last rebase | 64 passed | not kept |
| `mise run deploy` of `0f9d941`: image `0.13.0-0f9d94145520`, GitHub deployment 8554148559. The install made `before-0.13.0-0f9d94145520.dump` first | deployed | `gh51-deploy-output.txt` |
| The dump: 96,954 bytes, `pg_restore --list` reads it and finds 28 tables with data, and none of the two new tables | passed | `gh51-database-checks.txt` |
| Server log after the start: `Remote MCP: on.`, migrations applied, and only the two known warnings | passed | `gh51-database-checks.txt` |
| Migration version after the deploy: `20261215003620486-mcp-clients`, so `20261215001801185-backup-reports` ran too | passed | `gh51-database-checks.txt` |
| `mise run schema:deployed`: the tables `backup_report` and `oauth_client` and the column `client.oauthClientId` exist, `link.customAttributes` is `jsonb`, and the GIN index `link_custom_attributes_idx` has `jsonb_path_ops` | 6 passed | `gh51-schema-deployed-output.txt` |
| Data before and after the deploy: 20 live links, 10 tombstones, 1 account, 4 clients, 3 device sessions | the same | `gh51-database-checks.txt` |
| `mise run smoke`: the MCP metadata names `https://atode.nakamadevs.com/mcp` (200), `/mcp` with no token gets 401 and names its metadata, and the earlier checks | 27 passed | `gh51-smoke-output.txt` |
| `mise run e2e:deployed`, in the test account of #61 | 20 passed, 20 skipped | `gh51-e2e-deployed-output.txt` |
| MCP routes with no account: both metadata documents, `GET /mcp` gets 405, another `Origin` gets 403 | passed | `gh51-mcp-checks.txt` |
| The sign-in page for the Client ID Metadata Document of Claude Code: the server got the document from `claude.ai`, and the page shows "Claude Code", `claude.ai`, and the loopback port. A redirect URI that the document does not have gets 400 with no redirect | passed | `gh51-mcp-checks.txt` |

The page load stored one `oauth_client` row with the public document of
Claude Code. It holds no account data. The cleanup deletes it after one
day when no client signs in.

The Claude Code run with a sign-in and tool calls used a local server
(`docs/research/2026-12-14-claude-code-remote-mcp.md`).

### Rollback

`mise run rollback` alone does not work after this release. An older server
does not start on a database with a migration that it does not know. To go
back to `0.12.0-ca27c2df9d5e`, stop the server, restore
`before-0.13.0-ddb3d5ce1f2f.dump`, and then run
`mise run rollback -- 0.12.0-ca27c2df9d5e`. Links saved after the dump are
then no longer on the server. See "Roll back" in `docs/deployment.md`.

The same applies to the second deploy. To go back to
`0.13.0-ddb3d5ce1f2f`, stop the server, restore
`before-0.13.0-0f9d94145520.dump`, and then run
`mise run rollback -- 0.13.0-ddb3d5ce1f2f`. Each MCP client must then sign
in again. Nobody did this restore on production; the dump was only read
with `pg_restore --list`.

### Known warnings

- Serverpod logs at each start that the database does not match the target:
  `Missing Column "customAttributes"` and
  `Missing Index "link_custom_attributes_idx"`. #41 made both by hand,
  outside the model. They are expected.

### Problems found during the deploy

- The first smoke run failed on its own check: the Apple file has the type
  `application/json; charset=utf-8`, and the check wanted the plain type.
  The check now takes the parameter (`de3d0704`).
- The first `e2e:deployed` run failed in the setup of `m5_sync` and
  `m11_sync_changes`: the M9 bot block (`bot_blocked`, score 50) blocked
  the IP of the Mac, after two smoke runs and the E2E made refused calls on
  purpose. After the block ended, the run passed.

### Not checked

- A sign-in to `https://atode.nakamadevs.com/mcp` with a real MCP client
  and a real account (GH51-AC24). The owner does it with Claude Code.
- A token refresh by Claude Code, and Dynamic Client Registration by a
  real client. The integration tests cover both.
- `mise run e2e` on `0f9d941`. Its last run was two rebases earlier, and 2
  of 67 tests failed there on the `customAttributes` key and the GoodLinks
  highlight call. `729b49e1` changed those tests later.

- A passkey sign-in on a real iPhone. That needs the mobile 0.6.0 build in
  TestFlight and the owner.
- The released extension, CLI, desktop, and mobile apps against this
  server.
