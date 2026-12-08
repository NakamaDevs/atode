# GH-28 spec: the Atode Alfred workflow

Issue: [#28](https://github.com/NakamaDevs/atode/issues/28).
Milestone: `Alfred workflow v1`. Release: `alfred-workflow-v0.1.0`.

All facts were read on 2026-12-08.

## Goal

On a Mac with Alfred, a person saves the frontmost browser tab or a typed
URL with one keyword, and finds and opens a saved link with another, with no
extension or web app open. Sign-in is GitHub in the browser, once. Saves
work offline and sync like every other client.

## Scope and non-goals

In scope:

- An Alfred 5 workflow in `apps/alfred_workflow/`: `info.plist`, an icon,
  a small JavaScript for Automation (JXA) script that reads the frontmost
  browser tab, and the `atode` binary from #34.
- Keywords (each one can be changed in the workflow's configuration):
  - `asave [url]`: save the typed URL, or the frontmost tab when no URL is
    given.
  - `atode <query>`: a Script Filter that searches saved links. Enter opens
    the link, Cmd+Enter marks it read, Alt+Enter archives it.
  - `atode-login` and `atode-logout`.
- Browsers for the frontmost tab: Safari, Google Chrome, Arc, Brave, and
  Microsoft Edge.

Non-goals:

- Firefox frontmost tab. Firefox has no AppleScript access to the tab URL.
  The person types or pastes the URL.
- The GoodLinks import. It runs for many minutes and belongs in the CLI
  (#34).
- macOS x64 (Intel) and Alfred 4.

## Research

- Workflows are a Powerpack feature: "Workflows are part of the Powerpack
  features available in Alfred"
  ([Alfred: workflows](https://www.alfredapp.com/help/workflows/)).
- A Script Filter runs a script and reads a JSON object with an `items`
  list. Each item has `title`, `subtitle`, `arg`, `uid`, `valid`, and
  optional `quicklookurl` and `mods`. With a `uid`, Alfred learns and
  reorders results. "To show results in the order you return them from your
  script, exclude the uid or use `skipknowledge: true`"
  ([Script Filter JSON format](https://www.alfredapp.com/help/workflows/inputs/script-filter/json/)).
- A `.alfredworkflow` file is a zip of the workflow folder. Alfred imports
  it when the person opens it.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

**GH28-AC1.** Given `mise run alfred:build`, then it writes
`build/alfred/Atode-<version>.alfredworkflow`, a zip that holds
`info.plist`, `icon.png`, `front_tab.js`, and the `atode` macOS arm64
binary from #34, and `plutil -lint info.plist` passes. The version in
`info.plist` equals the version in `apps/alfred_workflow/version.txt`.
Proof: script test.

**GH28-AC2.** Given the workflow, then every script action calls the binary
with `--profile alfred`, so the workflow has its own client
(`Alfred on macOS`), its own Keychain entry, and its own local copy, apart
from the CLI's `default` profile. Proof: script test that reads
`info.plist`.

**GH28-AC3.** Given `atode alfred search <query>` (a hidden subcommand in
#34), then it prints Script Filter JSON: one item for each match (at most
30), with the title, the URL as the subtitle, the URL as `arg` and
`quicklookurl`, `skipknowledge: true`, and `mods` for `cmd` (mark read) and
`alt` (archive). No match gives one item "No links match" with
`valid: false`. Proof: unit test with golden JSON.

**GH28-AC4.** Given the `alfred` profile has no token, then the search and
the save give one item "Sign in to Atode", and Enter on it runs
`atode-login`. Proof: unit test.

**GH28-AC5.** Given 10,000 links in the local copy, then `atode alfred
search` returns in under 150 ms on the owner's Mac, measured from process
start. It reads the local copy and does not sync. Proof: benchmark test.

**GH28-AC6.** Given the search was last synced more than 10 minutes ago,
then the search starts one sync in the background after it prints, so the
next search has fresh links. Two searches never run two syncs at the same
time (a lock file in the profile folder). Proof: unit test with a fake
clock.

**GH28-AC7.** Given Safari, Chrome, Arc, Brave, or Edge is the frontmost
app, when `front_tab.js` runs, then it prints the tab URL and title as JSON.
Given another app, it prints `{}`. Proof: manual on the owner's Mac, with
screenshots; the JSON parsing is a unit test.

**GH28-AC8.** Given `asave` with no argument, then the workflow saves the
frontmost tab through `atode save --profile alfred --json`, and shows a
notification "Saved" or "Saved; will sync later". Given `asave <url>`, it
saves that URL. Given no URL, it shows "No link to save". Proof: unit test
of the binary output; manual check of the notification.

**GH28-AC9.** Given `atode-login`, then the browser opens for the #27
loopback flow, and the workflow shows "Signed in as <login>" after it
succeeds. Proof: integration test of the binary (#34 GH34-AC3); manual
check in Alfred.

**GH28-AC10.** Given the local stack, when the E2E test runs the same
commands that the workflow runs (`atode alfred search`, `atode save
--profile alfred`) against the stub GitHub, then the extension shows the
saved link. Proof: local E2E.

**GH28-AC11.** Given production, when the owner imports the release file
into Alfred, signs in with the real GitHub, saves a tab, and searches for
it, then the link shows in the extension and the web app. Proof: manual,
with screenshots in `evidence/alfred-workflow-v0.1.0/`.

**GH28-AC12.** Given the workflow, then no token is in `info.plist`, in the
workflow configuration, in Alfred's debugger output, or in a notification.
Proof: script test that builds, signs in on the local stack, and scans the
workflow folder and the captured output.

## End outputs

- `apps/alfred_workflow/` with `CHANGELOG.md`, and an `alfred-workflow`
  entry in `releases.toml` (tag prefix `alfred-workflow-v`, watching the
  folder and `packages/atode_cli` with its dependencies).
- Release `alfred-workflow-v0.1.0` from the #15 workflow, with
  `Atode-0.1.0.alfredworkflow` and its SHA-256.
- `docs/alfred.md`: install, the Gatekeeper step, keywords, and sign-in.
- `evidence/alfred-workflow-v0.1.0/`: E2E output, the benchmark, and
  screenshots of save, search, and sign-in.

## Validation plan

1. Unit tests fail first for the Script Filter JSON, the signed-out item,
   and the sync lock (AC3, AC4, AC6), in `packages/atode_cli`.
2. Script tests fail first for the build and the `info.plist` checks (AC1,
   AC2, AC12).
3. Local E2E: AC10.
4. Manual on the owner's Mac: AC7, AC8, AC9, AC11, with screenshots.

Not automatic: Alfred's UI. No supported tool drives Alfred, so the agent
tests the binary and the plist, and the owner or an agent with screen
access runs the UI once for each release.

## Design notes

- All logic is in Dart, in `atode_cli` (#34). The workflow adds only
  `front_tab.js` (about 40 lines of JXA) and `info.plist`. No Python, no
  shell logic beyond one `exec` line for each action.
- The workflow is a folder in the repository, and the build zips it. The
  `info.plist` is kept as XML so a diff is readable.
- The binary's path is `./atode` inside the workflow folder. Alfred runs
  scripts with the workflow folder as the working folder.
- Writes go through the #38 batch call when the binary syncs. One save is
  one item in one call.
- Tokens: the Keychain entry of the `alfred` profile (GH34-AC6). The server
  stores only the hash (M8). The M9 limits apply to the token.

## Dependencies and order

1. #34 (the binary, the `alfred` profile, and the hidden `alfred search`
   subcommand).
2. #27 for sign-in. Paste (`atode login --token --profile alfred` in a
   terminal) works before #27.
3. #15 for the release.

## Risks

- **Gatekeeper.** Alfred imports a downloaded workflow, and the `atode`
  binary in it may carry the quarantine flag. macOS can then refuse to run
  an unsigned binary. A signed and notarized binary fixes it, which needs
  the owner's Apple Developer account (#30's question). Until then,
  `docs/alfred.md` gives the `xattr` step. This is not verified yet; the
  first manual run (AC11) checks it.
- Browsers change their scripting support. Arc and Brave follow the Chrome
  dictionary today. AC7 is a manual check for each release.
- Alfred needs the Powerpack. The owner must confirm that the Mac has it.

## Open questions for the owner

1. **Keywords.** (a) `asave` and `atode`. (b) `as` and `af`. (c) Your
   choice. **Recommendation: (a),** easy to remember and unlikely to clash.
   Each one can be changed in Alfred.
2. **One token for CLI and Alfred, or one each?**
   (a) One each (`alfred` profile), shown as two clients in the web app.
   (b) Share the CLI's `default` profile.
   **Recommendation: (a).** Revoking one does not break the other, and the
   web app shows where each save came from.
3. **Powerpack.** Does the owner's Mac have Alfred 5 with the Powerpack? The
   manual checks need it. **Recommendation:** confirm before the first
   release.
