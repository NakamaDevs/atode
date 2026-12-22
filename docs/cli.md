# The Atode CLI

`atode` saves, finds, and manages your Atode links from a terminal. It
keeps a local copy of your links, so `atode list` and `atode search` answer
at once and work with no network. `atode save` also works with no network;
the link goes to the server at the next sync.

Spec: [GH-34](specs/gh-34-cli.md). Code: `packages/atode_cli`.

## Install

### Linux (x64 and arm64)

1. Download `atode-cli-<version>-linux-x64.tar.gz` (or `linux-arm64`) and
   `SHA256SUMS` from the newest `cli-v` release on the
   [releases page](https://github.com/NakamaDevs/atode/releases).
2. Check the download, unpack it, and put `atode` on your `PATH`:

   ```sh
   sha256sum --check --ignore-missing SHA256SUMS
   tar -xzf atode-cli-<version>-linux-x64.tar.gz
   install -m 755 atode ~/.local/bin/atode
   atode --version
   ```

3. Install `secret-tool`, which stores the token in your keyring:
   `sudo apt install libsecret-tools` (Debian, Ubuntu), or the `libsecret`
   package (Fedora, Arch). A desktop session starts the keyring. On a
   server with no keyring, see [No keyring](#no-keyring).

### macOS (Apple Silicon)

1. Download `atode-cli-<version>-macos-arm64.tar.gz` and `SHA256SUMS` from
   the newest `cli-v` release on the
   [releases page](https://github.com/NakamaDevs/atode/releases). Releases
   from 0.4.1 have the macOS archive.
2. Check the download, unpack it, and put `atode` on your `PATH`:

   ```sh
   shasum -a 256 --check --ignore-missing SHA256SUMS
   tar -xzf atode-cli-<version>-macos-arm64.tar.gz
   xattr -d com.apple.quarantine atode 2>/dev/null
   install -m 755 atode ~/.local/bin/atode
   atode --version
   ```

The binary is not signed with a Developer ID, and Apple did not notarize
it. It has only the ad hoc signature that the Dart compiler makes. Two
things follow:

- **Gatekeeper.** A browser marks a download with the quarantine flag, and
  macOS then refuses to open the binary ("Apple could not verify..."). The
  `xattr` line above removes the flag. Run it only after the checksum line
  says `OK`. A download with `curl` or `gh` has no flag, and then `xattr`
  prints nothing.
- **Keychain.** macOS ties a Keychain entry to the program that wrote it.
  So after you install a new version, macOS can ask for your login
  password one time when `atode` reads the token that the old version
  stored. Select "Always Allow", or run `atode login --token` again.

There is no binary for an Intel Mac. To build from the repository on an
Apple Silicon Mac, run `mise run cli:build:macos` and unpack
`build/cli/atode-cli-<version>-macos-arm64.tar.gz`.

## Sign in

```console
$ atode login
Opening the browser to sign in on https://atode.nakamadevs.com/
Signed in on https://atode.nakamadevs.com/. The sign-in is in the macOS Keychain.
```

1. `atode login` opens the sign-in page of the server in your browser. The
   page names the client "Command line" and this computer.
2. Select "Allow with a passkey", or "Sign in with GitHub" and then
   "Allow". See [passkeys.md](passkeys.md).
3. The browser shows "the sign-in continues in the terminal". Close the
   window.

You copy no token. The command listens on `127.0.0.1` on a free port for
the answer of the browser, and waits 5 minutes. It gets a one-time code,
not a token, and trades the code with the server
([client-sign-in.md](client-sign-in.md)).

When the browser does not open, the command prints the address. Open it in
a browser on the same computer. `atode login --no-browser` prints the
address and opens nothing. It does not go with `--token`, `ATODE_TOKEN`, or
`--json`: the command then ends with exit code 1.

`--server <url>` selects another server. The URL must start with
`https://`; plain `http://` works only for a server on the same computer.

`atode logout` ends the sign-in on the server and deletes it from the
store. The device then shows as revoked in the web app.

### Sign in with a token

Use a token on a computer with no browser, for example over SSH, or in a
script.

1. Open the Atode web app on another computer and sign in.
2. Under Devices, make a device, for example "CLI on my server". The web
   app shows its token one time.
3. Run `atode login --token` and paste the token at the prompt. The
   terminal does not show it.

```console
$ atode login --token
Make a client in the web app at https://atode.nakamadevs.com/ and paste its token here:
Signed in on https://atode.nakamadevs.com/. The token is in the macOS Keychain.
```

A script sends the token on standard input:
`pass show atode | atode login --token`. A token is never a command-line
argument, because other programs can read the arguments of a process.

### Where the token is

| System | Store |
|---|---|
| macOS | The login Keychain: a generic password with the service `dev.nakamadevs.atode` and the profile name as the account |
| Linux | The Secret Service (GNOME Keyring, KWallet), through `secret-tool`, with the same service and account |

No token is ever in a file, an argument, a log line, or the output.

### You sign in one time

`atode login` gets a device session
([#54](https://github.com/NakamaDevs/atode/issues/54)). `atode login --token`
trades the pasted token for one. The pasted token works one time: after the
login it is of no use to anybody.

The entry of the profile in the store then holds two tokens:

- An access token, which the commands send. It works for 1 hour.
- A refresh token. When the access token ends, the command trades the
  refresh token for a new pair and stores it. You see nothing of this.

You stay signed in while you use the profile. A profile that makes no call
to the server for 30 days is signed out; run `atode login` again.

Each refresh token works one time. If somebody copies it and uses it, the
second use, yours or theirs, signs the device out on the server, and the
copy is of no use. Then `atode` says that the server refused the token. Run
`atode login` again. A restored backup of the
Keychain has the same effect.

A profile from a version before 0.5.0 holds the pasted token. Its next
command that calls the server trades it. After that, the checkpoint of a
GoodLinks import that was made with the pasted token is for other
credentials: run the import with `--restart`.

Two commands of one profile at the same time make one refresh. The refresh
holds the lock file `auth.lock` in the folder of the profile.

A sign-in also makes the next sync get every link again, because the
token can belong to another account. Links that the profile already has
stay in the local copy; use another profile for another account.

`atode logout` ends the device session on the server and deletes the tokens
from the store. Two cases are different. With `ATODE_TOKEN`, the command
ends nothing on the server. When the server does not answer, the command
still deletes the tokens, and the device session ends after 30 days with no
use, or when you revoke the device in the web app. `atode whoami` shows the server of the profile and checks that the
server accepts the profile.

### No keyring

On a system with no Secret Service, or with a locked keyring, a command
that needs the token fails with exit code 2 and a message that names
`ATODE_TOKEN`. Set that variable to the token instead:

```sh
export ATODE_TOKEN="$(cat /run/secrets/atode_token)"
atode login        # checks the token and stores the server URL only
atode sync
```

When `ATODE_TOKEN` is set, every command uses it and stores no token. The
token is sent as it is: there is no trade and no refresh, because the
command cannot write a new token to the variable. The token works while a
command uses it at least once in 30 days. An environment variable is weaker
than a keyring: other processes of the same user can read it.

## Commands

| Command | What it does |
|---|---|
| `atode save <url> [--title <text>]` | Saves a link in the local copy, then syncs. With no network: `Saved <ref>; will sync later`. |
| `atode list [--unread] [--all] [--limit <n>]` | Lists links, newest first, one a line: `<ref>  <title>  <url>`. `--all` includes archived links. |
| `atode search <words> [--all] [--limit <n>]` | Finds links that have every word in the title or the URL, with any case. It reads the local copy only. |
| `atode open <ref-or-url>` | Opens the link in the browser (`open` or `xdg-open`). |
| `atode read <ref-or-url>` | Marks the link as read, then syncs. |
| `atode unread <ref-or-url>` | Marks the link as not read, then syncs. |
| `atode archive <ref-or-url>` | Archives the link, then syncs. |
| `atode delete <ref-or-url>...` | Deletes archived links, then syncs. It cannot be undone, and it asks no question. If one argument names a link that is not archived, it deletes nothing and stops with exit code 1: archive the link first (#69). The other devices drop the links at their next sync. |
| `atode sync` | Sends local changes and gets the changes of other devices. |
| `atode import goodlinks` | Copies a GoodLinks library to the account. See [Import from GoodLinks](#import-from-goodlinks). |
| `atode backup <folder>` | Writes a backup of the local copy into the folder. See [Backup and restore](#backup-and-restore). |
| `atode restore <backup folder>` | Brings the links of a backup back into the account. See [Backup and restore](#backup-and-restore). |
| `atode login`, `logout`, `whoami` | See [Sign in](#sign-in). |
| `atode delete-account [--no-browser]` | Open the page of the server that deletes your account and all its data. The page asks you to sign in and to type the account name. The CLI deletes nothing itself, and the local copy stays. Use `--profile mcp` for the profile of the MCP server. |
| `atode alfred ...` | The commands that the Alfred workflow calls. See [alfred.md](alfred.md). |
| `atode mcp serve` | Runs the MCP server for an AI assistant. See [mcp.md](mcp.md). |

`list` and `search` print 50 links at most. `--limit <n>` changes that,
and `--limit 0` prints all.

A `<ref>` is the first column of `atode list`: the first 8 hexadecimal
characters of the SHA-256 of the link's normalized URL. It is the same on
every device. You can type its first 4 or more characters. A ref that
matches no link, or more than one, stops the command with exit code 4.

The CLI does not read the page of a link, so a link has a title only when
you give `--title`.

### Options for every command

| Option | Meaning |
|---|---|
| `--json` | Write one JSON document. See [JSON output](#json-output). |
| `--profile <name>`, `-p` | Use another profile. Default: `ATODE_PROFILE`, or `default`. |
| `--help`, `-h` | Show the help of the command. |

## Sync

`save`, `read`, `unread`, `archive`, and `delete` write to the local copy first and
then sync. If the sync fails, the change stays in a queue, the command
still exits with code 0, and the next sync sends it. `list`, `search`, and
`open` never call the server; run `atode sync` to get the changes of your
other devices.

The CLI follows the [sync protocol](sync-protocol.md): it sends at most
100 changes in one call. When the server answers "too many requests",
`atode sync` waits a few seconds and tries again, at most 3 times. Then it
prints `Sync waits: too many requests. Next try at HH:MM:SS.` and exits
with code 3. A command that you run before that time does not call the
server.

## Backup and restore

`atode backup <folder>` syncs first when the profile is signed in. Then it
writes a backup of the local copy into `<folder>`, in the format of the
desktop app: a folder `atode-backup-<UTC time>-cli-<profile>` with
`links.json` and `manifest.json` (#71). The newest 7 backups of the profile
stay.

The backup also keeps the article text of each link that has one, in
`articles/<sha256 of the normalized URL>.md` (#41). The manifest lists
each article file with its SHA-256. The CLI keeps a copy of the article
texts in the `articles` folder of the profile. Each backup reads only the
texts that changed since the last backup. With a server before 0.15.0,
the backup has no articles, and the links are still written.

`atode restore <backup folder>` brings the links of one backup back into
the account (#72). It needs a sign-in. It checks the backup against its
manifest, reads the account, and prints a plan:

| Group | What the restore does |
|---|---|
| Add | The account does not have the link. The restore writes it with every field of the backup. |
| Merge | The account has the link. The restore keeps the link and its fields, and adds the `customAttributes` namespaces that the account does not have. For a namespace that both have, the later `importedAt` wins. |
| Same | Nothing changes. |
| Deleted in the account | The account has deleted the link. It stays deleted. |
| Not valid | The record is not a valid link. It is skipped. |

The plan also has an `Articles` row: the article texts to add, the
texts that the account already has (kept), and the texts with no live
link. The restore never replaces an article text that the account has.
It sends the articles after the links.

Then it asks for `yes`, writes, and syncs. The restore never deletes a
link, and it never makes a second copy of one: a link is the same link
when its normalized URL is the same. A second restore of the same backup
changes nothing. A field that this version of Atode does not know cannot
come back.

| Option | What it does |
|---|---|
| `--dry-run` | Print the plan, and write nothing. |
| `--yes` | Write with no question. `--json` needs it, or `--dry-run`. |

## Import from GoodLinks

`atode import goodlinks` copies every link of a GoodLinks library to your
Atode account: the URL, the title, the saved time, the read time, the
star (as favorite), and the tags. It also keeps all other GoodLinks data
of each link in the `goodlinks` namespace of `customAttributes`: every
field of the link (for example the summary, the author, and the word
count) and every highlight. It also sends the article text that GoodLinks
has in its cache, as Markdown, to the server's article store. It never
changes GoodLinks: it starts the `goodlinks` CLI only with `link search`,
`highlight search`, and `link content <id> --format markdown
--auto-download false`. With `--auto-download false`, GoodLinks reads
only its cache and never downloads a page.

The article text needs a server with the `article` endpoint (server
0.15.0 or later). With an older server, use `--no-articles`.

Conditions:

- A Mac with GoodLinks for macOS 4.1 or later. GoodLinks must run, and
  Settings → API must be on.
- `atode login` is done for the profile.
- The link limit of the account is above the size of the library. The
  default limit of a server is 250,000 links.

Steps:

1. Count first. This sends nothing:

   ```sh
   atode import goodlinks --dry-run
   ```

2. Import. The command shows the server, the profile, and the count of
   the dry run, and waits for `yes`:

   ```sh
   caffeinate -i atode import goodlinks
   ```

   `caffeinate -i` keeps the Mac awake. A library of 150,000 links takes
   about 80 to 90 minutes, and GoodLinks sets that time.

3. Get the links into the local copy of the CLI: `atode sync`.

```console
$ atode import goodlinks --dry-run
Dry run: reading GoodLinks, sending nothing.
page 1: 250 read, 248 to send, reached 2012-01-01
...
GoodLinks import, dry run, finished. Nothing was sent.
  read:           1000
  to send:        995
  skipped:        5 (not-http 5, invalid 0)
  suspect dates:  0
  highlights:     12
  GoodLinks size: 394.9 KiB
  articles:       599 to send (1.2 MiB), 395 with no cached text, 1 too large
  URLs that another link of the library already has: 0
```

The article reads take time: about 0.1 seconds for each link. A library
of 140,000 links takes about 4 hours. Use `--no-articles` for a fast run
of the links only.

### If it stops

The import writes a checkpoint after each page that the server accepted.
After a failure, a closed terminal, or Ctrl-C, run the same command again:
it goes on from the checkpoint. The server ignores a link that the account
already holds, so a repeated page changes nothing, and a second full run
adds no link.

| Message | What to do |
|---|---|
| `GoodLinks gave no answer in 10 tries` | Check that GoodLinks runs and that Settings → API is on. Then run the same command. GoodLinks is sometimes slow for a minute; the import already waits and tries again. |
| `The account is at its limit of N links` | Raise the limit of the account on the server (`ATODE_MAX_LINKS_PER_ACCOUNT`), then run the same command. |
| `The server answered "too many requests"` | Wait some minutes, then run the same command. |
| `The checkpoint of this import is for another server` (or token) | The profile has new credentials. Run the command with `--restart`. |
| `An import already runs for this profile` | Wait for the other import. |

Ctrl-C stops the import after the request that runs. The exit code is
then 130.

### Options

| Option | Meaning |
|---|---|
| `--dry-run` | Read and count the library, and send nothing. A dry run has its own checkpoint. |
| `--yes` | Start a real import with no question. `--json` needs it. |
| `--restart` | Forget the checkpoint and read from the first link. |
| `--show-skipped` | Print the GoodLinks ID and the reason of each skipped link. |
| `--quiet` | Print no progress. |
| `--no-articles` | Read and send no article text. The default reads the cached text of each link. |
| `--articles-for-new-links` | Read the article only of a link that the server did not have at the start of the import. The server keeps the articles it has, and the import does not compare them. Only for a real import with articles. |
| `--batch-size <1-100>` | The most links in one call to the server. Default: 100. |
| `--page-size <1-1000>` | The links in one GoodLinks request. Default: 1000. A smaller page can miss links: GoodLinks does not keep a stable order for links with the same saved time. |
| `--goodlinks-bin <path>` | The `goodlinks` CLI. Default: the one in `/Applications/GoodLinks.app`, then `PATH`. |
| `--goodlinks-retries <n>` | The tries for one GoodLinks request. Default: 10. |
| `--goodlinks-pause <seconds>` | The wait between two tries. Default: 15. |

### What the summary counts

| Line | Meaning |
|---|---|
| `read` | Links read from GoodLinks, each one time. `read` = `new` + `already stored` + `skipped`. |
| `new` | Links that the server stored. |
| `already stored` | Links whose URL the account already held. The stored link stays as it is. Two GoodLinks links that differ only in case, a last `/`, or a fragment are one link in Atode: the older one is stored. |
| `skipped`, `not-http` | The URL is not `http` or `https`. |
| `skipped`, `invalid` | Atode cannot use the URL. |
| `skipped`, `refused` | The server refused the link. |
| `suspect dates` | Links with a saved time before 2000. They are imported with that time. |
| `highlights` | Highlights put into the `goodlinks` namespace of a link. |
| `GoodLinks size` | The size of the `goodlinks` namespace values, in canonical JSON. Each client's local copy grows by about this much. A dry run shows it before any write. |
| `GoodLinks data` | The `goodlinks` namespace of each link: `updated` (new or changed), `unchanged` (the same as before), `not found` (the link was deleted in Atode, so it stays deleted), and `skipped` (larger than 64 KiB, or refused; the link itself is stored). |
| `articles` | The cached article text: `stored` (new or changed), `unchanged`, `not found` (the link was deleted in Atode), `with no cached text`, and `too large` (more than 1 MiB; the link is stored with no text), and the size of the text. In a dry run: the texts `to send`. |

### What the import does not keep

- The text of an article that GoodLinks has not cached. The import never
  makes GoodLinks download it.
- An article text of more than 1 MiB. The link is stored with no text.
- The read time, the star, and the tags of a link that the account
  already holds. The import adds or replaces only the `goodlinks`
  namespace of that link.
- A link whose URL is not `http` or `https`. Its GoodLinks data has no
  link to go with.
- A link that you deleted in Atode after its saved time in GoodLinks. It
  stays deleted.

### Privacy

The output and the files of the import hold counts, GoodLinks IDs, and
times. They hold no URL, title, or tag. The checkpoint is
`import/goodlinks.json` in the profile folder, with mode `0600`.

Exit codes: 0 success, 1 a wrong option or an import that did not start,
2 sign-in, 3 GoodLinks, the server, or the link limit, 130 Ctrl-C.

## Profiles and files

A profile is one token, one server URL, and one local copy. The Alfred
workflow ([alfred.md](alfred.md)) uses the profile `alfred`, so it has its
own token that you can revoke by itself.

| System | Folder of a profile |
|---|---|
| macOS | `~/Library/Application Support/atode/<profile>/` |
| Linux | `$XDG_DATA_HOME/atode/<profile>/`, or `~/.local/share/atode/<profile>/` |

`ATODE_HOME` replaces the `atode` folder. The profile folder has mode
`0700` and its files mode `0600`:

| File | Holds |
|---|---|
| `bucket-00.jsonl` to `bucket-ff.jsonl` | The local copy of your links. Each link is in one of these 256 files, so a save writes one small file |
| `atode.links.v1.json` | Only in a profile of version 0.7.0 or older: every link in one file. The first command of a newer version moves the links to the bucket files and removes this file |
| `atode.sync.v1.json` | The queue of unsent changes and the sync position |
| `atode.config.v1.json` | The server URL |
| `links.index` | The saved time, the state, and the place of each link in the bucket files. It holds no URL and no title. You can delete it: the next command makes it again |
| `lock` | Empty. Two `atode` processes use it to take turns. |
| `import/` | The checkpoint, the lock, and the dry run counts of an import. No link data. |

Update the CLI, the MCP server, and the desktop app together. A version
that still reads `atode.links.v1.json` shows no links in a profile that a
newer version moved. It loses no data: the newer version takes each link
that the older one saves there.

These files hold your reading list in plain text. The modes keep other
users of the computer out, but not other programs that you run.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success. Also a save or a change that is queued for a later sync. |
| 1 | The command line is not valid, or the Atode desktop app turned the MCP server off (`atode mcp serve`, error code `mcp_off`). |
| 2 | Sign-in: no token, a token that the server refuses, or a token store that is not there. |
| 3 | The network or the server failed, or the sync waits after "too many requests". |
| 4 | No link, or more than one link, matches. |
| 70 | An error in `atode` itself, or a local file that it cannot read. |

## JSON output

With `--json`, a command writes one JSON document on one line of standard
output. Every document has `"schema": "atode.cli.v1"` and `"command"`. An
error is one document on standard error, with `schema`, `code`, and
`message`, and standard output stays empty.

A link:

```json
{
  "ref": "2dce0a4c",
  "url": "https://example.com/a",
  "normalizedUrl": "https://example.com/a",
  "title": "",
  "savedAt": "2026-12-09T12:00:00.000Z",
  "readAt": null,
  "archivedAt": null,
  "favorite": false,
  "tags": [],
  "source": "manual"
}
```

| Command | Fields next to `schema` and `command` |
|---|---|
| `list`, `search` | `links` (and `query` for `search`) |
| `save` | `created`, `link`, `sync` |
| `read`, `unread`, `archive` | `link`, `sync` |
| `delete` | `deleted` (the deleted links), `sync` |
| `open` | `link` |
| `sync` | `sync` |
| `login`, `whoami` | `serverUrl`, `profile`, `vault` |
| `delete-account` | `url`, `opened` |
| `import` | `source`, `dryRun`, `end`, `resumed`, `pages`, `read`, `new`, `alreadyStored` (or `toSend` and `duplicateUrls` in a dry run), `skipped`, `suspectDates`, `articles` (`found`, `stored`, `unchanged`, `none`, `tooLarge`, `unavailable`, `notFound`, `bytes`, and `skippedKnown` with `--articles-for-new-links`; not with `--no-articles`), `retries`, `serverCalls`, `warnings`, and `skippedIds` with `--show-skipped` |
| `logout` | `profile`, `deleted`, `revoked` |
| `--version` | `version` (no `command`) |

`sync` is `null` when the profile is not signed in or nothing changed.
Otherwise it has `status` (`synced`, `waits`, `refused`, or `failed`),
`sent`, `received`, `retryAt`, and `error`.

Error codes: `usage`, `not_signed_in`, `token_refused`, `sign_in_failed`,
`vault_failed`, `server_failed`, `sync_failed`, `sync_waits`, `not_found`,
`not_unique` (with `matches`, a list of links), `open_failed`, `no_folder`,
and `internal`. The import adds `no_goodlinks`, `goodlinks_failed`,
`link_quota_exceeded`, `interrupted`, `import_running`, `not_confirmed`,
`checkpoint_mismatch`, `checkpoint_unknown`, `checkpoint_damaged`, and
`articles_unsupported` (the server has no article store; use
`--no-articles`); an
import that stops before its end has its counts in `summary`.

Text output replaces each control character and each character that
changes the direction of text with a space. JSON output writes them as
`\u` escapes.

## Use it as a library

`package:atode_cli` is a library first. The Alfred workflow (#28), the MCP
server (#29), and the desktop app (#30) call the same code as the binary:

```dart
import 'package:atode_cli/atode_cli.dart';

Future<void> main() async {
  final atode = openProfileService('alfred');
  final links = await atode.search('dart guides', limit: 9);
  for (final link in links) {
    print('${linkRef(link)} ${link.title}');
  }
  await atode.save('https://dart.dev/', title: 'Dart');
  await atode.sync();
}
```

- `AtodeService` saves, lists, searches, changes, and syncs.
- `TokenVault` is an interface. An app with its own secure storage gives
  its own vault to `AtodeService`.
- `SignIn` is the seam for sign-in. `BrowserSignIn` opens the sign-in page
  of the server, and `PastedTokenSignIn` takes a token.
- `runAtode` runs a command line and returns the exit code.

`lib/src/sync/` is pure Dart. It moves to the shared package of
[#17](https://github.com/NakamaDevs/atode/issues/17); the files on disk
keep their format.

## Limits

- The macOS binary is not signed with a Developer ID. No Windows or Intel
  Mac binary.
- No tags, no title edits, and no delete command.
- No search in the text of a page.
- No background sync: the CLI syncs when a command runs.
- With 150,000 links that have GoodLinks data, `atode list` takes about
  40 ms, and `atode search` or a command with a ref less than 0.5 s, on a
  MacBook with Apple M1 Max. The first of these commands after an update of
  the CLI, or after a large sync, makes the file `links.index` again and
  takes 1 to 3 seconds. `--limit 0` takes longer, because it reads each
  link that it prints.
