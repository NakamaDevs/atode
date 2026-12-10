# GH-34 spec: the Atode CLI in Dart

Issue: [#34](https://github.com/NakamaDevs/atode/issues/34).
Milestone: `CLI v1`. Release: `cli-v0.1.0`.

All facts were read on 2026-12-08. The owner answered the open questions
on 2026-12-09; see [Owner decisions](#owner-decisions).

Status: [`cli-v0.1.0`](https://github.com/NakamaDevs/atode/releases/tag/cli-v0.1.0)
is released (2026-12-10). It ships sign-in with a pasted token for Linux
x64 and Linux arm64. Its evidence is in `evidence/cli-v0.1.0/`. The macOS
release job is [#50](https://github.com/NakamaDevs/atode/issues/50). The
sign-in in the browser (GH34-AC3, AC4, AC18) came with
[GH-53](gh-53-client-sign-in.md), on our own server. GH34-AC19 is a manual
step of the owner. The GoodLinks import is GH-39.

## Goal

A person saves, finds, and manages links from a terminal. `atode login`
opens the browser, and the CLI gets its own per-device credentials with no
copy and paste. `atode login --token` takes a token from the web app, for a
computer with no browser.
`atode save <url>` works offline and syncs later.
`atode search` answers at once from a local copy of the library. Every
command has `--json` output for scripts. The same code runs inside the
Alfred workflow (#28), the MCP server (#29), and the desktop app (#30).

## Scope and non-goals

In scope:

- A new workspace package `packages/atode_cli`. It is a library first and a
  binary second: `lib/atode_cli.dart` exports the commands and services, and
  `bin/atode.dart` is a thin `main`.
- Commands: `login`, `logout`, `whoami`, `save`, `list`, `search`, `open`,
  `read`, `unread`, `archive`, and `sync`. `atode import goodlinks` comes
  from #39, and `atode mcp serve` from #29.
- Profiles: `--profile <name>` (default `default`) selects the token entry,
  the data folder, and the client name. Alfred uses the profile `alfred`.
- Binaries for macOS arm64, Linux x64, and Linux arm64, built with
  `dart compile exe`.

Non-goals for `cli-v0.1.0`:

- Homebrew, apt, or other package managers.
- Windows and macOS x64 (Intel) binaries.
- Tags, edits of title, and full-text search of article text. Search reads
  the URL and the title only.
- Background sync. The CLI syncs when a command runs.

## Owner decisions

The owner answered on 2026-12-09 ("all recommended", recorded on #34):

1. **Search reads a local copy** that the CLI syncs. There is no server
   search call.
2. **The macOS binary is built only in the release workflow**
   (`workflow_dispatch` on `main`): on a self-hosted Runner Fleet Mac if
   one is free, else on `macos-latest`. The repository is public, so a
   self-hosted runner never runs a pull request.
3. **The CLI is the GoodLinks import home.** [GH-39](gh-39-goodlinks-import.md)
   is its spec, and its code comes after this issue.

## Release plan

| Release | Holds | Waits for |
|---|---|---|
| `cli-v0.1.0` | Pasted-token sign-in, the vault, the local copy, sync, the commands, `--json`, and the Linux x64 and arm64 binaries. Criteria AC1, AC2, AC5 to AC17, and AC23. | Nothing |
| `cli-v0.4.1` | The macOS arm64 binary from a macOS job in the release workflow ([GH-50](gh-50-macos-cli-binary.md)). | Nothing |
| The `cli-v` release of GH-53 | Sign-in in the browser. Criteria AC3, AC4, and AC18. AC19 is manual. | Nothing |
| A later `cli-v` release | `atode import goodlinks`. | #39 |

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Package and build

**GH34-AC1.** Given the workspace, when `mise run verify` runs, then it
analyzes, formats, and tests `packages/atode_cli`, and the package depends
only on workspace packages and pinned packages at least 7 days old. The
package uses `dart:io`, so its tests run on the VM only, like the server's.
No file under `lib/src/sync/` imports `dart:io` or `dart:ffi`, so that
folder can move to the #17 package. Proof: `verify`, and a unit test that
reads the imports.

**GH34-AC2.** Given `mise run cli:build`, when it runs on Linux x64 or on
macOS arm64, then it writes `build/cli/atode-cli-<version>-linux-x64.tar.gz`,
`build/cli/atode-cli-<version>-linux-arm64.tar.gz`, and
`build/cli/SHA256SUMS`. Each archive holds one file, `atode`. On macOS it
also writes the host binary `build/cli/atode-macos-arm64`, which is not a
release asset. `atode --version` prints the version in
`packages/atode_cli/pubspec.yaml`. Proof: script test, task output, and a
run of each Linux binary in a container.

### Sign-in and token

AC3 and AC4 waited for #27. The owner rejected WorkOS AuthKit on
2026-12-10, and [GH-53](gh-53-client-sign-in.md) replaced #27. AC3, AC4,
AC8, AC18, and AC19 got new text on 2026-12-10, with the build of GH-53:
the loopback hand-off of GH-53 and the tokens of #54. The sign-in code sits
behind one interface (see [Sign-in](#sign-in)).

**GH34-AC3.** Given a fresh profile, when `atode login` runs, then the CLI
listens on `127.0.0.1` on a free port, opens `/oauth/authorize` of the
server with the client `atode-cli`, a PKCE S256 challenge, a random
`state`, and the redirect `http://127.0.0.1:<port>/callback`, exchanges the
code at `/oauth/token` for a device session (#54), and stores it in the
vault. The CLI prints the address when the browser does not open, and with
`--no-browser` it prints the address and opens nothing. Proof: unit tests
with a fake listener (`test/sign_in/browser_sign_in_test.dart`), and the
E2E of GH34-AC18.

**GH34-AC4.** Given a callback with the right `state` and a wrong `iss`, a
missing code, or an `error` parameter, then the CLI stores nothing, exits
with code 2, and prints the reason. A callback with a wrong `state` or
none gets `400`, stores nothing, and the CLI keeps waiting: any page or
program on the computer can send one. A callback on any path other than
`/callback` gets `404` and the CLI keeps waiting. After 5 minutes with no
callback, it stops the listener and exits with code 2. Proof: unit test.
The wait uses a timer of 5 minutes; the test sets a short one.

**GH34-AC5.** Given `atode login --token`, when the person pastes a token on
standard input, then the CLI checks it with one `link.list` call of one
link, as the extension does, stores it in the vault, and stores the server
URL (`--server`, default `https://atode.nakamadevs.com/`) in the profile's
settings file. The URL must be `https`, or `http` for a server on the same
computer. A token that the server refuses is not stored, and the command
exits with code 2. Command-line arguments never carry a token: `--token`
takes no value. Proof: unit test.

The `account` endpoint of the server takes only the cookie of the web app,
so a token cannot read the GitHub login of its account. `login` and
`whoami` show the server URL and the profile. The token answer of GH-53
has the name of the account, and the CLI does not store it yet.

**GH34-AC6.** Given macOS, then the vault keeps the token in the login
Keychain as a generic password (service `dev.nakamadevs.atode`, account
`<profile>`) through `Security.framework` over `dart:ffi`. Given Linux, it
keeps the token in the Secret Service through `secret-tool`, with the token
on standard input. The token never appears in a process argument, a log
line, an error message, or `--json` output. Proof: unit tests with a fake
vault and a log scan; a macOS integration test tagged `keychain`; a Linux
integration test under `dbus-run-session` with `gnome-keyring-daemon`.

**GH34-AC7.** Given Linux with no Secret Service, then `atode login` fails
with a message that names `ATODE_TOKEN`, and every command reads the token
from `ATODE_TOKEN` when it is set. The CLI never writes the token to a file.
Proof: unit test.

**GH34-AC8.** Given `atode logout`, then the CLI deletes the vault entry and
keeps the local copy. A pasted token belongs to a client that the person
made in the web app, and the server has no call that lets a token revoke
its own client, so the command says that the token still works until the
person revokes it in the web app. A device session is different: `logout`
posts it to `/oauth/revoke` (GH53-AC28), the server ends the device, and
the command says so. When the server does not answer, the CLI still
deletes the entry and says that the token still works. Proof: unit test.

### Local copy and sync

**GH34-AC9.** Given a profile, then the CLI keeps its links in a
`StorageArea` link store over a file-backed `StorageArea` in
`~/Library/Application Support/atode/<profile>/` (macOS) or
`$XDG_DATA_HOME/atode/<profile>/` (Linux, default `~/.local/share`).
`ATODE_HOME` replaces the `atode` folder. The folder has mode `0700` and
the files `0600`. Each storage key is one file, `<key>.json`. A file lock
in the folder makes two `atode` processes take turns for each step that
reads and then writes, and no step holds the lock during a network call. A write goes to a temporary file first and then replaces
the old file, so a stopped write leaves the old file. The store uses the
storage keys and JSON of the extension (`atode.links.v1`, `atode.sync.v1`),
so the #17 package can read it. Proof: `linkStoreContract` suite and a unit
test of the modes.

**GH34-AC10.** Given no network, when `atode save <url>` runs, then the link
is in the local store, marked to push, and the command exits with code 0
and prints `Saved <ref>; will sync later` with the reason. A change of
state with no network is queued the same way. The times that the CLI
stores have milliseconds, as the times of the other clients. Proof: unit
test.

**GH34-AC11.** Given queued changes, when any command syncs, then the CLI
sends all of them as link states through `link.update`, in calls of at most
100 states and 256 KiB, deletes first, and then pulls with `link.changes`
([sync protocol](../sync-protocol.md)). 120 queued saves make at most 2
`update` calls. Proof: unit test that counts calls through
`ServerpodSyncBackend`, and the local E2E.

**GH34-AC12.** Given a `429`, then the CLI keeps the queue and tries again
in the same command at most 2 more times. Before each try it waits a random
time from 0 to `2 s × 2^n` (the backoff of the sync protocol). After the
third `429` it stores the time of the next try, exits with code 3, and
prints "Sync waits: too many requests" with that time. A sync that starts
before that time makes no call to the server. A good sync resets the
count. `login` and `whoami` are the exception: each is one call that a
person asks for, and `login` removes the wait, because new credentials
can end it. Proof: unit test with a fake backend, a fake clock, and a
seeded random source.

A local step writes the queue first and the link second. A process that
stops between the two leaves a queue entry with no link, and the next sync
drops it. When another process changes a link while a sync waits for the
server, the sync does not apply the server's older answer to that link.
`login` also removes the position of the last pull, because the token can
belong to another account on the same server. A sync that follows a save
or a change never fails the command: the local write is done.

### Commands

**GH34-AC13.** Given synced links, when `atode list --unread --limit 20`
runs, then it prints the 20 newest unread links, one a line, as
`<ref>  <title>  <url>`. `<ref>` is the first 8 hexadecimal characters of
the SHA-256 of the normalized URL. With no `--limit`, `list` and `search`
print at most 50 links, and `--limit 0` prints all. Archived links show
only with `--all`. A control character in a title prints as a space, so a
page title cannot send escape codes to the terminal. Proof: unit test with
golden output.

**GH34-AC14.** Given `atode search <query>`, then the CLI matches every word
of the query, case-folded, against the title and the URL in the local copy,
newest first, and answers in under 200 ms for 10,000 links on the owner's
Mac. It makes no call to the server. Proof: unit test for the match; the
local E2E measures the compiled binary with 10,000 synthetic links.

**GH34-AC15.** Given `atode open|read|unread|archive <ref-or-url>`, then the
command finds the one matching link, opens it with `open` or `xdg-open`, or
changes its state and queues the change. A ref is 4 or more hexadecimal
characters, the start of a link's 8-character ref. A ref that matches 0 or
more than 1 link exits with code 4 and lists the matches. Proof: unit test.

**GH34-AC16.** Given `--json` on any command, then the output is one JSON
document with a `schema` field (`atode.cli.v1`), and errors go to standard
error as JSON with `code` and `message`. Proof: unit tests and a schema
check.

**GH34-AC17.** Given any command, then the exit codes are 0 success, 1 usage
error, 2 sign-in error, 3 network or server error, and 4 not found or not
unique. Code 70 is an error in the CLI itself or a local file that it
cannot read. A save or a change that is queued for a later sync is a
success. Proof: unit test.

### End to end

**GH34-AC23.** Given the local server of the E2E harness with a new
database and a random token, when the E2E test runs the compiled `atode`
binary, then: `login --token` stores the token in the operating system's
vault under a profile made for the run; `save` stores 2 synthetic URLs and
syncs; the server holds both; a link that another client saved comes down
with `sync`; `search` finds it in the local copy with the server stopped;
`read` changes a link and the server gets the change; `list --json` is
valid `atode.cli.v1`; and `logout` removes the vault entry. No output and
no file in the profile folder holds the token. Only the `atode` binary
reads the vault entry; on macOS another program that reads it makes the
system ask for the login password. The test never uses production or the
owner's account. Proof: local E2E
(`e2e/scenarios/gh34_cli_test.dart`).

**GH34-AC18.** Given the local stack (`mise run e2e`), when the E2E test
runs `atode login --no-browser` against the local server, opens the printed
address in Chrome, and allows with a passkey of the virtual authenticator,
then `atode save` and `atode sync` work, the web app shows the link and the
device, and `atode logout` revokes the device. Proof: local E2E
(`e2e/scenarios/gh53_sign_in_test.dart`). It runs on macOS only, because it
needs the vault of the system. The first text of this criterion ended with
the extension showing the link; the sync E2E of M5 and M11 covers that.

**GH34-AC19.** Given production, when the owner runs `atode login` once and
signs in with a real passkey or the real GitHub, then `atode save` and
`atode search` work, and the link shows in the web app. Proof: manual, by
the owner, with redacted terminal output. An agent cannot do it: it needs
the owner's account.

### GoodLinks import

[GH-39](gh-39-goodlinks-import.md) holds the criteria of
`atode import goodlinks`. The earlier GH34-AC20 to AC22 are withdrawn.

## End outputs

- `packages/atode_cli/` with `CHANGELOG.md` and a `cli` entry in
  `releases.toml` (tag prefix `cli-v`, watching the package and the
  workspace packages in its `dependencies`).
- Release `cli-v0.1.0` from the #15 workflow, with assets
  `atode-cli-0.1.0-linux-x64.tar.gz`, `atode-cli-0.1.0-linux-arm64.tar.gz`,
  and `SHA256SUMS`. `atode-cli-<version>-macos-arm64.tar.gz` comes with the
  macOS job, in a later release.
- `docs/cli.md`: install, sign-in, commands, exit codes, and the JSON schema.
- `evidence/cli-v0.1.0/`: the E2E output, the benchmark of AC14, and the
  runs of the Linux binaries in containers.

## Validation plan

Tests that fail first, in this order:

1. Unit: argument parsing, exit codes, output format, ref matching, search
   match (AC13 to AC17).
2. Unit: the vault with a fake command runner, and pasted-token sign-in
   (AC5 to AC8), and the loopback listener (AC3, AC4).
3. Contract: the `linkStoreContract` suite on the file store (AC9).
4. Unit, through `ServerpodSyncBackend` and a counting endpoint: batch sync
   and backoff (AC10 to AC12).
5. Local E2E with the compiled binary and the real server: AC23.

What CI cannot prove: the macOS Keychain test needs a logged-in macOS
session, so it runs on the owner's Mac with the `keychain` tag. The real
GitHub sign-in (AC19) is manual. The Linux arm64 binary is cross-compiled
and runs only in a Linux arm64 container (OrbStack) on the owner's Mac.

## Design notes

### Package layout

```text
packages/atode_cli/
  bin/atode.dart            main: parse, run, exit code
  lib/atode_cli.dart        public API for Alfred, MCP, desktop
  lib/src/cli/              the argument parser, the commands, the output
  lib/src/atode_service.dart   save, list, search, setState, sync
  lib/src/sign_in/          SignIn, PastedTokenSignIn, BrowserSignIn (GH-53)
  lib/src/vault/            TokenVault, MacKeychainVault, SecretToolVault, EnvVault
  lib/src/store/file_storage_area.dart
  lib/src/sync/             pure Dart: StorageArea, the link store, the queue,
                            and the sync run. It moves to the #17 package.
  lib/src/import/goodlinks/ (#39)
```

`packages/atode_cli` is the second member of `packages/` that may use
`dart:io`, after the server. It stays under `packages/` because the Alfred
workflow and the desktop app, which are apps, depend on it.

`AtodeService` is the shared surface. The commands, the Alfred script
filter, and the MCP tools call it, and none of them talks to
`atode_client` directly. `TokenVault` is an interface, so the desktop app
gives a `flutter_secure_storage` vault and reuses the rest.

### Shared code with the other clients

| Need | Comes from |
|---|---|
| Link model, URL normalization | `atode_core` |
| Store and sync loop, settings interface | the #17 package |
| Server calls | `atode_client` |
| Batch push | #38 (`atode_client` gets the new call) |
| Loopback sign-in, vault, file store, service | `atode_cli` (this issue) |

The mobile spec (V2-AC6) also needs a file-backed `StorageArea`. Whichever
issue lands first puts it in the #17 package, and the other reuses it.

#17 has not landed, and the extension's store and sync loop are in
`apps/chrome_extension`, which a package cannot import. So `lib/src/sync/`
holds the CLI's own copy of the small parts (the `StorageArea` interface,
the link store, the queue with its JSON) and a sync run with no timers,
because a CLI process ends after each command. It keeps the extension's
storage keys and JSON. When #17 lands, the CLI drops this folder and uses
the package, with no change to the files on disk.

### Sign-in

`cli-v0.1.0` signs in with a token that the person makes in the web app
(Clients, "New client") and pastes. `SignIn` is the seam: it returns the
credentials for a server URL, and `PastedTokenSignIn` is its one
implementation today. The commands and `AtodeService` see only
`TokenVault`.

Note of 2026-12-10: this paragraph is out of date. See
[GH-53](gh-53-client-sign-in.md) and
[client-sign-in.md](../client-sign-in.md). The CLI is a public client with
PKCE S256 and a loopback redirect, against our own server
(`BrowserSignIn`). The device flow is not built.

#27 moved client sign-in to WorkOS AuthKit. The CLI flow is then a public
client with PKCE S256 and a loopback redirect
([RFC 8252 section 7.3](https://www.rfc-editor.org/rfc/rfc8252#section-7.3)):
it binds `127.0.0.1` on port 0, reads the endpoints from the AuthKit
metadata, and stores a refresh token in the vault. AuthKit also has a
device flow for command-line clients. The #27 spike (GH27-AC2) decides
between them. That work adds a `SignIn` implementation and an auth provider
that refreshes; the vault, the store, and the commands stay.

### Token storage

- macOS: `SecItemAdd`, `SecItemUpdate`, `SecItemCopyMatching`, and
  `SecItemDelete` from `Security.framework` over `dart:ffi`. We do not call
  `/usr/bin/security add-generic-password -w <token>`, because that puts
  the token in the process arguments, which `ps` shows. The binary is not
  signed with a Developer ID, so macOS can ask for the login password when
  a new build of `atode` reads an entry that an older build wrote.
- Linux: `secret-tool store --label=Atode service dev.nakamadevs.atode
  account <profile>` reads the secret from standard input
  ([secret-tool(1)](https://manpages.debian.org/testing/libsecret-tools/secret-tool.1.en.html)).
  The package `libsecret-tools` is a documented requirement.
- The server stores only a hash of the token (M8). The CLI keeps only the
  token, never the GitHub token.

### Sync

Writes go to the local queue first. A command that changes data then
syncs: it sends the queued links, changes, and deletes as link states
through `link.update`, applies the merged states that come back, and pulls
with `link.changes` from the stored cursor
([sync protocol](../sync-protocol.md), M11). `atode list`, `search`, and
`open` read the local copy and make no call. `atode sync` runs a sync
without a change. A long push uses the `CallPacer` of `atode_client`. The
rate limits of M9 apply per token.

The 2-second wait of the protocol (GH38-AC10) joins saves that come close
together in a long-lived client. A CLI process holds one change and then
ends, so it syncs at once.

### GoodLinks import

See [GH-39](gh-39-goodlinks-import.md).

## Dependencies and order

1. #38 (batch calls and backoff) is on main. `cli-v0.1.0` builds on it.
2. #17 (shared store) comes later. Another agent builds it; the CLI then
   swaps `lib/src/sync/` for the package.
3. #53 (sign-in on our own server; it replaced #27) and #54 gave AC3, AC4,
   and AC18. AC19 is the owner's manual step.
4. #39 for the GoodLinks import.

#28, #29, and #30 depend on this issue.

## Risks

- The Secret Service is often missing on servers and minimal desktops. AC7
  gives `ATODE_TOKEN` as the way out. An environment variable is weaker than
  a keyring, and `docs/cli.md` says so.
- An unsigned macOS binary downloaded in a browser gets the quarantine flag,
  and Gatekeeper blocks it. Until the owner gives a Developer ID (see #30's
  question), `docs/cli.md` documents `xattr -d com.apple.quarantine`.
- The release workflow runs on `ubuntu-latest`. Dart cross-compiles only to
  Linux targets
  ([dart compile: cross-compilation](https://dart.dev/tools/dart-compile#cross-compilation-exe)),
  so the macOS binary needs a macOS runner (owner decision 2). Until that
  job exists, a person on macOS builds the CLI with `mise run cli:build`.
- The local copy holds the full reading history in plain files. The modes
  of AC9 protect it from other users, not from the same user.

## Open questions for the owner

None. The three questions of 2026-12-08 are answered; see
[Owner decisions](#owner-decisions).
