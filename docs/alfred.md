# The Atode Alfred workflow

Save the frontmost browser tab, and find a saved link, from
[Alfred](https://www.alfredapp.com/) on a Mac.

The workflow is a thin layer on the [`atode` CLI](cli.md). It holds no
binary and no token.

## What you need

- A Mac with Alfred 5 and the Powerpack. Alfred runs workflows only with
  the Powerpack.
- The `atode` CLI, 0.4.0 or later, in `~/.local/bin`, `/opt/homebrew/bin`,
  or `/usr/local/bin`. See [Install](cli.md#install).
- An Atode account.

## Install

1. Get `Atode-<version>.alfredworkflow` from the newest `alfred-v` release
   on the [releases page](https://github.com/NakamaDevs/atode/releases).
2. Open the file. Alfred shows the workflow and its configuration.
3. Change the configuration if you want to, and select "Import".

| Field | Default | Meaning |
|---|---|---|
| Save keyword | `asave` | The keyword that saves. |
| Search keyword | `atode` | The keyword that searches. |
| Server | `https://atode.nakamadevs.com/` | The server of the sign-in. |
| Path of the atode CLI | empty | Fill it in only when the CLI is in another folder. `~/` at the start is your home folder. |

## Sign in

1. In the Atode web app, make a client, for example `Alfred on macOS`, and
   copy its token.
2. In Alfred, type `atode-login` and press Enter.
3. Paste the token in the dialog and select "Sign in". The dialog hides the
   text.

The CLI checks the token with the server and stores it in the macOS
Keychain, under the profile `alfred`. The workflow has its own token, so
you can revoke it in the web app and the terminal stays signed in.

`atode-logout` ends the sign-in of the workflow on the server and deletes
it from the Keychain. When the server does not answer, the sign-in still
works until you revoke its device in the web app.

Sign-in in the browser is not in this version of the workflow. The server
already knows the client `atode-alfred`
([client-sign-in.md](client-sign-in.md)); the workflow change is part of
[#28](https://github.com/NakamaDevs/atode/issues/28).

## Use

| Type | Result |
|---|---|
| `asave` | Saves the frontmost tab of Safari, Chrome, Arc, Brave, or Edge, with its title. |
| `asave https://example.com/page` | Saves that URL. |
| `atode` | Shows the 30 newest links. |
| `atode dart sync` | Shows the links with each word in the title or the URL. |
| Enter on a result | Opens the link in the browser. |
| Cmd+Enter on a result | Marks the link as read. |
| Alt+Enter on a result | Archives the link. |
| Cmd+C on a result | Copies the URL. |

A notification shows the result of a save: "Saved", or "Saved; will sync
later" when the server did not answer. A save works with no network. The
link goes to the server with the next sync.

The first time that you use `asave` with a browser, macOS asks if Alfred
may control that browser. Select "OK". Firefox does not give its tab to
other apps, so type or paste the URL after `asave`. A private or
incognito tab is saved like each other tab.

## How it stays current

The search reads the local copy of the `alfred` profile, so it is fast and
it works offline. After a search, the workflow starts a sync in the
background if the last one started more than 10 minutes ago. So a link
from another device can take one more search to show. A save, "read", and
"archive" sync at once.

To sync now, run this in a terminal:

```sh
atode sync --profile alfred
```

## Problems

| You see | Do this |
|---|---|
| "Install the atode CLI" | Install the CLI, or set its path in the configuration of the workflow. |
| "Update the atode CLI" | Install 0.4.0 or later. `atode --version` shows the version. |
| "Sign in to Atode" in each search | Run `atode-login`. |
| "The server refused the token." | The token is wrong or its client is revoked. Make a client and sign in again. |
| "No link to save" with a browser in front | macOS does not let Alfred control the browser. Open System Settings → Privacy & Security → Automation, and turn on the browser under Alfred. |
| "Atode cannot read its token" | Unlock the login Keychain. After a new build of the CLI, macOS can ask for your login password one time; select "Always Allow". |
| No result for a link of another device | Search again after some seconds, or run `atode sync --profile alfred`. |

Alfred's debugger (the bug icon in the workflow editor) shows what the
script prints. It never shows the token.

## What the workflow holds

| File | Purpose |
|---|---|
| `info.plist` | The keywords, the Script Filter, and the connections. |
| `atode.sh` | Finds the CLI, calls it with `--profile alfred`, and prints the text of the notification. |
| `front_tab.js` | Reads the URL and the title of the frontmost browser tab. |
| `icon.png` | The icon. |

Build the file from the repository with `mise run alfred:build`. It writes
`build/alfred/Atode-<version>.alfredworkflow`.

## Limits

- No agent ran this version in Alfred. The tests run the script of the
  workflow with the CLI, and check `info.plist` as a file. See
  `docs/specs/gh-28-alfred-workflow.md`.
- Alfred 6 is not tested.
- No Firefox tab, and no GitHub sign-in.
