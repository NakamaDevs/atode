# Run your own Atode server

This guide starts an Atode server on your computer or your host. You need no
GitHub account and no help from NakamaDevs. Spec:
[GH-113](specs/gh-113-self-hosting.md).

## What you need

- Docker with Compose 2.23.1 or later: `docker compose version`.
- An amd64 (x86-64) host. The server image is for amd64 only. Docker Desktop
  and OrbStack on an Apple Silicon Mac emulate it. An arm64 Linux host needs
  QEMU emulation, which we did not test.
- `curl` and `openssl`.
- For other devices than this computer: a host name and a reverse proxy with
  HTTPS. See [step 5](#5-use-a-host-name-with-https).

Decide the address first. A passkey works only on the host name that made
it. If you want a public name, do step 5 before step 3.

## 1. Download the two files

<!-- e2e: download -->
```sh
mkdir atode && cd atode
curl -fsSLO https://raw.githubusercontent.com/NakamaDevs/atode/main/deploy/selfhost/compose.yaml
curl -fsSL -o .env https://raw.githubusercontent.com/NakamaDevs/atode/main/deploy/selfhost/.env.example
chmod 600 .env
echo "ATODE_DB_PASSWORD=$(openssl rand -hex 32)" >> .env
```

The last command adds the database password. It is the only secret of the
setup. Keep `.env` private, and run the command one time only: PostgreSQL
keeps the first password.

If another program uses port 8080, add a line such as `ATODE_PORT=9090` to
`.env`. Then use that port in the commands below.

## 2. Start the server

<!-- e2e: start -->
```sh
docker compose up --detach
curl -fsS --retry 30 --retry-delay 2 --retry-all-errors http://localhost:8080/livez
```

The second command waits until the server answers `OK`. It can print some
`curl` errors first. If it fails, read the log: `docker compose logs server`.

On the first start, the log has the warning "The database does not match the
target database". It names `customAttributes` and three indexes. This is
normal. Atode adds them with its own SQL, and the check does not know them.

## 3. Make the first account

<!-- e2e: invite -->
```sh
docker compose exec -T postgres sh /atode/invite.sh
```

The command prints a link. Open it in a browser, enter your name, and select
"Make a passkey". Then save the recovery code that the page shows.

- The link works one time, for 7 days. Anyone who has it can make an account.
- Run the command again for each person who gets an account.
- Without HTTPS, use Chrome on the same computer. A browser allows a passkey
  only on `https` or on `localhost`. We did not test other browsers.
- Keep the recovery code. This setup has no recovery email and no admin
  site, so the code is the only way back when you lose your passkeys.

Do not use "Sign in with GitHub". This setup has no GitHub sign-in.

## 4. Connect your clients

Each client has a setting for the server address. Enter the address of your
server, for example `https://atode.example.com/`. On the same computer,
`http://localhost:8080/` works too.

| Client | On your server |
|---|---|
| Web app | Open the address of the server. |
| Chrome extension | "Sign in" works with the version from the [Chrome Web Store](https://chromewebstore.google.com/detail/atode/demonegdocanclehldpdkjjfacaddibe) and with the ZIP of the [GitHub release](https://github.com/NakamaDevs/atode/releases). The server accepts only these two IDs. An extension with another ID needs a token. |
| CLI and local MCP server | `atode login --server <address>`. See [the CLI guide](cli.md). |
| Desktop app | Enter the address, then select "Sign in". See [the desktop guide](desktop.md). |
| Mobile app | Needs `https`. Paste a token. Do not use the passkey and GitHub sign-in of the iOS and Android apps: the apps are tied to the host name of NakamaDevs, and other servers are not tested. The buttons still show, and the app then tells you to use a token. |

If you started your server before December 28, 2026, its `compose.yaml` can
refuse "Sign in" of the Chrome Web Store version. Download the new
`compose.yaml` and start again, as in [step 8](#8-update). Your settings and
your data stay. A token works with no update.

To make a token, open "Settings" in the web app, enter a name for the
client, and add it. The page shows the token one time.

To save a link with no client, put the token in `ATODE_TOKEN`:

<!-- e2e: save -->
```sh
curl -fsS http://localhost:8080/link \
  -H "Authorization: Bearer $ATODE_TOKEN" -H 'Content-Type: application/json' \
  -d '{"method":"save","links":[{"url":"https://example.com/","normalizedUrl":"https://example.com/","title":"Example","savedAt":"2026-01-01T00:00:00.000Z","tags":[],"favorite":false,"source":"manual"}]}'
```

## 5. Use a host name with HTTPS

The server listens on `127.0.0.1` only. A reverse proxy on the same host
gives HTTPS and sends the requests to port 8080.

1. Point the DNS name at your host.
2. Add the public address to `.env`. Use your own name:

   <!-- e2e: https -->
   ```sh
   cat >> .env <<'END'
   ATODE_PUBLIC_SCHEME=https
   ATODE_PUBLIC_HOST=atode.example.com
   ATODE_PUBLIC_PORT=443
   END
   ```

3. Configure the proxy. With [Caddy](https://caddyserver.com), this is the
   whole `Caddyfile`. Caddy gets the certificate:

   <!-- e2e: caddy -->
   ```text
   atode.example.com {
     reverse_proxy 127.0.0.1:8080
   }
   ```

4. Start the server again with the new values: `docker compose up --detach`.

With another proxy, append the client address to `X-Forwarded-For`. The
server uses the last address in that header for its rate limits. Do not
publish port 8080 on a public address.

An account that you made on `localhost` has a passkey for `localhost` only.
On the new address, open `/recover` and use the recovery code to make a new
passkey.

## 6. Back up

<!-- e2e: backup -->
```sh
(umask 077 && docker compose exec -T postgres pg_dump --username atode --dbname atode --format custom > atode.dump)
```

The file has all accounts and links. Copy it, and `.env`, to another
computer. Delete old copies: a deleted account stays in an old backup.

Each person can also download their own data. See
[data ownership](data-ownership.md).

## 7. Restore

Restore into an empty setup only: a new folder on a new host (step 1), or
the same folder after [step 9](#9-remove-everything). Put `atode.dump` in the
folder. Do not run step 2 first, because the server fills the database when
it starts.

<!-- e2e: restore -->
```sh
docker compose up --detach --wait postgres
docker compose exec -T postgres pg_restore --username atode --dbname atode --exit-on-error < atode.dump
docker compose up --detach
```

The accounts, passkeys, tokens, and links are back. The passkeys work only if
the host name is the same.

## 8. Update

1. Make a backup (step 6).
2. Download the new `compose.yaml`. It names the new images by digest. Your
   settings stay in `.env`.

   ```sh
   curl -fsSLO https://raw.githubusercontent.com/NakamaDevs/atode/main/deploy/selfhost/compose.yaml
   docker compose up --detach
   ```

The server updates the database when it starts. To go back to an older
version, restore the backup with the older `compose.yaml`.

## 9. Remove everything

This command deletes the server and **all its data**. Make a backup first.

<!-- e2e: remove -->
```sh
docker compose down --volumes
```

## What this setup does not have

- **The admin site.** It needs a GitHub OAuth App. The invite command
  replaces its most important function.
- **Sign-in with GitHub, and recovery email.**
- **A second copy.** For a standby server, see [the mirror guide](mirror.md).
