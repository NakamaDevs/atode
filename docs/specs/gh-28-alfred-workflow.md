# GH-28 spec: the Atode Alfred workflow

Issue: [#28](https://github.com/NakamaDevs/atode/issues/28).
Milestone: `Alfred workflow v1`. Release: `alfred-v0.1.0`, with
`cli-v0.4.0` for the commands that the workflow calls.

The research facts were read on 2026-12-08. The build is of 2026-12-10.

Status: [`alfred-v0.1.0`](https://github.com/NakamaDevs/atode/releases/tag/alfred-v0.1.0)
and [`cli-v0.4.0`](https://github.com/NakamaDevs/atode/releases/tag/cli-v0.4.0)
are released (2026-12-10). Built and tested without Alfred. No agent ran the workflow in
Alfred: that is an owner step (see [Owner steps](#owner-steps)). So
GH28-AC7, GH28-AC11, and the Alfred side of GH28-AC8 and GH28-AC9 are not
checked.

## Goal

On a Mac with Alfred, a person saves the frontmost browser tab or a typed
URL with one keyword, and finds and opens a saved link with another, with no
extension or web app open. Saves work offline and sync like every other
client.

## Scope and non-goals

In scope:

- An Alfred 5 workflow in `apps/alfred_workflow/`: `info.plist`, one shell
  script (`atode.sh`), and a small JavaScript for Automation (JXA) script
  that reads the frontmost browser tab. The build adds the icon.
- The workflow calls the `atode` CLI that the person installed (0.4.0 or
  later). It holds no binary.
- Keywords:
  - `asave [url]`: save the typed URL, or the frontmost tab when no URL is
    given.
  - `atode [words]`: a Script Filter that searches saved links. With no
    words it shows the newest links. Enter opens the link, Cmd+Enter marks
    it read, Alt+Enter archives it.
  - `atode-login` and `atode-logout`.
  The first two can be changed in the configuration of the workflow.
- Browsers for the frontmost tab: Safari, Google Chrome, Arc, Brave, and
  Microsoft Edge.

Non-goals:

- GitHub sign-in in the browser. It waits for #27. Until then the sign-in
  is a pasted token.
- Firefox frontmost tab. Firefox has no AppleScript access to the tab URL.
  The person types or pastes the URL.
- The GoodLinks import. It is `atode import goodlinks` in the CLI (#39).
- Alfred 4.

## Owner decisions

The owner answered on 2026-12-09: "all recommended".

1. The keywords are `asave` and `atode`.
2. The CLI and Alfred have one token each. The workflow uses the profile
   `alfred`.
3. Whether the owner's Mac has Alfred with the Powerpack is a fact, not a
   choice. It is still open. See [Open question](#open-question-for-the-owner).

## What the build changed

- **The workflow holds no `atode` binary.** The first spec put the macOS
  binary in the workflow file. The release workflow has no macOS runner
  (#50), so it cannot build that binary. An unsigned binary in a downloaded
  file also meets Gatekeeper. The workflow now finds the installed CLI:
  the path in its configuration, then `~/.local/bin/atode`,
  `/opt/homebrew/bin/atode`, and `/usr/local/bin/atode`. So the workflow
  file is a zip of four text and image files, and the Gatekeeper risk is
  gone.
- **Sign-in is a pasted token.** #27 is open. `atode-login` shows a macOS
  dialog with hidden text. The script gives the token to
  `atode login --token` on standard input, and the CLI stores it in the
  Keychain.
- **One shell script, `atode.sh`.** It finds the CLI, adds the profile,
  asks for the token, and prints the text of the notification. The search,
  the save, the tab JSON, and the sync rule stay in Dart.
- **The commands are `atode alfred search`, `atode alfred save`, and
  `atode alfred sync`,** in `cli-v0.4.0`.
- **The background sync is one detached process.** The first release run
  found that under dash, the `/bin/sh` of Linux, the sync held the output
  of the script open, and the caller waited. The script now starts the CLI
  directly in a background subshell, and the test runs under `sh`, `bash`,
  and `dash`. macOS has bash as `/bin/sh`, and Alfred runs the script with
  `/bin/bash`.
- **The release name is `alfred-v0.1.0`,** the component `alfred` in
  `releases.toml`. The version is in `apps/alfred_workflow/workflow.json`,
  because the release script reads JSON, and in `info.plist`.
- **The search limit is 200 ms, not 150 ms.** One search reads the whole
  local copy. With 10,000 links the median through `atode.sh` was 144 ms
  on the owner's Mac while other work ran, which is too near 150 ms for a
  test. 200 ms is the limit of GH34-AC14.
- **The background sync has no lock file of its own.** `atode alfred sync`
  reads and writes the start time in one step under the lock of the
  profile (#34), before it syncs. A second search in the next 10 minutes
  starts no sync.

## Research

- Workflows are a Powerpack feature: "Workflows are part of the Powerpack
  features available in Alfred"
  ([Alfred: workflows](https://www.alfredapp.com/help/workflows/)).
- A Script Filter runs a script and reads a JSON object with an `items`
  list. Each item has `title`, `subtitle`, `arg`, `uid`, `valid`, and
  optional `quicklookurl`, `variables`, and `mods`. With a `uid`, Alfred
  learns and reorders results. "To show results in the order you return
  them from your script, exclude the uid or use `skipknowledge: true`"
  ([Script Filter JSON format](https://www.alfredapp.com/help/workflows/inputs/script-filter/json/)).
- A `.alfredworkflow` file is a zip of the workflow folder. Alfred imports
  it when the person opens it.
- Not confirmed in Alfred: the keys of `info.plist` come from the builder's
  knowledge of Alfred 5 workflows, not from a file that Alfred wrote. The
  first import (GH28-AC11) is the check. The Mac has `Alfred 5.app` and
  `Alfred 6.app` in `/Applications`; the builder read no Alfred setting.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

**GH28-AC1.** Given `mise run alfred:build`, then it writes
`build/alfred/Atode-<version>.alfredworkflow` and `build/alfred/SHA256SUMS`.
The file is a zip that holds only `info.plist`, `atode.sh` (which can be
run), `front_tab.js`, and `icon.png`. `plutil -lint info.plist` passes. The
version in `info.plist` equals the version in
`apps/alfred_workflow/workflow.json`. Two builds give the same bytes.
Proof: script test.

**GH28-AC2.** Given the workflow, then every script object is one call of
`./atode.sh`, and every call of the CLI has `--profile alfred`. So the
workflow has its own client, its own Keychain entry, and its own local
copy, apart from the `default` profile of the terminal. Proof: script test
that reads `info.plist` and runs `atode.sh` with a fake CLI.

**GH28-AC3.** Given `atode alfred search [words]`, then it prints Script
Filter JSON: one item for each match (at most 30, newest first), with the
title, the URL as the subtitle, the URL as `arg` and `quicklookurl`,
`skipknowledge: true`, the variable `action: open`, and `mods` for `cmd`
(`action: read`) and `alt` (`action: archive`). No match gives one item
"No links match" with `valid: false`. The words are never read as options
or as shell text. In `info.plist`, Enter, Cmd+Enter, and Alt+Enter on a
result each reach `./atode.sh act`. Proof: unit test with golden JSON;
script test.

**GH28-AC4.** Given the `alfred` profile has no token, then the search
gives one item "Sign in to Atode", and Enter on it runs the sign-in. A save
with no token keeps the link in the local copy, and its text names
`atode-login`. Proof: unit test.

**GH28-AC5.** Given 10,000 links in the local copy, then the search through
`atode.sh` returns in under 200 ms on the owner's Mac, measured from
process start. It reads the local copy and makes no call to the server.
Proof: local E2E (the median of 7 runs); unit test for "no call".

**GH28-AC6.** Given the last `atode alfred sync` started more than 10
minutes ago, then the search starts one sync in the background after it
prints, and does not wait for it. Given a start less than 10 minutes ago,
also one that failed, then it starts none. Proof: unit test with a fake
clock; script test that the search does not wait.

**GH28-AC7.** Given Safari, Chrome, Arc, Brave, or Edge is the frontmost
app, when `front_tab.js` runs, then it prints the tab URL and title as
JSON. Given another app, it prints `{}`. Proof: manual on the owner's Mac;
the script compiles in a test, and the JSON parsing is a unit test.

**GH28-AC8.** Given `asave` with no argument, then the workflow saves the
frontmost tab with its title, and shows a notification "Saved" or "Saved;
will sync later". Given `asave <url>`, it saves that URL and does not read
the browser. Given no URL, it shows "No link to save". Given a URL that is
not http or https, it says so. Proof: unit test of the text; script test;
manual check of the notification.

**GH28-AC9.** Given `atode-login`, then a dialog with hidden text asks for
the token of a client. The script gives the token to
`atode login --token --server <server>` on standard input, and shows
"Signed in to Atode" or the message of the CLI. Cancel calls no CLI.
Proof: script test with a fake dialog; local E2E; manual check in Alfred.

**GH28-AC10.** Given the local server, when the E2E test runs `atode.sh`
from the unpacked workflow file with the compiled binary, then a save
reaches the server, a link of another client shows in the search after the
background sync, and "read" and "archive" reach the server. Proof: local
E2E.

**GH28-AC11.** Given production, when the owner imports the release file
into Alfred, signs in, saves a tab, and searches for it, then the link
shows in the extension and the web app. Proof: manual, with screenshots.
Not done.

**GH28-AC12.** Given the workflow, then no token is in `info.plist`, in
the configuration of the workflow, in an argument of a process, in the
output of the script (which Alfred's debugger shows), or in a
notification. Proof: script test with a fake CLI that records arguments
and standard input; local E2E that scans the output and the files.

## End outputs

- `apps/alfred_workflow/` with `CHANGELOG.md`, and an `alfred` entry in
  `releases.toml` (tag prefix `alfred-v`).
- `scripts/alfred_build.py` and the task `mise run alfred:build`.
- Release `alfred-v0.1.0` from the #15 workflow, with
  `Atode-0.1.0.alfredworkflow` and `SHA256SUMS`.
- Release `cli-v0.4.0` with `atode alfred`.
- `docs/alfred.md`: install, keywords, sign-in, and problems.
- `evidence/alfred-v0.1.0/` and `evidence/cli-v0.4.0/`: test and E2E
  output. No screenshots: no agent ran Alfred.

## Validation plan

1. Unit tests in `packages/atode_cli` for the Script Filter JSON, the
   signed-out item, the save texts, and the sync rule (AC3, AC4, AC6, AC8).
   They failed first.
2. Script tests for the build, `info.plist`, and `atode.sh` with a fake CLI
   and a fake `osascript` (AC1, AC2, AC9, AC12). They were written after
   the script, in the same step.
3. Local E2E: AC5, AC10, AC12.
4. Manual on the owner's Mac: AC7, AC8, AC9, AC11.

Not automatic: Alfred's UI. No supported tool drives Alfred, and the
builder must not install a workflow in the owner's Alfred.

## Owner steps

1. Install the CLI, 0.4.0 or later (a release has no macOS binary, #50):

   ```sh
   mise run cli:build
   install -m 755 build/cli/atode-macos-arm64 ~/.local/bin/atode
   atode --version
   ```

2. Get `Atode-0.1.0.alfredworkflow` from the release `alfred-v0.1.0` and
   open it. Alfred shows the import window with the configuration. Select
   "Import".
3. In the web app, make a client with the name `Alfred on macOS` and copy
   its token.
4. In Alfred, type `atode-login`, press Enter, and paste the token.
5. With a browser tab in front, type `asave` and press Enter. macOS asks
   one time if Alfred may control that browser. Select "OK".
6. Type `atode` and some words of the title.

Tell the builder what fails. Probable places: the import of `info.plist`,
`{var:...}` in the two keywords, and Cmd+Enter or Alt+Enter on a result.

## Design notes

- The workflow is a folder in the repository, and the build zips it. The
  `info.plist` is XML with sorted keys, so a diff is readable.
- Alfred runs scripts with the workflow folder as the working folder, so
  each script object is `./atode.sh <action> "$1"`. The words come as an
  argument, never inside the script text.
- A result carries the variable `action`. The one action object runs
  `./atode.sh act "$1"`, which reads `action` from its environment. The
  text that the script prints is the notification. An opened link prints
  nothing, so it shows no notification.
- Tokens: the Keychain entry of the `alfred` profile (GH34-AC6). The server
  stores only the hash (M8). The M9 limits apply to the token.
- The dialog gets the server URL as an argument of its AppleScript, not as
  a part of the script text.

## Dependencies and order

1. #34 (the CLI and its profiles): done.
2. #27 for GitHub sign-in: open. The workflow does not wait for it.
3. #15 for the release: done.
4. #50 for a macOS binary in the CLI release: open. Until then the person
   builds the CLI.

## Risks

- **`info.plist` was never loaded by Alfred.** A wrong key can stop the
  import or one object. The owner's first import shows it.
- **Alfred 6.** The Mac has it. The workflow follows the Alfred 5 format.
  The builder knows no fact about Alfred 6.
- **Automation permission.** macOS asks for each browser. If the person
  says no, `asave` with no URL shows "No link to save". System Settings →
  Privacy & Security → Automation changes it.
- **The frontmost app.** `front_tab.js` reads the frontmost app from
  `NSWorkspace`. If Alfred itself is the frontmost app at that moment, the
  script prints `{}`. Not checked.
- **The sign-in dialog.** A background process shows it. It can open
  behind other windows. The script asks it to come to the front; not
  checked in Alfred.
- Browsers change their scripting support. Arc and Brave follow the Chrome
  dictionary today. AC7 is a manual check for each release.
- Alfred needs the Powerpack.

## Open question for the owner

**Powerpack.** Does the owner's Mac have Alfred with the Powerpack? A
workflow does not run without it. The builder did not check.
