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

```gherkin
Scenario: M7-AC1 Build the production image
  Given deploy/Dockerfile uses only cgr.dev/chainguard/glibc-dynamic pinned by digest
  And the image was at least 7 days old when pinned
  When I build for linux/amd64
  Then the Dockerfile has no RUN step and needs no emulation on the Mac
  And the image holds the Dart AOT binary and config/production.yaml
  And it includes migrations/ and lib/src/generated/protocol.yaml
  And it excludes config/passwords.yaml and the public test token
  And the server reads passwords from the environment
  And it runs as the base image's non-root user in production mode with --apply-migrations
```

Proof: script test, and the build output.

```gherkin
Scenario: M7-AC2 Configure the production API
  Given the server loads packages/atode_server/config/production.yaml
  When I read the production settings
  Then the API listens on 8080 and advertises https://atode-hdd.exe.xyz on 443
  And the atode user connects to database atode on host postgres at port 5432
  And the request limit matches development at 3 MiB (512 KiB before GH-41 step 3)
  And the file has no passwords, tokens, Insights server or web server
```

Proof: script test.

## Compose

```gherkin
Scenario: M7-AC3 Isolate the two Compose services
  Given deploy/compose.yaml defines only postgres and server
  And cgr.dev/chainguard/postgres was at least 7 days old when pinned by digest
  When Compose starts the services
  Then only server publishes a port, 8080 on 127.0.0.1
  And the exe.dev proxy reaches the API over loopback but the private network cannot
  And Postgres stores data in pgdata and publishes no port
  And both services restart unless stopped
  And the server waits for a healthy Postgres check

Scenario: M7-AC3 Supply separate service settings
  Given the release .env sets ATODE_IMAGE
  When Compose configures the services
  Then the server uses that image
  And Postgres reads its password from /home/exedev/atode/shared/postgres.env
  And Postgres never receives the API token
  And the server reads its database password and API token from /home/exedev/atode/shared/server.env
```

The server image has no shell. `install-exe.sh` checks the API from the VM
(M7-AC5).

Proof: script test.

## Install on the VM

`deploy/install-exe.sh` runs on the VM, in the uploaded release directory.

```gherkin
Scenario: M7-AC4 Create and retain private installation files
  Given this is the first installation
  When install-exe.sh runs
  Then it creates shared/ with mode 700
  And it uses openssl rand -hex 32 for the API token and database password
  And it writes shared/api-token and shared/db-password with mode 600
  And it derives shared/postgres.env and shared/server.env with mode 600
  And it prints neither value and preserves both secrets on later installs
```

Proof: script test that runs the script with fake `docker`,
`openssl`, `sudo`, `systemctl`, and `curl` commands, and the deploy output.

```gherkin
Scenario: M7-AC5 Check the image before installing
  Given scripts/image-digest.sh read the archive's OCI manifest digest on the Mac
  And release.env records that digest as ATODE_IMAGE_ID
  When install-exe.sh loads the uploaded image into Docker's containerd image store on the VM
  Then a mismatch between the loaded image ID and the recorded digest stops the install

Scenario: M7-AC5 Install the verified release
  Given the image ID matches release.env
  When install-exe.sh installs the release
  Then a running Postgres triggers an atode backup to shared/backups/before-<release>.dump (M7-AC6)
  And a failed backup stops the install
  And the script installs the backup timer, points current at the release and runs docker compose up
  And it waits up to 120 seconds for the API on 127.0.0.1:8080 with a 5-second limit per probe
  And a successful install deletes the image archive

Scenario: M7-AC5 Recover from a failed release
  Given the new release fails to start
  When install-exe.sh handles the failure
  Then it restores current and restarts the previous release if one exists
  And otherwise it stops the failed release and leaves no current link
  And it removes the new release directory unless current points there, so the release can run again
```

Proof: script test with fakes, and the deploy output.

```gherkin
Scenario: M7-AC6 Keep seven nightly backups
  Given the installation enabled the systemd timer atode-backup.timer
  When the timer runs deploy/backup.sh each night
  Then pg_dump writes a compressed custom-format backup of atode for pg_restore
  And shared/backups/nightly-<UTC date>.dump has mode 600
  And the VM keeps the 7 newest nightly files
  And pg_dump runs without a pipe and a failure stops the script without leaving a backup file
```

Backups stay on the VM. Off-VM backups are a follow-up.

Proof: script test with fakes, and `systemctl list-timers`
plus one manual run in the evidence.

## Deploy from the Mac

```gherkin
Scenario: M7-AC7 Deploy from clean source
  Given the owner has a clean worktree
  When the owner runs mise run deploy
  Then scripts/deploy.sh compiles the server for linux/amd64 with the pinned Dart SDK
  And it builds the linux/amd64 image with the pinned base
  And the release name uses the packages/atode_server/pubspec.yaml version and short commit
  And it saves the image, uploads the release over ssh atode-hdd.exe.xyz and runs install-exe.sh
  And all scripts use POSIX sh and pass ShellCheck

Scenario: M7-AC7 Reject uncommitted changes
  Given the worktree has uncommitted changes
  When the owner runs mise run deploy
  Then the deploy script refuses to start
```

Proof: script test for the refusal, `mise run lint:shell`, and the
deploy output.

## Exposure

```gherkin
Scenario: M7-AC8 Check the public proxy
  Given the VM has the deployment
  When I run ssh exe.dev share show atode-hdd
  Then the proxy is public on port 8080
  And the VM has no other shares, users or links
```

Proof: the command output in the evidence.

## Smoke checks

`scripts/smoke.sh` (`mise run smoke`) checks a deployed server. It reads the
token over ssh into a variable and never prints it.

```gherkin
Scenario: M7-AC9 Reject calls without a valid token
  Given the server runs at https://atode-hdd.exe.xyz
  When the smoke check calls list without a token and with a wrong token
  Then both invalid calls fail as unauthenticated

Scenario: M7-AC9 Store a link with a valid token
  Given the smoke check has the correct token for https://atode-hdd.exe.xyz
  When it calls save, list, and then search
  Then list answers, and the authenticated search finds the saved link
```

Proof: `mise run smoke` output.

```gherkin
Scenario: M7-AC10 Keep the token out of evidence
  Given the release has evidence files
  When the smoke check and deployed E2E inspect those files before exit
  Then no file contains the API token
```

Proof: the check in `scripts/smoke.sh` and `scripts/e2e-deployed.sh`, and its
line in each output.

## E2E against the deployed server

```gherkin
Scenario: M7-AC11 Verify extension sync after deployment
  Given the server is deployed
  When the owner runs mise run e2e:deployed
  Then the M5 E2E passes against https://atode-hdd.exe.xyz with the deployed token
  And the harness stops and starts the server service over ssh to test an outage
  And it removes the M5 test links from the database afterwards so the owner's extension stays clean
```

Proof: the E2E output in the evidence.

## Proxy facts for issue #10

```gherkin
Scenario: M7-AC12 Document the proxy headers
  Given the VM has the deployment
  When a request arrives through the exe.dev proxy
  Then docs/deployment.md records the proxy headers and the header with the real client IP
  And it explains whether the server can identify requests from the proxy
```

Proof: the observed headers in `docs/deployment.md`
and on issue #9.

## Out of scope

Rate limiting, client IP detection in the server, and bot detection
([#10](https://github.com/NakamaDevs/atode/issues/10)). Off-VM backups.
Multi-tenant auth. Updates, deletes, and conflicts
([#7](https://github.com/NakamaDevs/atode/issues/7)). Server-side URL
normalization.
