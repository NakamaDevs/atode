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

```gherkin
Scenario: GH34-AC1 Check the CLI in the workspace
  Given packages/atode_cli uses dart:io
  When I run mise run verify
  Then it checks formatting, analyzes the package and runs tests only on the VM as for the server
  And only workspace packages and pins at least 7 days old are dependencies
  And lib/src/sync/ imports neither dart:io nor dart:ffi so it can move to #17
```

Proof: `verify`, and a unit test that reads the imports.

```gherkin
Scenario: GH34-AC2 Build the two Linux archives
  Given the host runs Linux x64 or macOS arm64
  When I run mise run cli:build
  Then it writes build/cli/atode-cli-<version>-linux-x64.tar.gz
  And it also writes build/cli/atode-cli-<version>-linux-arm64.tar.gz
  And each archive holds only atode and the checksums go in build/cli/SHA256SUMS
  And macOS also produces build/cli/atode-macos-arm64 for local use only
  And atode --version prints the version in packages/atode_cli/pubspec.yaml
```

Proof: script test, task output, and a
run of each Linux binary in a container.

### Sign-in and token

AC3 and AC4 waited for #27. The owner rejected WorkOS AuthKit on
2026-12-10, and [GH-53](gh-53-client-sign-in.md) replaced #27. AC3, AC4,
AC8, AC18, and AC19 got new text on 2026-12-10, with the build of GH-53:
the loopback hand-off of GH-53 and the tokens of #54. The sign-in code sits
behind one interface (see [Sign-in](#sign-in)).

```gherkin
Scenario: GH34-AC3 Sign in with a browser
  Given I have a fresh profile
  When I run atode login
  Then the CLI listens on a free port on 127.0.0.1
  And it opens the server's /oauth/authorize with client atode-cli, PKCE S256 and random state
  And the redirect is http://127.0.0.1:<port>/callback
  And it exchanges the code at /oauth/token for a device session (#54) and stores it in the vault

Scenario: GH34-AC3 Offer a manual browser link
  Given the browser cannot open or I selected --no-browser
  When I run atode login
  Then the CLI prints the address
  And --no-browser opens nothing
```

Proof: unit tests with a fake listener
(`test/sign_in/browser_sign_in_test.dart`), and the E2E of GH34-AC18.

```gherkin
Scenario: GH34-AC4 Reject a failed or mismatched authorization
  Given a callback has the correct state but a wrong iss, missing code or error parameter
  When the CLI handles the callback
  Then it stores nothing, prints the reason and exits with code 2

Scenario: GH34-AC4 Wait for a valid callback
  Given the CLI is waiting for sign-in
  When a request has a wrong or missing state or uses a path other than /callback
  Then an invalid state gets 400 and a different path gets 404
  And the CLI stores nothing and keeps waiting

Scenario: GH34-AC4 Stop a timed-out sign-in
  Given the CLI started the listener
  When 5 minutes pass without a callback
  Then the CLI stops the listener and exits with code 2
```

Proof: unit test. The wait uses a timer of 5 minutes; the test sets a short
one.

```gherkin
Scenario: GH34-AC5 Paste a token on standard input
  Given atode login --token takes no token value in its arguments
  When I paste a token on standard input
  Then the CLI checks it with one link.list call for one link
  And it stores an accepted token in the vault and the --server URL in the profile settings
  And the URL defaults to https://atode.nakamadevs.com/ and requires https except for local http
  And a rejected token stays out of storage and causes exit code 2
```

Proof: unit test.

The `account` endpoint of the server takes only the cookie of the web app,
so a token cannot read the GitHub login of its account. `login` and
`whoami` show the server URL and the profile. The token answer of GH-53
has the name of the account, and the CLI does not store it yet.

```gherkin
Scenario: GH34-AC6 Use the operating system vault
  Given a profile has a token
  When the CLI stores it
  Then macOS uses Security.framework over dart:ffi for a generic password in the login Keychain
  And the service is dev.nakamadevs.atode and the account is <profile>
  And Linux uses Secret Service through secret-tool with the token on standard input
  And process arguments, logs, errors and --json output never contain the token
```

Proof: unit tests with a fake vault and a log scan; a macOS integration test
tagged `keychain`; a Linux integration test under `dbus-run-session` with
`gnome-keyring-daemon`.

```gherkin
Scenario: GH34-AC7 Support Linux without Secret Service
  Given the machine runs Linux without Secret Service
  When I run atode login
  Then it fails with a message naming ATODE_TOKEN
  And every command reads ATODE_TOKEN when set
  And the CLI never writes the token to a file
```

Proof: unit test.

```gherkin
Scenario: GH34-AC8 Sign out after pasting a token
  Given my token belongs to a client created in the web app
  When I run atode logout
  Then the CLI deletes the vault entry and keeps the local copy
  And it explains that the token still works until I revoke the client in the web app

Scenario: GH34-AC8 End a device session
  Given the profile has a device session
  When I run atode logout
  Then the CLI posts the session to /oauth/revoke (GH53-AC28)
  And it reports that the server ended the device session
  And it deletes the vault entry and keeps the local copy
  And if the server does not answer, it deletes the entry and says the token still works
```

The server has no call for a pasted token to revoke its own client.

Proof: unit test.

### Local copy and sync

```gherkin
Scenario: GH34-AC9 Store links in a private profile directory
  Given I select a profile
  When the CLI opens its file-backed StorageArea link store
  Then macOS uses ~/Library/Application Support/atode/<profile>/
  And Linux uses $XDG_DATA_HOME/atode/<profile>/ with ~/.local/share as the default data directory
  And ATODE_HOME replaces the atode folder
  And the directory uses mode 0700 and each <key>.json file uses 0600
  And the atode.links.v1 and atode.sync.v1 keys and JSON match the extension for #17

Scenario: GH34-AC9 Preserve concurrent file updates
  Given two atode processes use the same profile
  When they read and write the same key
  Then a file lock serializes each read and write step but never spans a network call
  And a temporary file replaces the old file only after writing finishes
  And an interrupted write leaves the old file intact
```

Proof: `linkStoreContract` suite and a unit
test of the modes.

```gherkin
Scenario: GH34-AC10 Queue offline saves and changes
  Given the network is down
  When I run atode save <url>
  Then the CLI saves locally, queues the link and exits with code 0
  And it prints "Saved <ref>; will sync later" with the reason
  And offline state changes use the same queue and stored times have millisecond precision
```

Proof: unit test.

```gherkin
Scenario: GH34-AC11 Send the full queue in batches
  Given the profile has queued changes
  When any command syncs
  Then the CLI sends all link states through link.update, deletes first
  And each call has at most 100 states and 256 KiB and 120 queued saves need at most 2 update calls
  And the CLI then pulls with link.changes
```

See the [sync protocol](../sync-protocol.md).

Proof: unit test that counts calls through
`ServerpodSyncBackend`, and the local E2E.

```gherkin
Scenario: GH34-AC12 Back off on a rate limit
  Given a sync receives 429
  When the CLI retries in the same command
  Then it keeps the queue and retries at most 2 more times
  And before each retry it waits a random time from 0 to 2 s × 2^n
  And after the third 429 it stores the next try time and exits with code 3
  And it prints "Sync waits: too many requests" with the time

Scenario: GH34-AC12 Enforce the stored wait
  Given the profile has a future retry time
  When a sync starts before that time
  Then it makes no server call
  And login and whoami each permit one explicit call and login removes the wait
  And a successful sync resets the count
```

Proof: unit test with a fake backend, a fake clock, and a
seeded random source.

A local step writes the queue first and the link second. A process that
stops between the two leaves a queue entry with no link, and the next sync
drops it. When another process changes a link while a sync waits for the
server, the sync does not apply the server's older answer to that link.
`login` also removes the position of the last pull, because the token can
belong to another account on the same server. A sync that follows a save
or a change never fails the command: the local write is done.

### Commands

```gherkin
Scenario: GH34-AC13 List newest unread links
  Given the local copy has synced links
  When I run atode list --unread --limit 20
  Then it prints the 20 newest unread links as "<ref> <title> <url>", one per line
  And the ref is the first 8 hexadecimal characters of the normalized URL's SHA-256
  And control characters in titles appear as spaces

Scenario: GH34-AC13 Apply list and search limits
  Given the local copy has archived and live links
  When I run list or search
  Then without --limit I get at most 50 links and --limit 0 includes all matches
  And only --all includes archived links
```

Proof: unit test with golden output.

```gherkin
Scenario: GH34-AC14 Search the local copy
  Given the owner's Mac has 10,000 links
  When I run atode search <query>
  Then the CLI matches every word against the title and URL after case folding
  And it returns newest matches first in under 200 ms without calling the server
```

Proof: unit test for the match; the local E2E measures the compiled binary
with 10,000 synthetic links.

```gherkin
Scenario: GH34-AC15 Act on a URL or unique ref
  Given a URL or a prefix of at least 4 hexadecimal characters identifies one 8-character ref
  When I run atode open|read|unread|archive <ref-or-url>
  Then open launches open or xdg-open
  And the other commands change the state and queue the change

Scenario: GH34-AC15 Explain a missing or ambiguous ref
  Given a ref matches 0 links or more than 1 link
  When I try to act on the ref
  Then the command lists the matches and exits with code 4
```

Proof: unit test.

```gherkin
Scenario: GH34-AC16 Return machine-readable output
  Given a command supports --json
  When I run it with --json
  Then the output is one JSON document with schema atode.cli.v1
  And errors go to standard error as JSON with code and message
```

Proof: unit tests and a schema check.

```gherkin
Scenario: GH34-AC17 Report command results consistently
  Given I run any CLI command
  When the process exits
  Then the exit code matches the result
    | Result                                     | Code |
    | Success, including a queued save or change | 0    |
    | Usage error                                | 1    |
    | Sign-in error                              | 2    |
    | Network or server error                    | 3    |
    | No match or more than one match            | 4    |
    | Internal CLI error or unreadable file      | 70   |
```

Proof: unit test.

### End to end

```gherkin
Scenario: GH34-AC23 Run the compiled CLI against an isolated server
  Given the local E2E server has a new database and random token
  And the test uses a dedicated profile and neither production nor the owner's account
  When the E2E runs the compiled atode binary
  Then login --token stores the token in the operating system vault
  And save syncs 2 synthetic URLs and the server holds both
  And sync downloads another client's link and search finds it with the server stopped
  And read reaches the server and list --json returns valid atode.cli.v1
  And logout removes the vault entry
  And no output or profile file contains the token and only the atode binary reads the vault entry
```

On macOS a different program reading the vault entry triggers a login password prompt.

Proof: local E2E (`e2e/scenarios/gh34_cli_test.dart`).

```gherkin
Scenario: GH34-AC18 Complete a local passkey sign-in
  Given mise run e2e started the local stack
  And the test opened the URL printed by atode login --no-browser in Chrome
  When the test authorizes with a virtual authenticator passkey
  Then atode save and atode sync work
  And the web app shows the link and device
  And atode logout revokes the device
```

Proof: local E2E (`e2e/scenarios/gh53_sign_in_test.dart`). It runs on macOS
only, because it needs the vault of the system. The first text of this
criterion ended with the extension showing the link; the sync E2E of M5 and
M11 covers that.

```gherkin
Scenario: GH34-AC19 Confirm production sign-in
  Given the owner runs atode login in production
  When the owner signs in once with a real passkey or real GitHub
  Then atode save and atode search work and the link appears in the web app
```

Proof: manual, by the owner, with redacted terminal output. An agent cannot
do it: it needs the owner's account.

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

The owner closed #27 in favor of GH-53. The proposed #27 spike (GH27-AC2)
would have compared the WorkOS AuthKit device flow and a loopback redirect
with PKCE S256 ([RFC 8252 section 7.3](https://www.rfc-editor.org/rfc/rfc8252#section-7.3)).
The loopback proposal used `127.0.0.1` on port 0, AuthKit metadata and a
refresh token in the vault. It would have added a `SignIn` implementation
and a refresh provider while keeping the vault, store and commands.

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
