# GH-86 spec: a mirror server that can take over

Issue: [#86](https://github.com/NakamaDevs/atode/issues/86).
Releases: the next `server-v` release (mirror mode, the mirror files, and
the public image). No client changes.

## Goal

A second Atode server runs on a Docker or Dokploy host as a mirror of the
main server. It follows the main database with a known, measured delay and
refuses writes, so the two copies never split. If the main host is down or
lost, one command promotes the mirror, and the mirror serves the clients.

The setup is generic. Any user can run a mirror, or a full server, of
their own from the public image and the compose files, with the guide in
`docs/mirror.md`. The owner's Dokploy is one such host.

## Principle: users keep their data

The owner set this principle on 2026-12-15 (comment on #86):

> Users keep their data, by default and by design.

This work records it in `README.md` and in `docs/data-ownership.md`, so
later features follow it:

1. A user can run their own server or mirror from the public image, the
   compose files, and a short guide. No step needs NakamaDevs.
2. Backups (#71), restore (#72), and the mirror use open formats that a
   user can read without Atode: JSON and Markdown files, and a standard
   PostgreSQL database.
3. A feature that stores user data says where the data is and how the
   user gets it out.

## What exists today

- The main server runs on the exe.dev VM `atode-hdd` from
  `deploy/compose.yaml`: the server image and
  `cgr.dev/chainguard/postgres` (PostgreSQL 19.0). The image is built on
  the owner's Mac and copied to the VM (`scripts/deploy.sh`). No registry
  holds it.
- Postgres has no published port. The server publishes 8080 and 8090 on
  loopback only.
- The pinned Postgres image has `pg_basebackup`, `pg_ctl`, `pg_isready`,
  and `sh` (checked 2026-12-15).
- The server image (`cgr.dev/chainguard/glibc-dynamic`) has no shell. The
  entry point is `/app/bin/main --mode production --apply-migrations`.
- Passkeys use the public origin of the server as the relying party ID
  (`ATODE_PUBLIC_ORIGIN`, `passkey_config.dart`). A passkey made for
  `atode.nakamadevs.com` works only on that domain.
- The extension, the CLI, the desktop app, and the mobile app have a
  server URL setting. The web app is served by the server, so it always
  uses the server it came from.

## Decisions

1. **PostgreSQL streaming replication over Tailscale.** The mirror
   Postgres is a hot standby of the main Postgres, with a physical
   replication slot. It is the simplest method with a known delay: the
   standby applies each commit in about a second, and Postgres reports the
   delay. A scheduled dump restore is simpler to set up, but its delay is
   the schedule (minutes to hours), and each restore replaces the whole
   database. Logical replication needs a publication for each table and
   more care with each migration.
2. **The data leaves the main host only over Tailscale.** The main
   Postgres publishes port 5432 only on the address in
   `ATODE_REPLICATION_BIND`, the Tailscale address of the main host. The
   port is in a second compose file, `deploy/compose.replication.yaml`.
   `install-exe.sh` adds it with `COMPOSE_FILE` only when the owner
   writes `shared/replication.env`, so the main deploy does not change
   until then. WireGuard encrypts the link. The `pg_hba.conf` line allows only the
   replication role, only from the one Tailscale address of the mirror,
   with `scram-sha-256`.
3. **A slot with a size limit.** The slot `atode_mirror` keeps the WAL
   that the mirror has not received. `max_slot_wal_keep_size` (default
   `4GB`) stops a stopped mirror from filling the disk of the main host.
   Past the limit the slot is lost, and the mirror must start again from
   an empty volume (`docs/mirror.md`).
4. **Mirror mode in the server.** With `ATODE_MIRROR=true`, the server
   checks `pg_is_in_recovery()` before it starts Serverpod. While the
   database is in recovery, it does not apply migrations and does not
   write. It answers every request with `503` and `Retry-After: 30`,
   except `GET /mirror/status`. It checks again every 5 seconds. When the
   database leaves recovery, it starts as a main server: migrations,
   endpoints, web app. So a promotion needs only `pg_promote()`, and the
   compose file and the Dokploy app do not change.
5. **The mirror refuses reads too.** A read from a standby is safe, but
   the server writes on many reads (sessions, rate limits, sign-in
   state). One clear answer for all requests is simpler and safe. Clients
   keep their local copy and retry.
6. **Promote with a fence check.** `deploy/mirror/promote.sh` refuses to
   promote while the main Postgres answers `pg_isready` over Tailscale.
   It prints the command that stops the main server. A main host that is
   lost does not answer, so the check passes. The check uses the
   Tailscale address, not the public name, because the public name may
   already point at the mirror.
7. **Same domain, by DNS.** The takeover moves `atode.nakamadevs.com` to
   the mirror host. Passkeys, the GitHub OAuth Apps, the extension, and
   the iOS app links are bound to that domain, so they keep working, and
   no client changes. A mirror on a second domain does not get passkey
   sign-in, because the relying party ID is the domain. Its users connect
   a client with a token from the web app of the main server before the
   takeover, or with GitHub sign-in when the owner adds that domain to an
   OAuth App. The guide says this.
8. **The same server secrets.** The mirror server gets the same
   `server.env`, `access.env`, and OAuth values as the main server. The
   owner copies them over a private channel. Tokens and sessions are
   hashes in the database, so they replicate, and they work after the
   takeover.
9. **A public image.** Each server release pushes the image to
   `ghcr.io/nakamadevs/atode-server:<version>` and names its digest in the
   release notes. The compose files name the image by digest. Making the
   GHCR package public is an owner step.
10. **The scripts run in the Postgres containers.** `main-setup.sh`,
    `promote.sh`, and `status.sh` run with
    `docker compose exec -T <service> sh -s < <script>`. They use only
    `psql`, `pg_isready`, and `sh` of the Postgres image, so they work on
    any host that runs the compose files, Dokploy included.
11. **Configuration from the environment only.** The mirror compose file
    reads every value from environment variables, so Dokploy can deploy
    it as is. `deploy/mirror/mirror.env.example` lists the names with no
    values. No secret goes in the image or the repository.

## Files

| File | Use |
|---|---|
| `deploy/compose.replication.yaml` | The main Postgres port on the Tailscale address |
| `deploy/mirror/compose.yaml` | The mirror: Postgres standby and the server in mirror mode |
| `deploy/mirror/standby-entrypoint.sh` | Starts the standby; makes it with `pg_basebackup` when the volume is empty |
| `deploy/mirror/main-setup.sh` | Runs on the main host: the replication role, the slot, the size limit, one `pg_hba.conf` line |
| `deploy/mirror/promote.sh` | Runs on the mirror host: the fence check, then `pg_promote()` |
| `deploy/mirror/status.sh` | Prints the mirror status and its delay |
| `deploy/mirror/mirror.env.example` | The variable names, with no values |
| `docs/mirror.md` | The guide, and the owner steps with exact commands |
| `docs/data-ownership.md` | The principle |

## Acceptance criteria

### Mirror mode in the server

```gherkin
Scenario: GH86-AC1 A mirror refuses every request while its database is a standby
  Given a server with ATODE_MIRROR=true and a database in recovery
  When a client calls an endpoint, opens the web app, or calls /mcp
  Then the server answers 503 with Retry-After: 30
  And the JSON body says that this server is a mirror that takes no requests
  And the server applies no migration and writes nothing to the database
```

```gherkin
Scenario: GH86-AC2 The mirror status gives the role and the delay
  Given a server with ATODE_MIRROR=true
  When a client calls GET /mirror/status
  Then the answer is 200 with JSON: role, inRecovery, receiver, replayDelaySeconds, and unappliedBytes
  And role is "mirror" while the database is in recovery, and "main" after it leaves recovery
  And replayDelaySeconds is the time since the last replayed commit, or null before the first one
  And the answer holds no address, user name, or password
  And a server without ATODE_MIRROR answers this path as before
```

```gherkin
Scenario: GH86-AC3 The mirror takes over when its database is promoted
  Given a server in mirror mode whose database is in recovery
  When the database leaves recovery
  Then within 10 seconds the server applies the migrations and starts as a main server
  And it stops the 503 answers and serves the endpoints and the web app
```

```gherkin
Scenario: GH86-AC4 A promoted mirror starts as a main server
  Given a server with ATODE_MIRROR=true and a database that is not in recovery
  When the server starts
  Then it starts as a main server at once
```

### Main host setup

```gherkin
Scenario: GH86-AC5 The main setup makes the replication role and slot once
  Given the main Postgres and the Tailscale address of the mirror
  When main-setup.sh runs with ATODE_REPLICA_PASSWORD set
  Then the role atode_replica exists with REPLICATION and LOGIN, and no other right
  And the physical slot atode_mirror exists
  And max_slot_wal_keep_size is 4GB, or the value of ATODE_MIRROR_WAL_KEEP
  And pg_hba.conf has one line for replication from that address /32 with scram-sha-256
  And the configuration is reloaded
  And a second run changes nothing
  And the password is never printed
```

```gherkin
Scenario: GH86-AC6 The main setup refuses a wide address
  Given an address that is not one IPv4 or IPv6 address, such as 0.0.0.0/0 or a host name
  When main-setup.sh runs
  Then it stops with an error and changes nothing
```

```gherkin
Scenario: GH86-AC7 The main Postgres publishes its port only when the owner asks
  Given a main host with no shared/replication.env
  When install-exe.sh installs a release
  Then the release .env has no COMPOSE_FILE, and Postgres publishes no port
  And with ATODE_REPLICATION_BIND=100.64.0.1 in shared/replication.env, the release .env adds compose.replication.yaml
  And Postgres publishes 5432 only on 100.64.0.1
  And a value that is not one IP address stops the install
```

### Mirror host

```gherkin
Scenario: GH86-AC8 The standby makes itself from the main server once
  Given an empty data volume
  When the mirror Postgres starts
  Then it runs pg_basebackup from ATODE_MIRROR_MAIN_HOST with the slot atode_mirror and writes the standby settings
  And then it starts as a hot standby
  And with a volume that has data, it starts at once and does not copy again
  And no log line holds the replication password
```

```gherkin
Scenario: GH86-AC9 The mirror compose file takes its configuration from the environment
  Given deploy/mirror/compose.yaml and the names of mirror.env.example with synthetic values
  When docker compose config runs
  Then it passes, and every value comes from an environment variable
  And the server has ATODE_MIRROR=true
  And a missing required value stops docker compose config with its name
  And the repository has no value for a secret
```

```gherkin
Scenario: GH86-AC10 Promote refuses while the main Postgres answers
  Given a mirror whose main Postgres answers pg_isready over the private link
  When promote.sh runs
  Then it does not promote
  And it prints the command that stops the main server, and exits with code 3
```

```gherkin
Scenario: GH86-AC11 Promote waits for the received changes, then promotes
  Given a mirror whose main Postgres does not answer for 3 checks over 15 seconds
  When promote.sh runs
  Then it waits until the received WAL is replayed, for at most 60 seconds
  And it runs pg_promote and waits until the database is out of recovery
  And it prints the time of the last replayed commit, the status URL to check, and the DNS step
```

### Public image

```gherkin
Scenario: GH86-AC12 A server release publishes the image
  Given a server release
  When the release workflow builds the image
  Then it pushes ghcr.io/nakamadevs/atode-server:<version> for linux/amd64
  And the release notes name the image digest
```

### End to end

```gherkin
Scenario: GH86-AC13 A local mirror takes over with no data loss beyond the measured delay
  Given a main server and a mirror on one private Docker network, on the owner's Mac
  And a synthetic account with a token
  When a client saves 200 links to the main server in 2 saves of 100
  And saves 20 more, one at a time, and the run measures each delay until the mirror has the link
  Then each delay is under 5 seconds, and the run writes the median and the maximum
  And a save to the mirror gets 503
```

```gherkin
Scenario: GH86-AC15 The client syncs against the promoted mirror
  Given the main server and the mirror of GH86-AC13 with the 220 links
  When the main server stops, promote.sh runs, and the client syncs against the mirror with the same token
  Then the client gets all 220 links
  And the evidence file holds no token and no password
```

### Documentation

```gherkin
Scenario: GH86-AC14 The principle and the guide are written
  Given README.md, docs/data-ownership.md, and docs/mirror.md
  When a user reads them
  Then README.md states the principle and links docs/data-ownership.md
  And docs/mirror.md gives the steps for any Docker or Dokploy host
  And docs/mirror.md gives the owner steps for Tailscale, Dokploy, and DNS as exact commands
```

## Owner steps

The agent prepares these commands in `docs/mirror.md` and stops. The owner
runs them:

1. Install Tailscale on the main host and on the Dokploy host, and allow
   only Postgres traffic from the mirror to the main host in the
   Tailscale access rules.
2. Make the GHCR package `atode-server` public.
3. Run `main-setup.sh` on the main host, set `ATODE_REPLICATION_BIND`, and
   restart the main Postgres.
4. Make the Dokploy compose app from `deploy/mirror/compose.yaml`, with the
   values of `mirror.env.example`.
5. At a takeover: run `promote.sh`, then point `atode.nakamadevs.com` at
   the mirror host in DNS.

## Not covered

- Automatic failover. A person decides and runs `promote.sh`, because an
  automatic switch over a broken link can split the data.
- Reads from the mirror before a takeover.
- Making a new mirror from the old main host after a takeover. The guide
  says to start the old host again as a mirror from an empty volume.
- Off-host copies of the backups. The mirror is a second copy, not a
  backup: a delete on the main server reaches the mirror too.
