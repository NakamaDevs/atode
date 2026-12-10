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

A release has no macOS binary yet
([#50](https://github.com/NakamaDevs/atode/issues/50)). Build it from the
repository:

```sh
mise run cli:build
install -m 755 build/cli/atode-macos-arm64 ~/.local/bin/atode
```

The binary is not signed with a Developer ID. macOS ties a Keychain entry
to the program that wrote it. So after you install a new build, macOS can
ask for your login password one time when `atode` reads the token that the
old build stored. Select "Always Allow", or run `atode login --token`
again.

## Sign in

1. Open the Atode web app and sign in with GitHub.
2. Under Clients, make a client, for example "CLI on my laptop". The web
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

`--server <url>` selects another server. The URL must start with
`https://`; plain `http://` works only for a server on the same computer.

Sign-in in the browser, with no token to copy, comes in a later release
([#27](https://github.com/NakamaDevs/atode/issues/27)).

### Where the token is

| System | Store |
|---|---|
| macOS | The login Keychain: a generic password with the service `dev.nakamadevs.atode` and the profile name as the account |
| Linux | The Secret Service (GNOME Keyring, KWallet), through `secret-tool`, with the same service and account |

The token is never in a file, an argument, a log line, or the output.

A sign-in also makes the next sync get every link again, because the
token can belong to another account. Links that the profile already has
stay in the local copy; use another profile for another account.

`atode logout` deletes the token from the store. The token still works
until you revoke its client in the web app. `atode whoami` shows the server
of the profile and checks that the server accepts the token.

### No keyring

On a system with no Secret Service, or with a locked keyring, a command
that needs the token fails with exit code 2 and a message that names
`ATODE_TOKEN`. Set that variable to the token instead:

```sh
export ATODE_TOKEN="$(cat /run/secrets/atode_token)"
atode login        # checks the token and stores the server URL only
atode sync
```

When `ATODE_TOKEN` is set, every command uses it and stores no token. An
environment variable is weaker than a keyring: other processes of the same
user can read it.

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
| `atode sync` | Sends local changes and gets the changes of other devices. |
| `atode login`, `logout`, `whoami` | See [Sign in](#sign-in). |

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

`save`, `read`, `unread`, and `archive` write to the local copy first and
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

## Profiles and files

A profile is one token, one server URL, and one local copy. The Alfred
workflow uses the profile `alfred`, so it has its own token that you can
revoke by itself.

| System | Folder of a profile |
|---|---|
| macOS | `~/Library/Application Support/atode/<profile>/` |
| Linux | `$XDG_DATA_HOME/atode/<profile>/`, or `~/.local/share/atode/<profile>/` |

`ATODE_HOME` replaces the `atode` folder. The profile folder has mode
`0700` and its files mode `0600`:

| File | Holds |
|---|---|
| `atode.links.v1.json` | The local copy of your links |
| `atode.sync.v1.json` | The queue of unsent changes and the sync position |
| `atode.config.v1.json` | The server URL |
| `lock` | Empty. Two `atode` processes use it to take turns. |

These files hold your reading list in plain text. The modes keep other
users of the computer out, but not other programs that you run.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success. Also a save or a change that is queued for a later sync. |
| 1 | The command line is not valid. |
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
| `open` | `link` |
| `sync` | `sync` |
| `login`, `whoami` | `serverUrl`, `profile`, `vault` |
| `logout` | `profile`, `deleted` |
| `--version` | `version` (no `command`) |

`sync` is `null` when the profile is not signed in or nothing changed.
Otherwise it has `status` (`synced`, `waits`, `refused`, or `failed`),
`sent`, `received`, `retryAt`, and `error`.

Error codes: `usage`, `not_signed_in`, `token_refused`, `sign_in_failed`,
`vault_failed`, `server_failed`, `sync_failed`, `sync_waits`, `not_found`,
`not_unique` (with `matches`, a list of links), `open_failed`, `no_folder`,
and `internal`.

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
- `SignIn` is the seam for sign-in. `PastedTokenSignIn` is the one way
  today.
- `runAtode` runs a command line and returns the exit code.

`lib/src/sync/` is pure Dart. It moves to the shared package of
[#17](https://github.com/NakamaDevs/atode/issues/17); the files on disk
keep their format.

## Limits

- No macOS binary in a release yet, and no Windows or Intel Mac binary.
- No tags, no title edits, and no delete command.
- No search in the text of a page.
- No background sync: the CLI syncs when a command runs.
- The whole local copy is one JSON file. Search of 10,000 links is fast; a
  library of more than 100,000 links makes every command slower.
