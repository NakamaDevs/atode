# Run a mirror server

A mirror is a second Atode server that follows a main server. Its
PostgreSQL is a hot standby of the main PostgreSQL. It refuses every
request until you promote it. Then it serves the clients as the main
server. Spec: [GH-86](specs/gh-86-mirror-server.md). Principle:
[data ownership](data-ownership.md).

Any Docker or Dokploy host can run a mirror. The steps below use these
names:

| Name | Meaning |
|---|---|
| main host | The host of the main server and its PostgreSQL |
| mirror host | The host of the mirror |
| `MAIN_TS` | The Tailscale IPv4 address of the main host, `tailscale ip -4` |
| `MIRROR_TS` | The Tailscale IPv4 address of the mirror host |

The data goes only over Tailscale, which encrypts it with WireGuard. The
main PostgreSQL publishes port 5432 only on `MAIN_TS`. Only the role
`atode_replica`, from `MIRROR_TS` only, can connect for replication.

## What a mirror is not

- **Not a backup.** A delete on the main server reaches the mirror in
  about a second. Keep backups (`atode backup`, and the nightly dumps).
- **Not automatic.** A person decides to take over and runs `promote.sh`.
  An automatic switch over a broken link can split the data.

## 1. Tailscale on both hosts

On each host:

```sh
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --hostname atode-main     # atode-mirror on the mirror host
tailscale ip -4
```

In the Tailscale access controls, allow only the mirror to reach port
5432 of the main host. With the tags `tag:atode-main` and
`tag:atode-mirror` (`sudo tailscale up --advertise-tags=tag:atode-main`):

```json
{
  "tagOwners": {
    "tag:atode-main": ["autogroup:admin"],
    "tag:atode-mirror": ["autogroup:admin"]
  },
  "grants": [
    {"src": ["tag:atode-mirror"], "dst": ["tag:atode-main"], "ip": ["tcp:5432"]}
  ]
}
```

## 2. Prepare the main PostgreSQL

Make a replication password, and keep it on the main host:

```sh
openssl rand -hex 32 > replica-password
chmod 600 replica-password
```

Run `main-setup.sh` in the main PostgreSQL container, from the directory
of the main compose file. Give it `MIRROR_TS`:

```sh
ATODE_REPLICA_PASSWORD=$(cat replica-password) docker compose exec -T \
  -e ATODE_REPLICA_PASSWORD postgres sh -s -- MIRROR_TS < deploy/mirror/main-setup.sh
```

It makes the role `atode_replica` (`LOGIN REPLICATION` only), the slot
`atode_mirror`, one `pg_hba.conf` line for `MIRROR_TS/32`, and sets
`max_slot_wal_keep_size` to `4GB` (`ATODE_MIRROR_WAL_KEEP` changes it). A
second run changes nothing.

Then publish port 5432 on `MAIN_TS` only. With a compose file of your own,
add `deploy/compose.replication.yaml` and set `ATODE_REPLICATION_BIND`:

```sh
ATODE_REPLICATION_BIND=MAIN_TS docker compose \
  -f compose.yaml -f compose.replication.yaml up --detach postgres
```

The slot keeps the WAL that the mirror did not receive, up to the size
limit. If the mirror stops for longer than that, the slot is lost. Then
start the mirror again from an empty volume (step 4).

## 3. The values of the mirror

`deploy/mirror/mirror.env.example` lists them:

| Name | Value |
|---|---|
| `ATODE_IMAGE` | `ghcr.io/nakamadevs/atode-server@sha256:<digest>`, from the server release notes. Use the release of the main server. |
| `ATODE_MIRROR_MAIN_HOST` | `MAIN_TS` |
| `ATODE_REPLICA_PASSWORD` | The content of `replica-password` |
| `ATODE_DB_PASSWORD` | The database password of the main server. The standby has the same roles. |
| `ATODE_API_TOKEN` | The API token of the main server |
| `ATODE_OWNER_GITHUB_ID`, `ATODE_OWNER_GITHUB_LOGIN`, `ATODE_ALLOWED_GITHUB_IDS` | As on the main server |

The optional values are in the example file. Never commit the values.

## 4. Start the mirror

With Docker Compose, in a checkout of this repository:

```sh
cd deploy/mirror
cp mirror.env.example .env    # then fill in the values
chmod 600 .env
docker compose up --detach
```

With Dokploy:

