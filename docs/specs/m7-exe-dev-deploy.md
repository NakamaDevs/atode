# M7 spec: host the server on exe.dev

> Note (2026-12-08): the public name moves to `https://atode.nakamadevs.com`
> in [GH-31](gh-31-custom-domain.md). This spec stays as written.

Issue: [#9](https://github.com/NakamaDevs/atode/issues/9).
Release: `server-v0.1.0`.
Status: released on 2026-12-07 from commit `6847c11`. The release notes hold
the evidence for each criterion.

M7 runs the M4 Serverpod server and its Postgres on one exe.dev VM, so the
extension can sync without a server on a laptop. The owner decided the frame
on 2026-12-07:

- The VM is `atode-hdd`, so the URL is `https://atode-hdd.exe.xyz`.
- Only the Serverpod API port is public. The Atode API token is required on
  every call. No other port is public.
- The owner deploys from the Mac with `mise run deploy` over ssh. There is no
  CI deploy and there are no GitHub secrets.
- The server keeps trusting the client's `normalizedUrl`. That question is
  open with the owner, and M7 does not change it.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. Static checks of the deploy files are Python tests under
`scripts/`, so `mise run verify` runs them. The checks against the real VM run
from the owner's Mac, not in `verify`, and their output is release evidence.

## The VM

The VM uses the default exe.dev image (Ubuntu 24.04, x86_64, Docker 29 with
Compose v2, systemd). Its only address is private, so traffic reaches it only
through the exe.dev HTTPS proxy and the exe.dev ssh gateway.

Files live under `/home/exedev/atode`, like the Gakushu exe.dev layout:

- `incoming/<release>/` holds an upload until `install-exe.sh` copies it.
  A good install deletes it.
- `releases/<version>-<commit>/` holds one release: the Compose file, the
  scripts, and `release.json`. A good install deletes the image archive. A
  release is never changed.
- `current` links to the active release.
- `shared/` (mode 700) holds what outlives a release: the secrets and the
  env files made from them (mode 600), and the backups.
- The Postgres data is in the Docker volume `atode_pgdata`.

## The server image

**M7-AC1.** Given `deploy/Dockerfile`, then its only base is
`cgr.dev/chainguard/glibc-dynamic`, pinned by digest, built at least 7 days
before the digest was pinned. The image holds the Dart AOT binary for
linux/amd64, `config/production.yaml`, the `migrations/` directory, and
`lib/src/generated/protocol.yaml`. It does not hold `config/passwords.yaml`,
so the public test token is not in the image: the server reads its passwords
from the environment. It runs as
the non-root user of the base image, and it starts the server in the
production run mode with `--apply-migrations`. The Dockerfile has no `RUN`
step, so a build on the Mac needs no emulation. Proof: script test, and the
build output.

**M7-AC2.** Given `packages/atode_server/config/production.yaml`, then the
API server listens on port 8080, its public address is
`https://atode-hdd.exe.xyz` on port 443, the database is `atode` on host
`postgres`, port 5432, user `atode`, and the request limit is the same 512 KiB
as development. The file has no password and no token, and no other server
(Insights or web) is configured. Proof: script test.

## Compose

**M7-AC3.** Given `deploy/compose.yaml`, then it has two services, `postgres`
and `server`. Postgres uses `cgr.dev/chainguard/postgres`, pinned by digest,
built at least 7 days before it was pinned. Only the server publishes a port:
8080 on the VM's loopback address, `127.0.0.1`. The exe.dev proxy connects to
the VM over loopback, so it still reaches the API, but nothing on the VM's
private network does. Postgres publishes no port and keeps its data in the
`pgdata` volume. Postgres reads its password from
`/home/exedev/atode/shared/postgres.env`. The server reads the database
password and the API token from `/home/exedev/atode/shared/server.env`, so
the Postgres container never gets the token. Both services restart unless
stopped. Postgres has a health check, and the server starts only when
Postgres is healthy. The server image has no shell, so `install-exe.sh`
checks the API from the VM instead (M7-AC5). The server image comes from
`ATODE_IMAGE`, which the release's `.env` file sets. Proof: script test.

## Install on the VM

`deploy/install-exe.sh` runs on the VM, in the uploaded release directory.

**M7-AC4.** Given a first install, when `install-exe.sh` runs, then it creates
`shared/` with mode 700, and it generates the API token and the database
password with `openssl rand -hex 32` into `shared/api-token` and
`shared/db-password`, each with mode 600. It never writes either value to its
output. A later install keeps both files. It writes `shared/postgres.env` and
`shared/server.env` (mode 600) from them. Proof: script test that runs the script with fake `docker`,
`openssl`, `sudo`, `systemctl`, and `curl` commands, and the deploy output.

**M7-AC5.** Given an upload, when `install-exe.sh` runs, then it loads the
image archive and refuses to go on when the loaded image ID is not the one
in `release.env`. Docker on the VM uses the containerd image store, so the
image ID is the OCI manifest digest. `scripts/image-digest.sh` reads that
digest from the archive on the Mac, and `release.env` records it as
`ATODE_IMAGE_ID`. When Postgres already runs, the script writes a backup of
the `atode` database to `shared/backups/before-<release>.dump` (M7-AC6). A
failed backup stops the install. Then it installs the backup timer, points
`current` at the release, runs `docker compose up`, and waits up to 120
seconds until the API answers on `127.0.0.1:8080`. Each probe has a 5-second
limit. When the new release fails, it points `current` back at the previous
release and starts it again. With no previous release, it stops the failed
one and leaves no `current` link. A failed install removes the new release
directory unless `current` points at it, so the same release can be deployed
again. A good install deletes the image archive. Proof: script test with
fakes, and the deploy output.

**M7-AC6.** Given an install, then a systemd timer `atode-backup.timer` runs
`deploy/backup.sh` once a night. The script writes a compressed
custom-format `pg_dump` of the `atode` database (restore it with
`pg_restore`) to `shared/backups/nightly-<UTC date>.dump` with mode 600, and
keeps the 7 newest nightly files. It runs `pg_dump` with no pipe, so a failed
dump fails the script and leaves no backup file. Backups stay on the VM. Off-VM backups
are a follow-up. Proof: script test with fakes, and `systemctl list-timers`
plus one manual run in the evidence.

## Deploy from the Mac

**M7-AC7.** Given a clean worktree, when the owner runs `mise run deploy`,
then `scripts/deploy.sh` compiles the server for linux/amd64 with the pinned
Dart SDK, builds the image for linux/amd64 with the pinned base, saves it,
uploads the release over `ssh atode-hdd.exe.xyz`, and runs `install-exe.sh`.
The release name is the server version from
`packages/atode_server/pubspec.yaml` and the short commit. With uncommitted
changes, the script refuses to start. Every script is POSIX `sh` and passes
ShellCheck. Proof: script test for the refusal, `mise run lint:shell`, and the
deploy output.

## Exposure

**M7-AC8.** Given the deployed VM, when we run
`ssh exe.dev share show atode-hdd`, then the proxy port is 8080, the proxy is
public, and the VM has no other shares, users, or links. Proof: the command
output in the evidence.

## Smoke checks

`scripts/smoke.sh` (`mise run smoke`) checks a deployed server. It reads the
token over ssh into a variable and never prints it.

**M7-AC9.** Given `https://atode-hdd.exe.xyz`, when the smoke check calls
`list` with no token and with a wrong token, then the server refuses both as
unauthenticated. When it calls `save` with the token and then `list`, then
the saved link is in the list. Proof: `mise run smoke` output.

**M7-AC10.** Given the release evidence files, then none of them holds the
API token. The smoke check and the deployed E2E check this before they exit.
Proof: the check in `scripts/smoke.sh` and `scripts/e2e-deployed.sh`, and its
line in each output.

## E2E against the deployed server

**M7-AC11.** Given the deployed server, when the owner runs
`mise run e2e:deployed`, then the M5 E2E runs against
`https://atode-hdd.exe.xyz` with the deployed token, and every M5 test passes.
To test sync while the server is down, the harness stops and starts the
`server` service over ssh. The M5 links it saves are removed from the
database afterwards, so they do not show in the owner's extension. Proof: the
E2E output in the evidence.

## Proxy facts for issue #10

**M7-AC12.** Given the deployed VM, when a request comes through the exe.dev
proxy, then `docs/deployment.md` records the headers the proxy sets, which
one holds the real client IP, and whether the server can tell that a request
came through the proxy. Proof: the observed headers in `docs/deployment.md`
and on issue #9.

## Out of scope

Rate limiting, client IP detection in the server, and bot detection
([#10](https://github.com/NakamaDevs/atode/issues/10)). Off-VM backups.
Multi-tenant auth. Updates, deletes, and conflicts
([#7](https://github.com/NakamaDevs/atode/issues/7)). Server-side URL
normalization.
