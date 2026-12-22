# Data ownership

The owner set this principle on 2026-12-15, in issue
[#86](https://github.com/NakamaDevs/atode/issues/86):

> Users keep their data, by default and by design.

Each feature follows these rules.

## Rules

1. **You can run your own server.** The public image
   `ghcr.io/nakamadevs/atode-server` and the compose files in `deploy/` run
   a full server or a mirror on any amd64 Docker or Dokploy host. No step
   needs NakamaDevs. See [the self-hosting guide](self-hosting.md) and
   [the mirror guide](mirror.md).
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

## Get all your data from the server

Open `/delete-account` on your server, or select "Download a backup, or
delete your account" on the account page. Select "Make a backup", and then
"Download the backup". You get one zip file (#106). Unpack it, then use
`atode restore` on the folder. The file has:

- `links.json`, `articles/*.md`, and `manifest.json`, as a client backup.
- `account.json`: the account, the devices, the names of the passkeys, and
  the backup reports. It has no token, key, or recovery code.
- `deleted-links.json`: the links that the server keeps as deleted.

The server deletes the zip after 24 hours, or when it starts again.

## Delete your account

Each client has "Delete account". It opens the same page. The deletion needs
a sign-in of the last 10 minutes and the typed account name (#105). It
removes every row of the account from the server database at once. You cannot
undo it. These copies stay for some time:

| Copy | How long |
|---|---|
| A connected mirror | Some seconds |
| A mirror that is off | Until it connects again, or until its owner deletes it |
| Nightly database dumps | 7 days, until the next nightly run |
| `before-<release>` dumps | 28 days, until the next nightly run |
| Your devices and your own backups | Until you delete them |

`deploy/backup.sh` deletes the old dumps after each good nightly dump. While
the nightly dump fails or the timer is off, the old dumps stay. A server
without that timer has the dumps that its owner makes.

A restore of an old dump brings a deleted account back. The owner of the
server must then delete it again.

## Where your data is

| Copy | Where | How to read it |
|---|---|---|
| Each client | The local store of the extension, desktop app, mobile app, or CLI | `atode backup` writes JSON and Markdown |
| The server | PostgreSQL on the server host | The backup of the account page, `pg_dump`, or a backup from a client |
| A mirror | PostgreSQL on the mirror host | `psql` on the mirror host |
| Backups | The folder that you choose | Any text editor |
