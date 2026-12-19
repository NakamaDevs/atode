# Server deployment on exe.dev

The Atode server runs on the exe.dev VM `atode-hdd`. Its URL is
`https://atode.nakamadevs.com`, a DNS-only CNAME to the VM name
`atode-hdd.exe.xyz`, which also still answers. ssh always goes to
`atode-hdd.exe.xyz`. `scripts/atode-hosts.sh` holds both names for the
scripts. Spec: [M7](specs/m7-exe-dev-deploy.md), and the move in
[GH-31](specs/gh-31-custom-domain.md). Issues:
[#9](https://github.com/NakamaDevs/atode/issues/9),
[#31](https://github.com/NakamaDevs/atode/issues/31).

The server's public origin is the new name. On the old name, browser paths
(sign-in, sign-out, the web app) get `308` to the new name, because their
cookies belong to one host, and API calls are answered as before. Compose
sets `ATODE_LEGACY_HOSTS=atode-hdd.exe.xyz` for that. The OAuth App accepts
both callback URLs until the old name goes.

The owner decided the frame on 2026-12-07:

- Only the Serverpod API port (8080) is public. Every API call needs an Atode
  token. Since M8 ([#11](https://github.com/NakamaDevs/atode/issues/11)), each
  token belongs to one client of one account.
- The owner deploys from the Mac with `mise run deploy` over ssh. There is no
  CI deploy and there are no GitHub secrets.
- Since [#15](https://github.com/NakamaDevs/atode/issues/15), each deploy and
  each rollback records a GitHub deployment for the `production` environment.
  See the repository's Deployments page.

## What runs where

The VM uses the default exe.dev image: Ubuntu 24.04 on x86_64, Docker 29 with
Compose v2, and systemd. Its only address is private (`10.42.0.42/16`), so
traffic reaches it only through the exe.dev HTTPS proxy and the exe.dev ssh
gateway.

Docker Compose (`deploy/compose.yaml`, project `atode`) runs two services:

| Service | Image | Port |
|---|---|---|
| `server` | `atode-server:<release>`: the Dart AOT binary on `cgr.dev/chainguard/glibc-dynamic`, pinned by digest | `127.0.0.1:8080` (API and web app) and `127.0.0.1:8090` (admin site) on the VM |
| `postgres` | `cgr.dev/chainguard/postgres`, pinned by digest (PostgreSQL 19.0) | none, Compose network only |

The server publishes its ports on loopback only. The exe.dev proxy connects
to the VM over loopback, so it still reaches them, but nothing on the private
network does. No Insights server is configured. The Serverpod web server runs
the admin site on port 8090 (see [Admin site](#admin-site)).

The same port also serves the web app (M10, `apps/web`) at `/` of the
server URL. Sign-in in it works where GitHub sign-in works (see above).
`scripts/server-image.sh` compiles it into
`/app/web` in the image, and the server reads that directory once at start
(`ATODE_WEB_DIR`, default `web`). So the web app deploys and rolls back with
the server, and it shares the API's origin, cookie, and rate limits.

Development and the server tests use PostgreSQL 17.12
(`scripts/server-db-up.sh`). The Chainguard free tier has only the newest major
version, so production runs 19.0. The smoke check and the deployed E2E cover
19.0. The server tests do not.

## Files on the VM

Everything is under `/home/exedev/atode`:

- `incoming/<release>/` holds an upload until `install-exe.sh` copies it. A
  good install deletes it. After a failed install it stays, and the next
  `mise run deploy` of that release replaces it.
- `releases/<version>-<commit>/` holds one release: `compose.yaml`,
  `install-exe.sh`, `backup.sh`, `release.env`, `.env`, and `release.json`.
  A good install deletes the image archive, because the image is loaded. A
  release is never changed.
- `current` links to the active release.
- `shared/` (mode 700) holds what outlives a release. Each file has mode 600:
  - `api-token`: the M7 API token. Since M8 it is the token of the owner's
    "Migrated client".
  - `db-password`: the Postgres password.
  - `postgres.env`: the Postgres container environment (the password only).
  - `server.env`: the server container environment (the database password and
    the token).
  - `smoke-header`: the `Authorization` header that the install check reads.
  - `access.env`: the owner's GitHub id and login, and the allowlist (M8).
  - `github-oauth.env`: the OAuth App's client id and secret (M8). The owner
    writes it. Until it exists, sign-in answers 503.
  - `github-admin-oauth.env`: the "Atode Admin" OAuth App's client id and
    secret (#13). The owner writes it. Until it exists, the admin sign-in
    answers 503.
  - `email.env`: the sender of the recovery email (#55): the sender
    address, the Cloudflare account ID, and the API token. The owner writes
    it. Until it exists, the server sends no email.
  - `backups/`: the database backups.
- The Postgres data is in the Docker volume `atode_pgdata`.

The first install generates the token and the database password with
`openssl rand -hex 32`, and copies `deploy/owner.env` to `access.env`. Later
installs keep these files, and set `access.env`, `github-oauth.env`, and
`email.env` to mode 600.

## Read the API token

This is the token of the owner's "Migrated client". Clients get new tokens
from the web app ([#12](https://github.com/NakamaDevs/atode/issues/12)). Paste
the token into the extension's Options page. This command copies it to
the clipboard and does not show it:

```sh
ssh atode-hdd.exe.xyz cat atode/shared/api-token | pbcopy
```

Never paste the token into a log, a commit, an issue, or a chat.

## Deploy

From a clean worktree on the Mac:

```sh
mise run dart:get
mise run deploy
```

A new worktree needs `mise run dart:get` first. Without
`.dart_tool/package_config.json`, Dart looks in the parent folders and takes
the packages of the main checkout, which can be another commit. The first try
to deploy 0.16.0 stopped at this with compile errors. `deploy.sh`,
`server-image.sh`, and the web, admin, CLI, desktop, and extension builds now
refuse a worktree without that file (`scripts/dart-packages-check.sh`).

`scripts/deploy.sh` does these steps:

1. It checks that GitHub has the commit. It stops with "push the commit
   first" when GitHub does not, so integrate first.
2. It builds the server for linux/amd64 and builds the image
   (`mise run server:image`). Serverpod 4 brings native libraries, so the
   server is a `dart build cli` bundle, and `dart build cli` builds only for
   the platform it runs on. So this step runs in a linux/amd64 container of
   the official Dart image, pinned by digest. On an Apple Silicon Mac the
   container runs with emulation, and the step takes some minutes. The
   Dockerfile has no `RUN` step. The build fails when the non-root server
   user cannot read a file in the image.
3. It saves the image and reads its OCI manifest digest
   (`scripts/image-digest.sh`). Docker on the VM uses the containerd image
   store, so this digest is the image ID after `docker load`.
4. It creates a GitHub deployment (environment `production`, task `deploy`,
   `ref` the commit) with the release, the image, and the image ID, and sets
   it to `in_progress`.
5. It uploads the release over `ssh atode-hdd.exe.xyz` and runs
   `deploy/install-exe.sh` on the VM.
6. It sets the deployment to `success` with the URL
   `https://atode.nakamadevs.com`, or to `failure` when any step failed. When
   you stop it (Control-C), it sets `error`: ssh has no terminal, so the
   install on the VM can go on. Check `readlink atode/current` on the VM, then
   run `mise run smoke`.
7. After `success`, it sets each earlier production deployment whose latest
   status is `success` to `inactive`, so the environment page shows one
   active deployment (#42). GitHub's `auto_inactive` does this only for an
   environment that is not production. No record is deleted. A rollback
   does the same.

`gh` records the deployment with its own login (`gh auth status`). No token
goes into the record. When a status call fails, the deploy says so and exits
with an error. Set the status by hand then:

```sh
gh api --method POST repos/NakamaDevs/atode/deployments/<id>/statuses \
  -f state=failure -f environment=production
```

When step 7 cannot mark an earlier deployment, the deploy warns with its id
and still succeeds. Mark it by hand with `-f state=inactive` in the same
command.

`install-exe.sh` loads the image and refuses an image with another digest. It
backs up the running database to `shared/backups/before-<release>.dump`. A
failed backup stops the install. It installs the backup timer, points
`current` at the new release, runs `docker compose up`, and waits up to 120
seconds until `list` answers on `127.0.0.1:8080` (5 seconds for each probe).
When that fails, it restores `before-<release>.dump`, points `current` back at
the previous release, and starts that again. With no previous release, it stops the failed one and leaves no
`current` link. The server applies new migrations at start
(`--apply-migrations`).

A release name holds the commit, so `deploy.sh` refuses uncommitted changes.
A failed install removes its release directory, so you can deploy the same
commit again. The current release cannot be installed a second time.

## Check a deploy

```sh
mise run smoke          # build/evidence/smoke-output.txt
mise run e2e:deployed   # build/evidence/e2e-deployed-output.txt
mise run e2e:find:deployed  # the link.find check only, same output file
mise run e2e:account:deployed  # build/evidence/account-deployed-output.txt
mise run e2e:rate-limit:deployed  # build/evidence/rate-limit-deployed-output.txt
mise run e2e:link-quota:deployed  # build/evidence/link-quota-deployed-output.txt
mise run schema:deployed  # build/evidence/schema-deployed-output.txt
```

- `mise run smoke` checks that `list` with no token, a wrong token, and an
  unknown `atode_` token gets 401, and that `save` and `list` work with
  the token. It checks that `/` serves the web app with its
  Content-Security-Policy, and that `/auth/github/start` redirects to GitHub, or
  answers 503 before `github-oauth.env` exists. The token is the one of the
  "Migrated client" of the owner's account, so the smoke link
  (`https://atode-smoke.example/<time>`) is in that account. The check
  deletes the link through `link.update` with a tombstone right after
  `link.search` reads it back, so the link is live for a few seconds. The
  search gives only the smoke links, so it works for an account of any size.
  When not every page was read, both checks of the link fail (GH64-AC7). The change feed gives
  the tombstone to each app that synced the link. An exit trap sends the
  tombstone when the check stops after the save, and each run first deletes
  the smoke links that a killed run left. The check never deletes a row with
  SQL ([#64](https://github.com/NakamaDevs/atode/issues/64)). Each run leaves
  one tombstone row in the owner's account.
  It runs `share show atode-hdd` on exe.dev ([the key](#the-exedev-key-of-the-smoke-check)),
  writes the output to
  `build/evidence/share-show-output.txt`, and fails when a port other than
  8080 is public, or when 8080 is not public (GH13-AC1, GH13-AC2). It
  checks that `https://atode-hdd.exe.xyz:8090/` with no exe.dev login gets
  401 with `WWW-Authenticate: Basic realm="exe.dev"`, so the admin site is
  behind the exe.dev login (GH13-AC3).
- `mise run schema:deployed` reads the schema of the production database
  in a read-only transaction (#51). It fails when the database is not at
  the newest migration of the checkout, when the table `backup_report` or
  `oauth_client` or the column `client.oauthClientId` is missing, when
  the column `link.customAttributes` or its GIN index is gone, or when the
  index `link_account_saved_at_idx` (#77) is missing. Run it
  after a deploy that applies a migration. It reads no row of a person.
- `mise run e2e:deployed` runs the M5 E2E against the deployed server. For the
  offline check, it stops and starts the `server` service, so the API is down
  for a few seconds. It runs in the test account `atode-e2e-deployed`
  (`00000000-0000-4000-8000-000000006101`), which the script makes before the
  run and deletes after it, with its client, its token, and its links
  (GH-61). It does not read `shared/api-token`. If the script says that it
  could not delete the test account, delete the links of that account id and
  then the account with `psql`. It still needs the local Chrome and
  Docker, like `mise run e2e`, because it builds the extension and starts the
  local Postgres container.
  After the M5 E2E, it checks `link.find` in the same test account (GH-97):
  `packages/atode_cli/tool/find_check.dart` seeds five synthetic links on
  `find-check.example`, then runs each text search and each filter through
  `AtodeService.findLinks`, the code of the desktop app, and compares the
  counts. The output has counts and times only. A failed check fails the run.
- `mise run e2e:find:deployed` runs only the `link.find` check, in the test
  account, with the same setup and cleanup. It does not stop the server,
  build the extension, or open a browser. Use it after a deploy that changes
  `link.find`, or when the full run must not stop the API.
- `mise run e2e:account:deployed` checks the sessions (#109), the full export
  (#106), the deletion (#105), and the invite section of the sign-in window
  (#110) over HTTP. `e2e:deployed` skips them, because they need a stub
  GitHub. It uses the same test account as `e2e:deployed`, so do not run the
  two at the same time. It makes no invite and no second account. It does not
  stop the server.
- `mise run e2e:rate-limit:deployed` checks the M9 limits from the VM
  through the public URL, so the owner's address is never limited. A burst
  of GET `/livez` must get 429, wrong tokens must slow down to 429, and the
  M9 log lines must show the client IP that the proxy saw, not a forged
  value. After the check, the failed authentication limit holds the VM's
  outgoing address for 10 minutes. That does not touch the owner, the
  install check, or the backups. A second run in that time stops after one
  probe and says how long to wait. The run takes about 1 minute, because it
  waits for the burst's IP window to end.
- `mise run e2e:link-quota:deployed` checks the link limit with a test
  account that has a limit of 3 links. See [Link limit](#link-limit). It
  makes the account, one client, and one token hash with `psql` over ssh,
  and deletes them and their links at the end, also after a failure. The
  owner's account does not change.
- Smoke and the deployed E2E fail when a file in `build/evidence/` holds the token. The E2E output
  passes through `scripts/redact.sh` before it is written or shown.
- `share show` must show port 8080, `PUBLIC`, and no users, links, or teams.
  Smoke checks the ports. Read the users, links, and teams in
  `share-show-output.txt` yourself.

A smoke link can reach an app that syncs while the check runs. Its
tombstone then deletes it in that app too. The deployed E2E and the link
limit check use test accounts, so their links reach no app of a person.

Logs and state:

```sh
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose ps'
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose logs --tail 50 server'
```

The server logs no token. Still, check a log before you paste it anywhere.

Check that the nightly backup ran. Nothing reports a failed backup by itself:

```sh
ssh atode-hdd.exe.xyz 'systemctl status atode-backup.service --no-pager; ls -lt atode/shared/backups | head -3'
```

### The exe.dev key of the smoke check

`ssh exe.dev` uses the SSH key in 1Password. So that a locked 1Password does
not fail the check, smoke reads the ports from the exe.dev
[HTTPS API](https://exe.dev/docs/https-api) (#104). Its key is in Keychain,
service `atode-exe-dev-share-show`, account `atode`. The key may run only
`share show`: it reads the sharing of every VM of the exe.dev account, and it
cannot change anything. With no key, or when exe.dev refuses it, smoke says
so and uses `ssh exe.dev`.

The first key was made on 2026-12-16 and ends after 1 year. To make a new
one, with 1Password open, and to store it without showing it:

```sh
key=$(ssh exe.dev ssh-key generate-api-key --label=atode-smoke-share-show \
  "'--cmds=share show'" --exp=1y --json |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["token"])')
printf 'add-generic-password -U -a atode -s atode-exe-dev-share-show -w "%s"\n' \
  "$key" | security -i
unset key
```

Then remove the old key: find it with `ssh exe.dev ssh-key list`, and run
`ssh exe.dev ssh-key remove`.

## Accounts and sign-in

Specs: [M8](specs/m8-accounts-tokens.md) and
[#53](specs/gh-53-client-sign-in.md). A person signs in with a passkey, or
with GitHub as a second way. See [passkeys.md](passkeys.md).

A new person makes an account in one of two ways:

- With an invite link that an admin makes on the [admin site](#admin-site).
  The link works one time, for 7 days. The person makes a passkey.
- With GitHub, through `/auth/github/start`, when the GitHub user id is on
  the allowlist. The server matches numeric ids, not logins, because
  someone else can take a login after a rename.

Passkeys need no secret on the server and no file on the VM. The relying
party ID is the host of the public URL, `atode.nakamadevs.com`. Do not
change the public host: every passkey belongs to that name, and no passkey
works on another one. `ATODE_PASSKEY_RP_ID` and `ATODE_PASSKEY_ORIGINS`
exist for a test server and for the phone apps (#22).

The extension, the CLI, and the other clients sign in through the browser
([client-sign-in.md](client-sign-in.md)). `deploy/compose.yaml` sets
`ATODE_EXTENSION_IDS` to the ID of the Chrome extension. A bad entry stops
the server at start.

The remote MCP endpoint `/mcp` is on with no setting
([mcp.md](mcp.md#the-remote-server), #51). It needs no secret and no file
on the VM. `ATODE_MCP=off` removes `/mcp`, `/oauth/register`, and the
protected resource metadata. The server then knows no MCP client, and each
MCP token stops.

For a Client ID Metadata Document, the server opens an HTTPS connection
to the host that an MCP client names, such as `claude.ai`. It connects
only to a public address, follows no redirect, and reads at most 5 KiB. So
the VM needs outbound HTTPS, as for GitHub sign-in.

`shared/access.env` holds three values:

- `ATODE_OWNER_GITHUB_ID` and `ATODE_OWNER_GITHUB_LOGIN`: the owner. At start,
  the server gives the owner the M7 links and makes the M7 token the
  "Migrated client" of the owner's account.
- `ATODE_ALLOWED_GITHUB_IDS`: the allowlist, ids separated by commas.

It can also hold `ATODE_ADMIN_GITHUB_IDS`, the admin list (see
[Admin site](#admin-site)).

To find an id, run `gh api users/<login> --jq .id`. To change the allowlist,
edit the file on the VM, then recreate the server container:

```sh
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose up --detach --force-recreate server'
```

A user who is not on the allowlist and has no account gets "not invited".
The allowlist controls only who can create an account. When you remove an id,
that user can still sign in, and the account and its tokens stay. To stop a
user's API access now, revoke the user's clients on the
[admin site](#admin-site).

Do not rotate or revoke the "Migrated client" without care. The install check
and `mise run smoke` use the token in
`shared/api-token`. After a rotation, write the new token to that file. The
next install then writes it to `server.env` and `smoke-header`. After a
revoke, these checks fail until `shared/api-token` holds the token of a client
that is not revoked.

### Owner step: the GitHub OAuth App

Creating the OAuth App is a GitHub settings change, so the owner does it:

- Application name: `Atode`
- Homepage URL: `https://atode.nakamadevs.com`
- Authorization callback URLs: `https://atode.nakamadevs.com/auth/github/callback`,
  and `https://atode-hdd.exe.xyz/auth/github/callback` until the old name goes
  (the owner added both on 2026-12-08, #31)
- Device flow: off

Then the owner writes the client id and a new client secret to
`/home/exedev/atode/shared/github-oauth.env` on the VM:

```sh
SERVERPOD_PASSWORD_githubClientId=<client id>
SERVERPOD_PASSWORD_githubClientSecret=<client secret>
```

This command creates the file with mode 600. It turns off the terminal echo,
so the secret does not show on the screen or in the scrollback. Paste the two
lines, then press Control-D:

```sh
ssh -t atode-hdd.exe.xyz 'umask 077 && stty -echo && cat >atode/shared/github-oauth.env; stty echo'
```

Then recreate the server container with the command above. The secret never
goes into the repository, a chat, a log, or an issue.

## Recovery email

An account can have a recovery email
([spec](specs/gh-55-email-recovery.md), [privacy note](privacy.md)). The
server sends two kinds of message: the check of a new address, and the
one-use recovery link. The sender is
[Cloudflare Email Service](https://developers.cloudflare.com/email-service/),
through its REST API. The server uses no Worker.

Cost, from the Cloudflare pages on 2026-12-11: Workers Paid, 5 USD each
month for the account. It includes 3,000 messages each month. More cost
0.35 USD for each 1,000.

The limits of the server:

| Limit | Value |
|---|---|
| Messages for one account | 3 in one hour |
| Recovery requests from one IP | 5 in one hour |
| Messages of the server | `ATODE_EMAIL_DAILY_MAX` in 24 hours, default 200 |
| Recovery link | 20 minutes, one use |
| Address check link | 60 minutes, one use |

To change the daily limit, add `ATODE_EMAIL_DAILY_MAX=<number>` to
`shared/email.env` and recreate the server container.

The server never writes an email address or a link to a log. A message that
Cloudflare refuses gives one line with the HTTP status and the Cloudflare
error codes, for example `WARNING Email not sent: status 403, codes 10203.`
The [API reference](https://developers.cloudflare.com/email-service/api/send-emails/rest-api/)
has the meaning of each code.

`mise run smoke` shows which state the server is in:
`a recovery request gets the one answer for every address (200)`, or
`recovery email is off: the owner did not write shared/email.env (503)`.

### Owner step: Cloudflare Email Service

These are Cloudflare account changes and DNS changes, so the owner does
them:

1. In the Cloudflare account of the `nakamadevs.com` zone, change the
   Workers plan to Workers Paid.
2. Open Compute > Email Service > Email Sending, select "Onboard Domain",
   and select the sending domain. Cloudflare adds these DNS records, with
   `<D>` as the sending domain, and keeps them locked:

   | Type | Name | Value |
   |---|---|---|
   | MX | `cf-bounce.<D>` | `route1.mx.cloudflare.net`, `route2.mx.cloudflare.net`, `route3.mx.cloudflare.net` |
   | TXT | `cf-bounce.<D>` | `v=spf1 include:_spf.mx.cloudflare.net ~all` |
   | TXT | `cf-bounce._domainkey.<D>` | `v=DKIM1; h=sha256; k=rsa; p=<key from Cloudflare>` |
   | TXT | `_dmarc.<D>` | `v=DMARC1; p=reject;`, only when `<D>` has no DMARC record |

3. For the sending domain, turn "Email preview" off. With it on, Cloudflare
   keeps each sent message, with its link, for about seven days.
4. Make an API token with the one permission `Email Sending Write`, for
   this account only.
5. Write the three values to `/home/exedev/atode/shared/email.env` on the
   VM:

   ```text
   ATODE_EMAIL_FROM=recovery@<D>
   ATODE_CLOUDFLARE_ACCOUNT_ID=<32 hexadecimal characters>
   SERVERPOD_PASSWORD_cloudflareEmailToken=<API token>
   ```

   Use this command, so the token does not show on the screen or in the
   scrollback. Paste the three lines, press Enter, then press Ctrl-D:

   ```sh
   ssh -t atode-hdd.exe.xyz 'umask 077 && stty -echo && cat >atode/shared/email.env; stty echo'
   ```

6. Recreate the server container:

   ```sh
   ssh atode-hdd.exe.xyz 'cd atode/current && docker compose up --detach --force-recreate server'
   ```

The server does not start with only some of the three values. The error
names the missing setting and no value. To turn email off, delete the file
and recreate the container.

## Admin site

Spec: [#13](specs/gh-13-admin-site.md). The admin site is
`https://atode-hdd.exe.xyz:8090/`. Two locks guard it:

1. exe.dev keeps port 8090 private, so only a user with access to the VM
   passes the exe.dev login. `mise run smoke` checks this (GH13-AC1 to
   AC3).
2. The server has its own GitHub sign-in on that port, with the "Atode
   Admin" OAuth App and the cookies `atode_admin_oauth` and
   `atode_admin_session`. Only a GitHub id in `ATODE_ADMIN_GITHUB_IDS` (in
   `shared/access.env`) that already has an account gets a session. The
   admin sign-in never creates an account.

An admin makes invite links for new people, with a note, and can cancel an
open invite. The page shows a link one time. Send it in a private message:
whoever opens it first gets the account. For a person who lost every way to
sign in, the admin makes a recovery invite for that account.

An admin sees every account with its live links and devices, the devices of
one account, and can revoke a device. A revoke stops the device's tokens at
once, and the server log gets one line with the admin's login and the
client id. The admin site never shows a token, a hash, or a link.

`scripts/server-image.sh` compiles the admin app (`apps/admin`) into
`/app/admin` in the image (`ATODE_ADMIN_DIR`, default `admin`). So it deploys
and rolls back with the server.

A bad entry in `ATODE_ADMIN_GITHUB_IDS` stops the server at start, and the
message names the variable. With no value, nobody can sign in to the admin
site, and an admin session from before gets 403.

### Owner step: the Atode Admin OAuth App

Creating the OAuth App is a GitHub settings change, so the owner does it, at
<https://github.com/settings/applications/new>:

- Application name: `Atode Admin`
- Homepage URL: `https://atode-hdd.exe.xyz:8090/`
- Authorization callback URL: `https://atode-hdd.exe.xyz:8090/auth/github/callback`
- Device flow: off

Then the owner generates a client secret and writes the two values to
`/home/exedev/atode/shared/github-admin-oauth.env` on the VM:

```sh
SERVERPOD_PASSWORD_githubAdminClientId=<client id>
SERVERPOD_PASSWORD_githubAdminClientSecret=<client secret>
```

This command creates the file with mode 600 and no terminal echo. Paste the
two lines, then press Control-D:

```sh
ssh -t atode-hdd.exe.xyz 'umask 077 && stty -echo && cat >atode/shared/github-admin-oauth.env; stty echo'
```

Then add `ATODE_ADMIN_GITHUB_IDS=<GitHub id>` to `shared/access.env`
(`gh api users/<login> --jq .id` prints the id), and recreate the server
container with the command in [Accounts and sign-in](#accounts-and-sign-in).

## Disk space

The VM disk is 25 GB. Each release keeps its directory, its loaded image, and
a `before-<release>.dump`. The nightly backup deletes the dumps after 28 days.
Nothing deletes the releases and the images yet. To free space, delete old
releases that `current` does not point to, their images, and their dumps:

```sh
ssh atode-hdd.exe.xyz
ls -l atode/current atode/releases
rm -rf atode/releases/<old release>
docker image rm atode-server:<old release>
rm atode/shared/backups/before-<old release>.dump
df -h /
```

## Backups and restore

The systemd timer `atode-backup.timer` runs `backup.sh nightly` at 03:30 UTC,
plus a random delay of up to 10 minutes. The script writes a compressed
custom-format `pg_dump` to `shared/backups/nightly-<UTC date>.dump` and keeps
the 7 newest nightly files of the last 7 days. It also deletes each
`before-<release>.dump` that is 28 days old, and each `.partial` file that is
one day old (#105). So the data of a deleted account leaves the dumps in less
than 30 days. The age is the modification time of the file.

The script deletes old dumps only after a good new dump. When the nightly dump
fails, nothing goes, and the limits above do not hold until it works again.
The prune runs from `current/backup.sh`, so a rollback to a release without it
stops it. A rollback that needs a `before-<release>.dump` works for 28 days.
To keep one dump longer, copy it to another folder, and delete it yourself.

The backups stay on the VM. exe.dev disk replication does not protect against
a bad migration or a delete, and nothing copies the backups off the VM yet.
Off-VM backups are a follow-up.

To restore a dump, stop the server first. Do not restore over live data
without a fresh backup of it:

```sh
ssh atode-hdd.exe.xyz
cd atode/current
sh ./backup.sh "before-0.0.0-restore-$(date -u +%Y%m%dt%H%M%S)"   # keep the current data first
docker compose stop server
docker compose exec -T postgres pg_restore --username atode --dbname atode \
  --clean --if-exists < /home/exedev/atode/shared/backups/nightly-YYYY-MM-DD.dump
docker compose start server
```

## Roll back

A failed install rolls back by itself. Its deployment then shows `failure`.
To go back to an older release, run from the Mac:

```sh
ssh atode-hdd.exe.xyz ls atode/releases
mise run rollback -- <older release>
```

The web app is part of the server image. `server-v0.5.0` is the first
release that has it. A rollback to an older release removes the web app:
`GET /` then goes on to Serverpod, and the server logs a `WARNING Web app`
line at start. The rollback health check calls only the API, so it still
passes. Run `mise run smoke` after a rollback to see what is served.

`scripts/rollback.sh` reads `release.json` of that release on the VM, and
records a GitHub deployment with task `deploy:rollback` for its commit. Then it
sends `deploy/rollback-exe.sh` over ssh. That script points `current` at the
release, runs `docker compose up`, and waits up to 120 seconds until `list`
answers. When the release does not answer, it points `current` back and starts
the release that ran before. The deployment gets `success` or `failure`. The
rollback refuses a release that is not on the VM, and the current release.

When an install fails after it made `before-<release>.dump`, it restores that
dump into a new `atode` database before it starts the previous release. The
new release can have migrated the database, and the previous release cannot
always run on the new schema.

A rollback by hand does not undo a migration. A release older than
`server-v0.2.0` (M8) cannot save links on the M8 schema. To go back below
`server-v0.2.0`, restore the `before-<release>.dump` of the M8 install too.

The same applies below `server-v0.3.0` (M11). An older release inserts rows
without the M11 clock and `changeSeq` columns, so every save fails, and its
`list` shows deleted links again. Its `list` still answers, so the rollback
reports `success`. To go back below `server-v0.3.0`, restore the
`before-<release>.dump` of the M11 install.

The same applies below `server-v0.9.0` (GH-53), with smaller effects. Its
migration only adds tables and optional columns, so an older release reads
and saves as before. The older release does not have that migration, so
its log has "Failed to apply database migrations" at each start. That line
is expected then. An account that has only a passkey cannot sign in to the
web app on the older release, and its device sessions keep working.

Below `server-v0.13.0` (GH-22 and GH-41), `mise run rollback` alone does not
work. Its migrations add `auth_challenge.clientId` and
`link.customAttributes`. An older release does not know them, and its
server does not start: "DB has migration version ... registered but it is
not found in the project files". To go back to `0.12.0-ca27c2df9d5e`, stop
the server, restore `before-0.13.0-ddb3d5ce1f2f.dump` as shown in the restore
steps above, and then run `mise run rollback -- 0.12.0-ca27c2df9d5e`. Links
saved after that dump are then no longer on the server.

The same applies below the release with the GH-51 migration
(`20261215003620486-mcp-clients`). The migration adds the table
`oauth_client` and the column `client.oauthClientId`, and the older server
does not start on that database. To go back, stop the server, restore the
`before-<release>.dump` of that install, and then run `mise run rollback`.
Links saved after that dump are then no longer on the server, each MCP
client must sign in again, and the older release has no `/mcp`.

The same applies below the release with the GH-77 migration
(`20261215022900183-link-saved-at-index`). The migration only creates the
index `link_account_saved_at_idx`, but the older server does not start on
a database with a migration that it does not know. To go back, stop the
server, restore the `before-<release>.dump` of that install, and then run
`mise run rollback`. Links saved after that dump are then no longer on the
server.

## Rate limits and bot blocks

Spec: [M9](specs/m9-rate-limiting.md). Issue:
[#10](https://github.com/NakamaDevs/atode/issues/10).

The server limits requests for each client IP and for each token, and it
limits failed authentication more strictly. It answers `429` with
`Retry-After`. A bot score for each client IP blocks with `403` above 50
points. The counters are in memory, so a restart of the `server` service
clears every limit and block.

The client IP is the rightmost `X-Forwarded-For` entry (see
[Proxy facts](#proxy-facts-for-issue-10)). The server reads that header only
from loopback and the Docker range `172.16.0.0/12`.

The defaults are in the spec. To change one, write the variable to
`shared/guard.env` (mode 600) and run `docker compose up -d server` in
`atode/current`. An install never rewrites that file, so the setting stays.
For example, `ATODE_BOT_MODE=log` stops bot blocks and keeps the `bot_score`
lines. Do not put M9 variables in `shared/server.env`: each install writes
that file again.

Read the M9 lines:

```sh
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose logs --no-log-prefix server' \
  | grep -E '"event":"(rate_limited|bot_score|bot_blocked)"'
```

Each line is JSON with `event`, `ip`, and `scope` or `signals`. It holds no
token. Docker keeps at most 3 log files of 10 MB.

If the owner's own client is blocked, a token that worked in the last 10
minutes still passes the failed-authentication limit and a bot block. A
client IP that reaches the failure limit gets 429 for every other request,
sign-in included, until its window ends. If that does not help, restart the
server: `docker compose restart server`.

The websocket paths (`/websocket`, `/v1/websocket`) answer 404. Atode has
no streaming endpoints.

## Minimum client versions

Spec: [GH-77](specs/gh-77-scale.md).

A client from before the per-link store cannot pull a large account. To
stop such a client before it starts, write
`ATODE_MIN_CLIENT_VERSIONS=<name>=<version>,<name>=<version>` to
`shared/guard.env` and run `docker compose up -d server` in
`atode/current`. An example is `chrome-extension=0.12.0,mobile=0.7.0`.
The names are `chrome-extension`, `mobile`, `cli`, and `desktop`.

With the setting, `link.changes` and `link.list` answer
`ClientUpdateRequired` (status 400) to a call with no build and to a build
below the minimum of its name. `link.save` and `link.update` still work.
A name that is not in the list passes. Unset or empty means no check. The
server does not start with a value that it cannot read.

Turn the setting on only after the client releases with the minimum
versions are out: each older installed client stops its sync at once.

## Link limit

Spec: [GH-40](specs/gh-40-link-quota.md). Issue:
[#40](https://github.com/NakamaDevs/atode/issues/40).

Each account holds at most 250,000 live links. Deleted links (tombstones)
do not count. `link.save` and `link.update` refuse a call that would pass
the limit with `LinkQuotaExceeded` (status 400), and store nothing from that
call. A call that adds no link always works, so a client can delete links
to make room.

To change the limit of every account, write
`ATODE_MAX_LINKS_PER_ACCOUNT=<number>` to `shared/guard.env` and run
`docker compose up -d server` in `atode/current`. The server does not start
with a value that is not a positive whole number.

To change the limit of one account, set `account."maxLinks"` in the
database. Null means the server setting:

```sh
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose exec -T postgres psql --username atode --dbname atode' <<'SQL'
UPDATE account SET "maxLinks" = 500000 WHERE "githubLogin" = '<login>';
SQL
```

The server writes one `link_count` line for each account at start and once
every 24 hours, and one `link_quota_refused` line for a refused call, at
most once in 10 minutes for each account:

```sh
ssh atode-hdd.exe.xyz 'cd atode/current && docker compose logs --no-log-prefix server' \
  | grep -E '"event":"(link_count|link_quota_refused)"'
```

Each line is JSON with the account id, `liveLinks`, and `limit`. A
`link_count` line also has `deleted`, the number of tombstones. A line holds
no login, URL, title, or token.

## Proxy facts for issue #10

[#10](https://github.com/NakamaDevs/atode/issues/10) (rate limiting, client IP
detection, bot detection) needs to know what the exe.dev proxy tells the
server. A probe on 2026-12-07 used a small Python server on the VM, before the
Atode server ran. It answered with its TCP peer address and the request
headers. Evidence: `proxy-headers.txt` in the `server-v0.1.0` release.

What the proxy sends:

| Header | Value |
|---|---|
| `Host` | `atode-hdd.exe.xyz` |
| `X-Forwarded-For` | `<client-ip>, <client-ip>` (the proxy appends the client IP twice, one entry for each proxy hop) |
| `X-Forwarded-Host` | `atode-hdd.exe.xyz` |
| `X-Forwarded-Proto` | `https` |

What it means:

- **The real client IP is the last entry of `X-Forwarded-For`.** A value that
  the client sends stays at the front. With
  `X-Forwarded-For: 203.0.113.7`, the server got
  `203.0.113.7, <client-ip>, <client-ip>`. Only the rightmost entry is trusted.
  The entries before it can be forged.
- **The proxy does not set `X-Real-IP`.** A client value passes through
  unchanged, so the server must ignore it.
- **The proxy limits POST for each source address** (measured 2026-12-08).
  After a first burst of 10 to 30, it allows about one POST each second, and
  answers its own `429` with no `Retry-After` and the body
  `Too Many Requests`. Such a request never reaches the server. It did not
  limit GET, and a flood from the VM did not slow requests from another
  address. Those POSTs got `401`, `403`, or `429` from the server.
- **The proxy did not limit successful, authenticated POSTs** (measured
  2026-12-09 with `mise run probe:proxy-post`, GH38-AC2). From the Mac, 50
  `save` calls back to back, about 2.6 each second, all got `200`, through
  both `https://atode.nakamadevs.com` and `https://atode-hdd.exe.xyz`.
  A faster burst was not tried, and the headers of the proxy's own `429`
  are still not known. Evidence: `evidence/chrome-extension-v0.6.0/`.
  Since #38 the extension still sends the first 10 calls of a sync at once
  and then one each second, and it backs off after a `429`; see
  [the GH-38 spec](specs/gh-38-batch-changes.md).
- **No header proves that a request came through the proxy.** There is no
  signature and no shared secret, and the public proxy sent no identity
  header in the probe. (A private proxy adds `X-ExeDev-Email` for the
  logged-in user, which the Gakushu deployment checks. That does not apply to
  a public port.)
- **The network path does tell.** The proxy connects to the VM over loopback:
  the peer address was `127.0.0.1`. The VM has no public address, and the
  server port is published on `127.0.0.1` only. So a request that reaches the
  server came through the proxy, or from a process on the VM.
- **Inside Docker the peer is the bridge gateway, not the client.**
  `docker-proxy` forwards `127.0.0.1:8080` to the container, so the server
  sees `172.18.0.1` (the gateway of `atode_default`) as the peer of every
  request. The server can take the client IP only from `X-Forwarded-For`.

Not checked: whether other VMs on the `10.42.0.0/16` network could reach a
port published on all addresses. The loopback binding makes that moot for
port 8080.
