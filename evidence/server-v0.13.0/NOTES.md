## Evidence

This release lets the iOS app sign in with a passkey and get a device
session ([#22](https://github.com/NakamaDevs/atode/issues/22)). It also
holds the `customAttributes` of links
([#41](https://github.com/NakamaDevs/atode/issues/41)) and the archive
delete ([#69](https://github.com/NakamaDevs/atode/issues/69)).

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

### Rollback

`mise run rollback` alone does not work after this release. An older server
does not start on a database with a migration that it does not know. To go
back to `0.12.0-ca27c2df9d5e`, stop the server, restore
`before-0.13.0-ddb3d5ce1f2f.dump`, and then run
`mise run rollback -- 0.12.0-ca27c2df9d5e`. Links saved after the dump are
then no longer on the server. See "Roll back" in `docs/deployment.md`.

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

- A passkey sign-in on a real iPhone. That needs the mobile 0.6.0 build in
  TestFlight and the owner.
- The released extension, CLI, desktop, and mobile apps against this
  server.
