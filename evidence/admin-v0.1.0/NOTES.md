## Evidence

This is the first release of the admin app
([#13](https://github.com/NakamaDevs/atode/issues/13)). The spec is
`docs/specs/gh-13-admin-site.md`. The app has no asset of its own: the
server image holds it in `/app/admin`, so it ships with
[server-v0.10.1](https://github.com/NakamaDevs/atode/releases/tag/server-v0.10.1).
The deploy, smoke, and deployed E2E output are in that release.

The admin site is `https://atode-hdd.exe.xyz:8090/`. Two locks guard it:
the exe.dev login on the private port 8090, then the server's own sign-in
with the "Atode Admin" GitHub OAuth App and the admin list
`ATODE_ADMIN_GITHUB_IDS`.

| Criterion | Check | Result | File |
|---|---|---|---|
| GH13-AC1 | `mise run smoke`: `share show marks only port 8080 public` | passed | `share-show-output.txt`, server-v0.10.1 `smoke-output.txt` |
| GH13-AC2 | `scripts/smoke.sh` unit test with a fake `ssh` (`mise run verify`) | passed | — |
| GH13-AC3 | `mise run smoke`: `the admin port asks for the exe.dev login (401)` | passed | server-v0.10.1 `smoke-output.txt` |
| GH13-AC4 | `mise run e2e:deployed`: a signed-out browser gets the exe.dev login | passed | `gh13-exe-login.png`, server-v0.10.1 `e2e-deployed-output.txt` |
| GH13-AC5 to AC13, AC17, AC20 to AC22 | server unit and integration tests (`mise run verify`) | passed | — |
| GH13-AC14 to AC16 | local E2E in Chrome with the stub GitHub (`mise run e2e`) | 67 passed, 2 skipped | `e2e-output.txt`, `gh13-sign-in.png`, `gh13-accounts.png`, `gh13-devices.png` |
| GH53 invites on the admin site | local E2E | passed | `gh53-admin-invites.png` |
| GH13-AC18 | admin build script test, and the image check in `scripts/server-image.sh` | passed | server-v0.10.1 `deploy-output.txt` |
| GH13-AC19 | manual sign-in by the owner with the real GitHub account | passed | — (see below) |

The admin sign-in on the VM reads the new OAuth settings: from the VM,
`curl http://127.0.0.1:8090/auth/github/start` answered `302` to
`https://github.com/login/oauth/authorize` with the "Atode Admin" client id
and the callback `https://atode-hdd.exe.xyz:8090/auth/github/callback`.
Before the owner wrote `shared/github-admin-oauth.env`, it answered 503.

GH13-AC19: on 2026-12-14, at about 02:34 local time, the owner signed in
at `https://atode-hdd.exe.xyz:8090` with their own GitHub account. The
owner saw "Atode admin" with their GitHub login, the Accounts list (one
account, with the links and devices counts), the Devices button, and the
Invites section with "Make an invite link". The owner did not approve a
screenshot for this folder, so this note records the confirmation in
words. That sign-in was on release `0.10.0-dc0c6a76f61a`. Release
`0.10.1-032a474ed283` changes only the server version, and its image has
the same digest
(`sha256:cfc81b560f817c20b1f3e282028c7c76912d74ffa5d19dce2e97212773a9b437`).

All screenshots come from E2E runs with synthetic users
(`atode-e2e-owner`, `atode-e2e-user`). None shows a token, a hash, or a
link URL.

Known limits:

- The E2E cannot hold an exe.dev login. So the local E2E proves the second
  lock (the admin sign-in and the admin list) with the first lock absent,
  and the deployed E2E proves only the first lock.
- A logged-in exe.dev user who is not an admin was not checked in
  production. The local E2E proves that the server refuses a GitHub user
  who is not in the admin list (GH13-AC15).

Not checked:

- A device revoke in production. The local E2E proves it (GH13-AC16). The
  owner did not revoke a real device.
