# GH-30 spec: the Atode desktop app for macOS and Linux

Issue: [#30](https://github.com/NakamaDevs/atode/issues/30).
Milestone: `Desktop app v1`. Release: `desktop-v0.1.0`.

All facts were read on 2026-12-08. The owner answered the open questions
on 2026-12-09 ("all recommended"): macOS and Linux only, `.deb` plus
`.tar.gz`, and the MCP switch on by default. Apple signing is still an
owner step, so the first builds are unsigned.

Build order (2026-12-10): Flutter 3.50.2 leaves the 7-day quarantine at
2026-12-11 23:43 UTC (the arm64 macOS archive is from 2026-12-04 23:43
UTC). Flutter 3.50.1 has Dart 3.14.0, and the workspace packages need Dart
`^3.14.1`, so no older Flutter can use them. So the parts that need no
Flutter come first: the MCP switch in `atode mcp serve` (GH30-AC14). The
Flutter app starts after the quarantine ends.

Update 2026-12-12: the quarantine ended (the Linux x64 archive is from
2026-12-05 00:07 UTC). The MCP switch shipped in `cli-v0.4.0` and the
`mcp` release of the same day. Since the first draft, main changed the
sign-in: clients now use the browser hand-off of #53 and the device
sessions of #54, and the server already knows the client `atode-desktop`.
The criteria below follow that. The decisions of this update:

- The app keeps its credentials with the vaults of `atode_cli`
  (`MacKeychainVault` and `SecretToolVault`), not with
  `flutter_secure_storage`. They are tested, they never put a token in a
  process argument, and they need no plugin. On macOS,
  `flutter_secure_storage` uses the data protection keychain, which needs a
  `keychain-access-groups` entitlement and a signed app, and v0.1.0 is
  unsigned. So the app has no plugin and no Pigeon code.
- The app is the profile `desktop` of `atode_cli`, in the same data folder
  as the CLI profiles. It writes the switch into the settings of the
  profile `mcp`.

## Goal

A person on macOS or Linux reads and manages saved links in a desktop
window, offline too, and saves a link from the clipboard or a typed URL.
Sign-in is GitHub in the browser. The app also offers the local MCP server
(#29) to assistants on the same machine, with a switch to turn it off.

## Scope and non-goals

In scope:

- A Flutter desktop app in `apps/desktop/`, outside the pub workspace, as
  the mobile spec does for `apps/mobile` (same reason: CI and `verify` have
  no Flutter).
- Screens: sign-in, the link list (unread, read, archived) with search,
  link details, save (clipboard or typed URL), and settings (account,
  server URL, MCP switch, sign out).
- Offline reading and sync through the #17 store and the #38 batch call.
- The `atode` binary from #34 inside the app, for the MCP server.

Non-goals for `desktop-v0.1.0`:

- Windows (open question 1).
- A menu bar or tray icon, global shortcuts, and start at login.
- Article text and a reader view.
- The GoodLinks import (later, with the #34 library).

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Toolchain

**GH30-AC1.** Given `apps/desktop`, when the desktop setup task runs, then
Flutter 3.50.2 installs from the pinned archive with its SHA-256 checked,
the same pin as `apps/mobile`. Proof: task output.

**GH30-AC2.** Given a machine without Flutter, when `mise run verify` runs
at the root, then it passes and does not resolve, analyze, or format
`apps/desktop`. Proof: `verify` with Flutter removed from `PATH`.

**GH30-AC3.** Given `apps/desktop`, when the desktop check task runs, then
`flutter analyze --fatal-infos`, the format check, and `flutter test` pass.
v0.1.0 has no Pigeon code (see the update above). Proof: task output.

### Sign-in and token

**GH30-AC4.** Given a fresh install, when the person clicks "Sign in",
then the app runs the #53 browser hand-off with `BrowserSignIn` of
`atode_cli`, as client `atode-desktop` with the label `Desktop on macOS`
or `Desktop on Linux` and the installation ID of the profile, and shows
the list. "Use a token instead" is a secondary option that takes a token
from the web app (`PastedTokenSignIn`). Proof: widget test with a fake
sign-in; integration test against the local stack with a token.

**GH30-AC5.** Given a sign-in, then the app keeps the device session
(#54) in the vault of `atode_cli` for the profile `desktop`: the login
Keychain on macOS, and the Secret Service through `secret-tool` on Linux.
The token is never in the links file, the settings, a log, or the
screen. Proof: unit test with a fake vault that reads every file of the
profile; manual check with Keychain Access.

**GH30-AC6.** Given Linux with no Secret Service, then sign-in shows the
`VaultException` message, which names the Secret Service, and the app
keeps no token. Proof: widget test with a vault that throws.

### Links

**GH30-AC7.** Given the links file in the app support folder, when the
`linkStoreContract` suite runs against the file `StorageArea`, then it
passes. Proof: test (the same store as GH34-AC9 and V2-AC6).

**GH30-AC8.** Given no network, when the person saves a URL, then it shows
in the list at once, marked "not synced", and it syncs when the network
returns. Proof: widget test with a fake backend.

**GH30-AC9.** Given the clipboard holds a URL, when the person opens the save
screen, then the URL field is filled in. Text with no `http` or `https`
URL leaves it empty. Proof: widget test.

**GH30-AC10.** Given synced links, when the person types in the search
field, then the list shows the matches of GH34-AC14. Read, unread, and
archive work from the list and the details, and each change syncs (M11).
Proof: widget tests.

**GH30-AC11.** Given the app is open, then it syncs at start, when the
window gets focus, after each change (with a 2 s debounce), and every 5
minutes. Each sync sends all queued changes in batches (#38). Proof: unit
test with a fake clock and a call count.

### Local MCP server

**GH30-AC12.** Given the macOS app bundle, then it holds the `atode` binary
at `Contents/Resources/bin/atode`. Given the Linux bundle, then it holds it
at `bin/atode` beside the app binary. Proof: build script test.

**GH30-AC13.** Given the settings screen, then it shows the MCP switch (on by
default, see open question 3), the exact client set-up line (for example
`claude mcp add atode -- "/Applications/Atode.app/Contents/Resources/bin/atode" mcp serve`)
with a copy button, and the sign-in state of the `mcp` profile with a
button that runs its sign-in. Proof: widget test.

**GH30-AC14.** Given the switch is off, then the app writes
`mcp_enabled: false` to the `mcp` profile settings, and `atode mcp serve`
refuses to start (GH29-AC9). Proof: integration test that runs the bundled
binary.

The parts of AC14 that need no Flutter, with unit tests in
`packages/atode_cli`:

- **GH30-AC14a.** The switch is the field `mcp_enabled` in the profile
  settings (`atode.config.v1` in the profile's links file). A missing field
  means on. `ProfileSettings.setMcpEnabled` writes it, and a later sign-in
  that writes the server URL keeps it. The other way round, a change of
  the switch keeps the server URL.
- **GH30-AC14b.** Given `mcp_enabled: false` in the profile that `atode mcp
  serve` uses, when it starts, then it exits with code 1 before it opens
  the protocol, and standard error says that the Atode desktop app turned
  the MCP server off. `--json` gives the error code
  `mcp_off`. With the field missing or `true`, the server starts as
  before (GH29-AC7).

### End to end

**GH30-AC15.** Given the local server of the E2E harness, when the macOS
integration test signs in with a token of that server ("Use a token
instead"), saves a URL, and syncs, then the server has the link, and the
bundled `atode mcp serve` of the `mcp` profile finds it with `search_links`
after its own sign-in. With the switch off, the bundled binary exits with
`mcp_off`. Proof: `mise run desktop:e2e` on macOS, local E2E. The browser
sign-in is not automated: the #53 checks cover the hand-off, and AC4 the
call from the app.

**GH30-AC16.** Given Linux x64, then the release job runs the widget tests
on Linux, builds the bundle, and starts the built app under `xvfb-run` with
`--self-check`: it opens its window, reads its profile, runs the bundled
`atode --version`, and exits with 0. Proof: release job output. The full
integration test on Linux with a Secret Service is not in v0.1.0.

**GH30-AC17.** Given production, when the owner installs the release on
macOS, signs in with the real GitHub, saves a link, and adds the MCP server
to Claude Code, then the link shows in the extension and Claude Code finds
it. Proof: manual, with screenshots.

### Packaging

**GH30-AC18.** Given `mise run desktop:package` on macOS, then it writes
`Atode-<version>-macos-arm64.dmg`. With the owner's signing secrets, the
app and the bundled binary are signed with a Developer ID, with the
hardened runtime, notarized, and stapled, and `spctl -a -vv` accepts the
app. Without them, the build is unsigned and the release notes say so.
Proof: task output and `spctl` output.

**GH30-AC19.** Given `mise run desktop:package` on Linux, then it writes
`atode-desktop_<version>_amd64.deb` and
`atode-desktop-<version>-linux-x64.tar.gz`. The `.deb` depends on GTK 3,
`libegl1`, `libgles2`, and `libsecret-tools`, installs the bundle in `/opt/atode-desktop`, and adds
a `.desktop` file. A fresh Ubuntu 24.04 container installs the `.deb` with
`apt` and passes the `--self-check` of AC16. Proof: package test and an
install test in a container.

## End outputs

- `apps/desktop/` with `CHANGELOG.md`, and a `desktop` entry in
  `releases.toml` (tag prefix `desktop-v`, watching the folder and the
  packages it uses).
- Release `desktop-v0.1.0` from the #15 workflow, with the `.dmg`, the
  Linux package, and `SHA256SUMS`.
- `docs/desktop.md`: install on macOS and Linux, the Linux requirements
  (GTK 3, a Secret Service), sign-in, and the MCP set-up.
- `evidence/desktop-v0.1.0/`: integration test output for macOS and Linux,
  screenshots, and `spctl` output if signed.

## Validation plan

1. Widget and unit tests fail first for each screen and for the sync timer
   (AC4 to AC11, AC13).
2. The store contract on the file `StorageArea` (AC7).
3. Build script tests for the bundle layout and the package (AC12, AC18,
   AC19).
4. Integration tests on macOS and in a Linux container (AC15, AC16).
5. Manual production run (AC17).

Not automatic: the real GitHub sign-in, the Keychain prompt on first use,
Gatekeeper on a downloaded build, and the visual check of each screen
(screenshots go in the evidence).

## Design notes

### Layout and shared code

```text
apps/desktop/
  mise.toml      Flutter 3.50.2 pin (same as apps/mobile)
  pubspec.yaml   path deps on packages/*, own pubspec.lock
  pigeons/       only if a platform call is needed (see below)
  lib/
  macos/  linux/
  integration_test/
```

| Need | Comes from |
|---|---|
| Store, sync, settings interface | #17 package |
| File `StorageArea` | #17 package (GH34-AC9, V2-AC6) |
| Loopback sign-in, `AtodeService`, search | `atode_cli` (#34) |
| Token vault | `MacKeychainVault` and `SecretToolVault` of `atode_cli` |
| MCP server | the `atode` binary from #34 and #29 |

### Platform calls and Pigeon

The issue asks for Pigeon "like the mobile app". The v1 screens need no
platform code of our own: the `atode_cli` vaults cover the token, the
`atode_cli` code opens the browser, and Flutter's `Clipboard` reads the
clipboard. So v1 adds Pigeon only if a criterion needs a platform call
that no pinned plugin covers. Any such call uses Pigeon 30.0.4 in
platform-channel mode, as the mobile spec decided. No hand-written
`MethodChannel`.

### Token storage

- macOS: `MacKeychainVault` calls `Security.framework` over `dart:ffi` and
  uses the login Keychain, which needs no entitlement. The app is not
  sandboxed in v1. A Developer ID build does not need the App Sandbox,
  only the hardened runtime for notarization. macOS ties an entry to the
  program that wrote it, so a new unsigned build can ask for the login
  password one time.
- Linux: `SecretToolVault` gives the token to `secret-tool` on standard
  input, so `libsecret-tools` is a package dependency.
- The app and the MCP server use different profiles and tokens. The app's
  token is in the app's Keychain entry. The `atode` binary reads the `mcp`
  profile entry (GH34-AC6). This avoids a Keychain prompt when one program
  reads another's item.

### The MCP server

A stdio MCP server is started by the MCP client, not by the app. So "the
app runs the MCP server" means: the app ships the binary, shows the set-up
line, signs in the `mcp` profile, and owns the switch. The server sees
the switch through the `mcp` profile settings file.

### Security

- Tokens are stored hashed on the server (M8), never logged, and never in
  the links file.
- The links file and the profile folders have modes `0700` and `0600`
  (GH34-AC9).
- The M9 limits apply to each token. Batching (#38) keeps a first sync to a
  few calls.

## Dependencies and order

1. #17 (store), #38 (batch call), and #34 (`atode_cli`).
2. #27 for GitHub sign-in. Paste works before it.
3. #29 for the MCP part (AC12 to AC14). The app can ship without it if #29
   is late, with the switch hidden.
4. #15 for the release. Signing needs the owner's secrets.
5. The mobile app's Flutter pin and Pigeon choice. If the mobile spec
   changes the pin, this app follows.

## Risks

- Flutter 3.50.2 leaves the 7-day quarantine on 2026-12-11. No desktop
  issue pins it before that date.
- Linux desktops differ. A Secret Service is missing on some window
  managers, and GTK 3 must be installed. AC6 and `docs/desktop.md` cover
  this. Flatpak and Snap would add sandbox rules for the Secret Service and
  for running the bundled binary.
- macOS builds need a macOS runner. The release workflow runs on
  `ubuntu-latest` today (see GH34 open question 2).
- Signing needs the owner's Apple Developer Program membership, a Developer
  ID Application certificate, and notarization credentials as GitHub
  secrets. Until then, every macOS build (desktop, CLI, Alfred binary) is
  unsigned, and Gatekeeper blocks a downloaded copy.

## Open questions for the owner

1. **Windows?** (a) macOS and Linux only for v1. (b) Add Windows now.
   **Recommendation: (a).** Windows needs Credential Manager tests, an
   installer, and its own signing. Track it as `Desktop app v2`.
2. **Linux package format.** (a) `.deb` plus a `.tar.gz` bundle. (b)
   AppImage. (c) Flatpak. (d) More than one.
   **Recommendation: (a).** A `.deb` declares GTK 3 and libsecret as
   dependencies, installs with one command on Ubuntu and Debian, and has no
   sandbox rules. The tarball covers other distributions. AppImage and
   Flatpak can come later.
3. **Apple signing and the MCP default.** Signing needs your Apple
   Developer account: a Developer ID Application certificate and a
   notarization key (App Store Connect API key) stored as GitHub secrets.
   (a) Set them up now, and sign the desktop app, the CLI, and the Alfred
   binary. (b) Ship unsigned builds first, with the `xattr` step in the
   docs.
   **Recommendation: (a),** because Gatekeeper blocks every downloaded
   unsigned build. Also confirm the MCP switch: on by default (recommended,
   the client must still be set up by hand), or off.