1. Create a **Compose** app. Provider: Git, repository
   `https://github.com/NakamaDevs/atode`, branch `main`, compose path
   `deploy/mirror/compose.yaml`.
2. In **Environment**, set the values of step 3.
3. Deploy. Do not add a domain yet.

The first start copies the whole main database with `pg_basebackup`. Then
the standby streams the changes. Check it on the mirror host:

```sh
docker compose exec -T postgres sh /atode/status.sh
curl --silent http://127.0.0.1:8080/mirror/status
```

`/mirror/status` gives `"role":"mirror"`, the receiver state
(`streaming`), `replayDelaySeconds` (the time since the last replayed
commit; it grows while nobody writes), and `unappliedBytes`. Every other
request gets `503` with `Retry-After: 30`.

The E2E (`mise run e2e:mirror`) measured the delay from a save to the row
on the mirror on one Docker host. See the evidence of #86.

## 5. Take over

1. Stop the main server if you can reach the main host:

   ```sh
   docker compose stop server postgres
   ```

2. On the mirror host, promote the standby. In Dokploy, find the project
   name with `docker compose ls`:

   ```sh
   docker compose -p <project> exec -T postgres sh /atode/promote.sh
   ```

   `promote.sh` refuses while the main PostgreSQL still answers over
   Tailscale (exit code 3). It waits until the standby has applied what it
   received (exit code 4 after 60 seconds), then promotes it. The mirror
   server starts as the main server by itself in about 10 seconds.

3. Check it: `curl --silent http://127.0.0.1:8080/mirror/status` gives
   `"role":"main"`.

4. Point the public name at the mirror host (step 6).

After a takeover, the old main host must not start its PostgreSQL as a
main database again. Start it as a new mirror from an empty volume.

## 6. The public name and the clients

Passkeys, the GitHub OAuth Apps, the extension sign-in, and the iOS app
links are bound to the public name of the server. Keep the same name, and
move it to the mirror host in DNS. Then no client changes, and every
sign-in keeps working.

A mirror on another name gets no passkey sign-in, because the passkey
relying party is the name. Set `ATODE_PUBLIC_HOST` to that name. The
extension, the CLI, the desktop app, and the mobile app have a server URL
setting. Connect them with a token that you made before the takeover.

## Owner steps for atode.nakamadevs.com

These steps change the owner's hosts, Tailscale, Dokploy, and DNS. Only
the owner runs them. The commands assume the main host `atode-hdd.exe.xyz`
and a checkout of this repository on the owner's Mac.

1. **Tailscale.** Run step 1 on `atode-hdd.exe.xyz` (tag
   `tag:atode-main`) and on the Dokploy host (tag `tag:atode-mirror`).
   Add the access rule of step 1.

2. **Public image.** In GitHub, open the package `atode-server` of
   NakamaDevs, and set its visibility to public.

3. **Replication password**, on the main host:

   ```sh
   ssh atode-hdd.exe.xyz 'umask 077 && openssl rand -hex 32 > atode/shared/replica-password'
   ```

4. **Main setup**, from the Mac checkout. Replace `MIRROR_TS`:

   ```sh
   ssh atode-hdd.exe.xyz 'cd atode/current && ATODE_REPLICA_PASSWORD=$(cat ../shared/replica-password) docker compose exec -T -e ATODE_REPLICA_PASSWORD postgres sh -s -- MIRROR_TS' < deploy/mirror/main-setup.sh
   ```

5. **The port on Tailscale.** Write the address, then deploy. The next
   `mise run deploy` adds `compose.replication.yaml` and restarts
   PostgreSQL with port 5432 on the Tailscale address only:

   ```sh
   ssh atode-hdd.exe.xyz 'umask 077 && printf "ATODE_REPLICATION_BIND=%s\n" "$(tailscale ip -4)" > atode/shared/replication.env'
   ```

6. **Dokploy.** Make the Compose app of step 4. Read the values of step 3
   on the main host, and paste them into the Environment of the app:

   ```sh
   ssh atode-hdd.exe.xyz 'cat atode/shared/db-password atode/shared/api-token atode/shared/replica-password atode/shared/access.env'
   ```

7. **Takeover only.** Run step 5 on the Dokploy host. Then, in Dokploy,
   add the domain `atode.nakamadevs.com` to the service `server`, port
   8080. In DNS, point `atode.nakamadevs.com` at the Dokploy host, or at
   its Cloudflare Tunnel if the host has no public address.
