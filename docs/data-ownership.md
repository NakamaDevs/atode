# Data ownership

The owner set this principle on 2026-12-15, in issue
[#86](https://github.com/NakamaDevs/atode/issues/86):

> Users keep their data, by default and by design.

Each feature follows these rules.

## Rules

1. **You can run your own server.** The public image
   `ghcr.io/nakamadevs/atode-server` and the compose files in `deploy/` run
   a full server or a mirror on any Docker or Dokploy host. No step needs
   NakamaDevs. See [the mirror guide](mirror.md).
2. **Open formats.** Your data is readable without Atode:
   - A backup (#71) is JSON and Markdown files in a folder.
   - A restore (#72) reads the same files.
   - A server and its mirror keep the data in a standard PostgreSQL
     database. `pg_dump` and `psql` read it.
3. **Every store says where the data is and how to get it out.** A
   feature that stores user data says, in its spec and its guide, where
   the data is and how a user exports it.
4. **A copy is not a backup.** A mirror follows the main server, so a
   delete on the main server reaches the mirror too. Keep backups.

## Where your data is

| Copy | Where | How to read it |
|---|---|---|
| Each client | The local store of the extension, desktop app, mobile app, or CLI | `atode backup` writes JSON and Markdown |
| The server | PostgreSQL on the server host | `pg_dump`, or a backup from a client |
| A mirror | PostgreSQL on the mirror host | `psql` on the mirror host |
| Backups | The folder that you choose | Any text editor |
