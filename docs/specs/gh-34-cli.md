# GH-34 spec: the Atode CLI in Dart

Issue: [#34](https://github.com/NakamaDevs/atode/issues/34).
Milestone: `CLI v1`. Release: `cli-v0.1.0`.

All facts were read on 2026-12-08.

## Goal

A person saves, finds, and manages links from a terminal. `atode login`
opens GitHub in the browser and the CLI gets its own per-device token with
no copy and paste. `atode save <url>` works offline and syncs later.
`atode search` answers at once from a local copy of the library. Every
command has `--json` output for scripts. The same code runs inside the
Alfred workflow (#28), the MCP server (#29), and the desktop app (#30).

## Scope and non-goals

In scope:

- A new workspace package `packages/atode_cli`. It is a library first and a
  binary second: `lib/atode_cli.dart` exports the commands and services, and
  `bin/atode.dart` is a thin `main`.
- Commands: `login`, `logout`, `whoami`, `save`, `list`, `search`, `open`,
  `read`, `unread`, `archive`, `sync`, and `import` (only if #32 picks the
  CLI, see [GoodLinks import](#goodlinks-import)). `atode mcp serve` comes
  from #29.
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

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Package and build

**GH34-AC1.** Given the workspace, when `mise run verify` runs, then it
analyzes, formats, and tests `packages/atode_cli`, and the package depends
only on workspace packages and pinned packages at least 7 days old. Proof:
`verify`.

**GH34-AC2.** Given `mise run cli:build`, when it runs on macOS arm64, then
it writes `build/cli/atode-macos-arm64`, `build/cli/atode-linux-x64`, and
`build/cli/atode-linux-arm64`, and `atode --version` on the host binary
prints the version in `packages/atode_cli/pubspec.yaml`. Proof: script test
and task output.

### Sign-in and token

**GH34-AC3.** Given a fresh profile, when `atode login` runs, then the CLI
listens on `127.0.0.1` on a free port, opens the #27 authorization URL with
a PKCE S256 challenge, a random `state`, and the redirect
`http://127.0.0.1:<port>/callback`, exchanges the one-time code for a token,
and stores the token in the vault. Proof: integration test against the local
server with the stub GitHub (`e2e/lib/stub_github.dart`).

**GH34-AC4.** Given a callback with a wrong `state`, a missing code, or an
`error` parameter, then the CLI stores nothing, exits with code 2, and
prints the reason. A callback on any path other than `/callback` gets `404`
and the CLI keeps waiting. After 5 minutes with no callback, it stops the
listener and exits with code 2. Proof: unit test with a fake clock.

**GH34-AC5.** Given `atode login --token`, when the person pastes a token on
standard input, then the CLI checks it with `account.me` and stores it.
Command-line arguments never carry a token. Proof: unit test.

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

**GH34-AC8.** Given `atode logout`, then the CLI revokes its own client on
the server and deletes the vault entry. If the server is not reachable, it
deletes the vault entry and says that the server client is still active.
Proof: integration test.

### Local copy and sync

**GH34-AC9.** Given a profile, then the CLI keeps its links in the shared
store from #17 over a file-backed `StorageArea` in
`~/Library/Application Support/atode/<profile>/` (macOS) or
`$XDG_DATA_HOME/atode/<profile>/` (Linux). The folder has mode `0700` and
the files `0600`. Proof: `linkStoreContract` suite and a unit test of the
modes.

**GH34-AC10.** Given no network, when `atode save <url>` runs, then the link
is in the local store, marked to push, and the command exits with code 0
and prints "Saved; will sync later". Proof: unit test.

**GH34-AC11.** Given queued changes, when any command syncs, then the CLI
sends all of them in batches through the #38 batch call (at most the server
maximum in each call), and then pulls changes. 120 queued saves make at
most 2 POSTs when the maximum is 100. Proof: integration test that counts
calls.

**GH34-AC12.** Given a `429` with no `Retry-After`, then the CLI retries with
exponential backoff and jitter (1 s base, 3 tries), keeps the queue on
failure, and exits with code 3. Proof: unit test with a fake backend.

### Commands

**GH34-AC13.** Given synced links, when `atode list --unread --limit 20`
runs, then it prints the 20 newest unread links, one a line, as
`<ref>  <title>  <url>`. `<ref>` is the first 8 hexadecimal characters of
the SHA-256 of the normalized URL. Proof: unit test with golden output.

**GH34-AC14.** Given `atode search <query>`, then the CLI matches every word
of the query, case-folded, against the title and the URL in the local copy,
newest first, and answers in under 200 ms for 10,000 links on the owner's
Mac. Proof: unit test for the match; benchmark test for the time.

**GH34-AC15.** Given `atode open|read|unread|archive <ref-or-url>`, then the
command finds the one matching link, opens it with `open` or `xdg-open`, or
changes its state and queues the change. A ref that matches 0 or more than 1
link exits with code 4 and lists the matches. Proof: unit test.

**GH34-AC16.** Given `--json` on any command, then the output is one JSON
document with a `schema` field (`atode.cli.v1`), and errors go to standard
error as JSON with `code` and `message`. Proof: unit tests and a schema
check.

**GH34-AC17.** Given any command, then the exit codes are 0 success, 1 usage
error, 2 sign-in error, 3 network or server error, and 4 not found or not
unique. Proof: unit test.

### End to end

**GH34-AC18.** Given the local stack (`mise run e2e`), when the E2E test runs
`atode login` against the stub GitHub, saves a URL, searches for it, and
then opens the extension, then the extension shows the link. Proof: local
E2E.

**GH34-AC19.** Given production, when the owner runs `atode login` with the
real GitHub once, then `atode save` and `atode search` work, and the link
shows in the web app. Proof: manual, with redacted terminal output in
`evidence/cli-v0.1.0/`.

### GoodLinks import

These apply only if #32's research picks the CLI as the import path.

**GH34-AC20.** Given the GoodLinks CLI, when `atode import goodlinks` runs,
then it calls only the read-only commands that #32 lists (`link search`,
`link list`, `link id`, `link content`, `tag`, `highlight search`) and never
`add`, `edit`, `delete`, or `highlight edit`. Proof: unit test with a fake
`goodlinks` that fails on any other command.

**GH34-AC21.** Given an import, then it sends links through the #38 batch
call, writes a checkpoint after each accepted batch, and on a second run
skips what the checkpoint and the server already hold. `--dry-run` counts
and maps without a write. Proof: integration test that fails the third batch
and then resumes, with no duplicates.

**GH34-AC22.** Given an import, then no export file and no article text stay
on disk after it ends, and the checkpoint holds only GoodLinks IDs and
counts. Proof: unit test of the files left in a temporary folder.

## End outputs

- `packages/atode_cli/` with `CHANGELOG.md` and a `cli` entry in
  `releases.toml` (tag prefix `cli-v`, watching the package and the
  workspace packages in its `dependencies`).
- Release `cli-v0.1.0` from the #15 workflow, with assets
  `atode-cli-0.1.0-macos-arm64.tar.gz`, `atode-cli-0.1.0-linux-x64.tar.gz`,
  `atode-cli-0.1.0-linux-arm64.tar.gz`, and `SHA256SUMS`.
- `docs/cli.md`: install, sign-in, commands, exit codes, and the JSON schema.
- `evidence/cli-v0.1.0/`: E2E output, the call count of AC11, the benchmark
  of AC14, and the redacted manual production run.

## Validation plan

Tests that fail first, in this order:

1. Unit: argument parsing, exit codes, output format, ref matching, search
   match (AC13 to AC17).
2. Unit: the loopback listener with a fake browser and a fake clock (AC3,
   AC4), and the vault with a fake back end (AC5 to AC7).
3. Contract: the `linkStoreContract` suite on the file store (AC9).
4. Integration against the local server: login, batch sync with a call
   count, backoff, logout (AC3, AC8, AC11, AC12).
5. Local E2E: AC18, with the extension harness.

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
  lib/src/commands/         one file a command (package:args CommandRunner)
  lib/src/atode_service.dart   save, list, search, setState, sync
  lib/src/sign_in/loopback_sign_in.dart
  lib/src/vault/            TokenVault, MacKeychainVault, SecretToolVault, EnvVault
  lib/src/store/file_storage_area.dart
  lib/src/import/goodlinks/ (only if #32 picks the CLI)
```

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

### Sign-in

The flow is #27's generic public-client flow: authorization code with PKCE
S256 and a short-lived one-time code, with a loopback redirect
([RFC 8252 section 7.3](https://www.rfc-editor.org/rfc/rfc8252#section-7.3)).
RFC 8252 says the authorization server "MUST allow any port to be specified
at the time of the request for loopback IP redirect URIs", so the CLI binds
port 0 and uses the port it gets. It binds `127.0.0.1`, not `localhost`
(section 8.3). The CLI asks for the client name `CLI on macOS` or
`CLI on Linux`, or `Alfred on macOS` for the `alfred` profile. #27 owns the
endpoints, the redirect allowlist, and the token minting. This spec owns
only the client side.

### Token storage

- macOS: `SecItemAdd` and `SecItemCopyMatching` from `Security.framework`
  over `dart:ffi`. We do not call `/usr/bin/security add-generic-password
  -w <token>`, because that puts the token in the process arguments, which
  `ps` shows.
- Linux: `secret-tool store --label=Atode service dev.nakamadevs.atode
  account <profile>` reads the secret from standard input
  ([secret-tool(1)](https://manpages.debian.org/testing/libsecret-tools/secret-tool.1.en.html)).
  The package `libsecret-tools` is a documented requirement.
- The server stores only a hash of the token (M8). The CLI keeps only the
  token, never the GitHub token.

### Sync

Writes go to the local queue first. A command that changes data then calls
`sync`: one batch push through #38, then a pull of changes (M11). Until #38
lands, the existing `link.save(List<LinkData>)` and
`link.update(List<LinkStateData>)` calls already take lists, so the batch
shape of AC11 holds with two calls. The rate limits of M9 apply per token.

### GoodLinks import

#32 decides the source. The owner's pointer in #32 favors the official
`goodlinks` CLI, which needs GoodLinks running with API access on. The CLI
is the right home for the importer:

- It runs on the Mac where GoodLinks runs, and it can call a local binary.
- A long import needs a terminal, progress output, and resume. Alfred is a
  bad fit for a run of many minutes.
- The desktop app can call the same `import` library later with a progress
  screen.

The importer maps fields as #32 says, sends batches through #38, and keeps a
checkpoint file in the profile folder.

## Dependencies and order

1. #17 (shared store) and #38 (batch call). AC9 to AC12 need them. The
   commands can start on the existing list-based calls.
2. #27 (server sign-in flow). AC3, AC4, AC8, AC18, and AC19 need it. AC5
   (paste) does not.
3. #15 (release workflow) for the release.
4. #32 (research) for AC20 to AC22. The release can ship without `import`.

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
  so the macOS binary needs a macOS runner or the owner's Mac.
- The local copy holds the full reading history in plain files. The modes
  of AC9 protect it from other users, not from the same user.

## Open questions for the owner

1. **Search: local copy or a server search endpoint?**
   (a) Local copy, synced by the CLI (fast, works offline, Alfred needs it).
   (b) A new server `link.search` call (no local file, needs network).
   **Recommendation: (a).** A server search can come later for very large
   libraries.
2. **Where does the macOS binary get built?**
   (a) A `macos-latest` job in the release workflow (GitHub bills macOS
   minutes at a higher rate). (b) The owner's Mac builds it and the workflow
   attaches it. (c) A self-hosted macOS runner from Runner Fleet.
   **Recommendation: (c)** if a runner is free, else (a).
3. **Import home.** Confirm the CLI as the GoodLinks import home, pending
   #32. **Recommendation: yes**, with the desktop app reusing the library
   later.
