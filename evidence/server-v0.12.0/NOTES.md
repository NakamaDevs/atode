## Evidence

This release moves the server from Serverpod 3.4.13 to Serverpod 4.2.0
([#63](https://github.com/NakamaDevs/atode/issues/63)). The migration
`20261214102304395-upgrade-4-0` adds columns, tables, and indexes to the
tables of Serverpod itself. It changes no Atode table.

**Email recovery is included but turned off.** This version still holds
[#55](https://github.com/NakamaDevs/atode/issues/55) with email off until
the owner validates it. Smoke shows `recovery email is off ... (503)`.

| Check | Result | File |
|---|---|---|
| `mise run verify` on the release commit `ca27c2d` | exit 0 | not kept |
| `mise run e2e`, local server with Serverpod 4.2.0 | 67 passed, 2 skipped | `e2e-output.txt` |
| `mise run deploy` of `ca27c2d`: image `0.12.0-ca27c2df9d5e` on `https://atode.nakamadevs.com`, GitHub deployment 8548550168. The install made `before-0.12.0-ca27c2df9d5e.dump` first | deployed | `deploy-output.txt` |
| Server log after the start: `SERVERPOD version: 4.2.0`, the migration applied, 0 container restarts | passed | checked with `docker compose logs` |
| Data before and after the deploy: 20 live links, 7 tombstones, highest change position 707 | the same | checked with `psql` |
| `mise run smoke`: 401 for a call with no token, the GitHub sign-in redirect, the sign-in metadata, the passkey refusal, save and list with the token | passed | `smoke-output.txt` |
| `mise run e2e:deployed`, in the test account of #61 | 20 passed, 19 skipped | `e2e-deployed-output.txt` |
| `list` on the VM in the request form of the 3.4.13 client (method in the body) and of the 4.2.0 client (method in the path) | 200 and 200 | checked with `curl` |
| Sync of the released desktop app (client 3.4.13, device session) at 21:01:47Z, 4 minutes after the deploy | no error, the device session was used | read from the app's sync state |

### Rollback

`mise run rollback` alone does not work after this release. In a local
test with synthetic data, the 0.11.0 server did not start on a database
that 0.12.0 had migrated: "DB has migration version
20261214102304395-upgrade-4-0 registered but it is not found in the project
files". To go back to 0.11.0, stop the server, restore
`before-0.12.0-ca27c2df9d5e.dump`, and then run
`mise run rollback -- 0.11.0-743fe3afb0e7`. Links saved after the dump are
then no longer on the server. The steps are in the
[rollback note of #63](https://github.com/NakamaDevs/atode/issues/63#issuecomment-7713070188).

### Changes of behavior

- Serverpod 4 reads a token only from the `Authorization` header, not from
  the `auth` parameter of the query or the body. `/livez` checks no user
  token. M9-AC10 says this now.
- The image entry point is `/app/bin/main`, with native libraries in
  `/app/lib`.

### Not checked

- A complete sign-in with GitHub or a passkey on production. The smoke
  check covers the redirect, the metadata, and a refused passkey answer. The
  local E2E covers the complete flows.
- The released extension, CLI, and mobile app against this server. Only
  the released desktop app was seen to sync.
- The full `mise run verify` was not run again after the last rebase on
  `main` before the push. The release workflow runs it.
