# GH-113 spec: self-host Atode with one compose file and one guide

Issue: [#113](https://github.com/NakamaDevs/atode/issues/113).
Releases: none. The setup uses the released server image.

## Goal

A person outside NakamaDevs runs their own Atode server with one compose
file and one guide. They need Docker, and no account at GitHub or
NakamaDevs.

## What exists today

- `deploy/compose.yaml` is for the owner's VM. It has the paths, the names,
  and the Apple IDs of that host.
- `docs/mirror.md` needs a main server that already runs.
- `ghcr.io/nakamadevs/atode-server` is public. Server 0.16.0 is for
  linux/amd64 only.
- A new account needs an invite or a GitHub user on the allowlist. Only the
  admin site makes an invite, and the admin site needs a GitHub OAuth App.
- Passkeys need `https`, or `http://localhost`.

## Decisions

1. **Two files.** `deploy/selfhost/compose.yaml` and
   `deploy/selfhost/.env.example`. No other file of the repository is
   necessary, so a person downloads two files and needs no checkout.
2. **The first invite comes from the compose file.** The compose file holds
   a short script as an inline config of the `postgres` service. The script
   writes the hash of a new invite to the database and prints the link. It
   works with the released image, so this issue needs no server release. The
   script knows the `invite` table. The image is pinned, and the E2E runs
   the script, so a change of the table shows before the pin moves.
3. **Images by digest.** The compose file names the server and PostgreSQL by
   digest. PostgreSQL has the digest of `deploy/compose.yaml`.
4. **The database password is the only secret.** The guide makes it with
   `openssl rand`. Compose stops with a message when it is not set.
5. **Loopback only.** The server port is on `127.0.0.1`. A reverse proxy on
   the host gives HTTPS. PostgreSQL and the admin port are not published.
6. **Private ranges are trusted proxies.** Docker can give the network an
   address outside `172.16.0.0/12`. Then the server would count all clients
   as one client in the rate limits. Only a process on the host reaches the
   port, so the compose file trusts the private ranges.
7. **The E2E runs the guide.** Each shell block that the E2E runs has a
   marker in `docs/self-hosting.md`. The E2E reads the commands from there,
   so the guide and the test cannot differ.

## Not in scope

- The admin site, GitHub sign-in, and recovery email of a self-hosted
  server.
- An arm64 server image.

## Acceptance criteria

```gherkin
Scenario: GH113-AC1 The compose file needs no other file and holds no secret
  Given only deploy/selfhost/compose.yaml in an empty folder
  When Compose reads it with a database password in the environment
  Then it has the services postgres and server, each image pinned by digest
  And only the server publishes a port, on 127.0.0.1
  And no value names a host, an owner, or an Apple ID of NakamaDevs
```

```gherkin
Scenario: GH113-AC2 A missing password stops the start
  Given no ATODE_DB_PASSWORD
  When Compose reads the file
  Then it fails and names ATODE_DB_PASSWORD
```

```gherkin
Scenario: GH113-AC3 The guide makes the first account from an empty folder
  Given an empty folder and the commands of docs/self-hosting.md
  When a person starts the setup, opens the printed invite, and makes a passkey
  Then the person is signed in, and the server has one account
```

```gherkin
Scenario: GH113-AC4 The new account saves and lists a link
  Given the first account and a token from its account page
  When a client saves a link with the token
  Then the client and the web app list the link
```

```gherkin
Scenario: GH113-AC5 A backup restores into an empty setup
  Given a backup made with the command of the guide
  When the person removes the setup and its data, and restores the backup
  Then the same token lists the same link
```

```gherkin
Scenario: GH113-AC6 The setup works with HTTPS behind a reverse proxy
  Given a public host name in .env and the proxy configuration of the guide
  When a person opens the invite at the https address and makes a passkey
  Then the person is signed in and can save a link
```

```gherkin
Scenario: GH113-AC7 The Chrome extension can sign in on another host name
  Given a self-hosted server
  When the sign-in page opens for the extension ID of the release ZIP, or of
  the Chrome Web Store (#168)
  Then the server shows the sign-in page
  And it refuses another extension ID
```

```gherkin
Scenario: GH113-AC8 Remove leaves nothing behind
  Given a setup that runs
  When the person runs the remove command of the guide
  Then no container, volume, or network of the setup is left
```

```gherkin
Scenario: GH113-AC9 The site links to the guide
  Given the GitHub Pages site
  When a person reads the self-host section
  Then it links to docs/self-hosting.md
```

## Tests

- `scripts/test_selfhost_files.py` checks AC1, AC2, and AC9. It runs in
  `mise run verify`.
- `mise run e2e:selfhost` checks AC3 to AC8 with Docker and Chrome. It writes
  `build/evidence/gh113-selfhost-e2e-output.txt`. Chrome's virtual
  authenticator makes the passkey.
