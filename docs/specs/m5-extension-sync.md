# M5 spec: extension sync

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Plan:
[M5](../plans/2026-12-07-chrome-extension.md#m5-extension-sync-release-v020).
Release: `chrome-extension-v0.2.0`.

M5 connects the M3 extension to the M4 server. The user enters a server URL
and the API token on an options page. The worker then pushes the links saved
in this browser and pulls the links that other clients saved. Local saves keep
working with no server, no network, or a wrong token.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. The local E2E (`mise run e2e`) runs against a real
Serverpod server and Postgres in Docker. The agent-desktop v1.3.1 acceptance
proves the real options page on macOS. Neither runs in `verify` or CI.

## One library per Chrome profile

The extension keeps one local library and at most one active Atode session
per Chrome profile ([#57](https://github.com/NakamaDevs/atode/issues/57)).
Each installation is for one Atode account. The extension does not keep
separate libraries for different accounts in the same profile.

"Sign out" and "Turn off sync" clear the sync settings and sync state.
The extension keeps your local links. You can save more links while
signed out. When you reconnect, the extension queues all local links for
upload (M5-AC4 and M5-AC5). If you reconnect with another account, the
extension sends those links to that account.

## What syncs

M4 has `save` and `list` only. So M5 syncs new links in both directions, and
nothing else. A change to read state, archive state, tags, or a delete stays
in this browser. A link deleted here comes back only if the sync cursor is
reset (see M5-AC4). Syncing changes and deletes needs server endpoints, and
it is [#7](https://github.com/NakamaDevs/atode/issues/7).

> Since M11 ([#7](https://github.com/NakamaDevs/atode/issues/7)), changes and
> deletes sync too. See [M11](m11-sync-changes.md).

The extension uses `ServerpodSyncBackend` and `ApiTokenAuth` from
`atode_client` as they are. The Serverpod web client sends requests with
`fetch` (`package:http` 1.6.0), which a service worker has.

## Settings

```gherkin
Scenario: M5-AC1 Store valid sync settings in this Chrome profile
  Given an absolute http or https URL with a host and no user info, query or fragment
  And a token of at least 32 characters (M4-AC13)
  When the extension stores the settings
  Then chrome.storage.local holds both values under one key, atode.settings.v1
  And the stored URL ends with "/" for the Serverpod client
  And chrome.storage.sync holds neither value

Scenario: M5-AC1 Reject invalid settings
  Given the URL or token fails validation
  When the extension tries to store the settings
  Then it throws FormatException
  And it stores nothing

Scenario: M5-AC1 Ignore unreadable settings
  Given the stored settings are unreadable
  When the extension loads them
  Then it behaves as if there were no settings
```

Proof: unit test.

```gherkin
Scenario: M5-AC2 Check the connection after saving
  Given the options page has a password field for the token
  When I enter a valid URL and token and click Save
  Then the page sends both values to the worker
  And the worker stores them as in M5-AC1 and makes one list call
  And the page shows the message for the result
    | Result               | Message                       |
    | Success              | Connected.                    |
    | Authentication error | The server refused the token. |
    | Other error          | Could not reach the server.   |

Scenario: M5-AC2 Explain invalid input
  Given I entered an invalid URL or token on the options page
  When I click Save
  Then the page shows the reason
  And the worker stores nothing

Scenario: M5-AC2 Turn off sync
  Given I have saved sync settings
  When I click "Turn off sync"
  Then the worker removes the settings
  And the page shows "Sync is off."
```

Proof: unit test of the options controller, and E2E.

## The sync run

The worker owns the sync, as it owns every write. Sync state lives under
`atode.sync.v1`: the server URL that the state belongs to, the pull cursor,
the keys of links still to push, and the result of the last run.

```gherkin
Scenario: M5-AC3 Send pending links before pulling new ones in M5
  Given the extension has settings and a server
  When a sync runs
  Then the worker pushes pending links first
  And it calls pullAll from the stored cursor and saves each new link locally
  And a matching normalized URL leaves the local link unchanged (M2-AC2)
  And the worker stores the new cursor
```

Proof: unit test with a fake backend. Replaced by
[M11-AC16 and M11-AC17](m11-sync-changes.md): the worker now sends and
pulls link states, and a pulled state replaces a local link with no unsent
change.

```gherkin
Scenario: M5-AC4 Track local links until the push succeeds
  Given a link is new to this library
  When a local save creates a link
  Then the worker queues the link key for upload
  And a successful push removes the keys it sent
  And the worker drops keys for links deleted before the push without sending them

Scenario: M5-AC4 Reset the queue on first setup or a server change
  Given the sync state has no server URL or has a different one
  When I save a new server URL
  Then the worker queues every local link and resets the cursor
  And a run for the previous server cannot write to the new server's state
  And links that the previous run pulls after the change join the queue
```

Proof: unit test. Since M11, the reset pushes link states and keeps unsent
changes and deletes ([M11-AC18](m11-sync-changes.md)).

```gherkin
Scenario: M5-AC5 Skip sync with no settings
  Given this Chrome profile has no sync settings
  When a sync starts
  Then the worker opens no backend and stores no result
  And the popup shows "Sync is off." (M5-AC7)

Scenario: M5-AC5 Reconnect the one local library
  Given I signed out or turned off sync in this Chrome profile
  And the extension cleared the settings and sync state but kept my links
  When I save another link offline and reconnect to the same server
  Then the extension queues all local links again (M5-AC4)
  And even if I use another account, the extension sends those links to that account

Scenario: M5-AC5 Retry a failed sync without losing a local save
  Given the server is down or the token is wrong
  When I save a link
  Then I get the local save result
  And the worker keeps the queue and cursor and records the error in the last sync result
  And the next sync tries again

Scenario: M5-AC5 Recover after a database reset
  Given the server rejects the stored cursor after a reset (M4-AC11)
  When the worker retries the pull
  Then it pulls everything again
```

Unit tests cover these cases. The E2E test stops and restarts the server.

```gherkin
Scenario: M5-AC6 Trigger sync from the extension
  Given sync is on
  When one of these events occurs
    | Event                            |
    | A save creates a link            |
    | Opening the popup sends sync     |
    | The options page stores settings |
    | The worker starts                |
  Then the worker schedules a sync

Scenario: M5-AC6 Combine requests during a sync
  Given one sync is running
  When one or more requests arrive during that run
  Then no other sync runs at the same time
  And exactly one more sync starts when the first run ends
```

Proof: unit test of the single run, and E2E for the save, popup, and
settings triggers. No test covers the sync at worker start.

Since #38 a save waits 2 s for more saves, at most 10 s, before its sync
starts (GH38-AC10). The popup, the settings, and the worker start still sync
at once.

```gherkin
Scenario: M5-AC7 Show sync status in the popup
  Given the extension has a local library
  When I open the popup
  Then the status line shows the message for the current state
    | State                | Message                |
    | Sync is off          | Sync is off.           |
    | First run incomplete | Not synced yet.        |
    | Last run succeeded   | Synced at HH:MM.       |
    | Last run failed      | Sync failed: <reason>. |
  And with sync off I see a "Set up sync" link to the options page

Scenario: M5-AC7 List links from the popup sync
  Given the popup started a sync
  When the worker pulls links
  Then the popup list includes those links
```

Proof: unit test of the popup controller, and E2E.

Since #38 the status line can also show "Sync waits: too many requests.
Next try at HH:MM." after a `429` (GH38-AC7).

## Build and manifest

```gherkin
Scenario: M5-AC8 Package the M5 options page
  Given the extension source for M5
  When I build the extension
  Then the manifest declares version 0.2.0 and options_ui opens options.html in a tab
  And the permissions are storage, contextMenus and activeTab, with no host permissions
  And the new page passes the M3-AC11 build checks
  And the archive is build/atode-chrome-extension-0.2.0.zip
```

M5 replaces the M3-AC11 and M3-AC12 version and zip name with 0.2.0.
Since #38 the permissions also include `alarms` (GH38-AC8, M3-AC11).
Serverpod sends `Access-Control-Allow-Origin: *` and allows the
`Authorization` header. The worker needs no host permission.

Proof: `extension_build.py` tests, and E2E.

## End to end

```gherkin
Scenario: M5-AC9 Sync both ways and recover from an outage
  Given a fresh Chrome profile has the built extension
  And a real Serverpod server uses Postgres in Docker
  And each run gets its own database and random token
  When the E2E test configures sync on the options page
  Then a link saved in the extension reaches the server's list
  And a link saved by another client appears when I open the popup
  And a save with the server stopped succeeds locally
  And the next sync pushes that link after the server restarts
```

Proof: E2E.

```gherkin
Scenario: M5-AC10 Connect and save from the macOS toolbar
  Given the acceptance script runs on macOS with agent-desktop v1.3.1
  When it opens Options from the toolbar button menu, enters the URL and token and clicks Save
  Then the options page shows "Connected."

Scenario: M5-AC10 Sync a page saved from the toolbar
  Given the macOS acceptance script connected the extension to the server
  When it saves a page with the toolbar button
  Then the popup shows "Saved." and "Synced at …"
  And the link reaches the server
```

Proof: `mise run acceptance:desktop:sync`
(`scripts/acceptance_desktop_sync.py`), its step log, snapshots, and
screenshots. The toolbar clicks and the right-click are physical; the Options
menu item and Save use the accessibility press, as in M3-AC14.

```gherkin
Scenario: M5-AC11 Verify the extension tests
  Given the extension Dart tests are available
  When I run mise run verify
  Then the extension tests pass
```

Proof: the verify output.

## Security notes

The token is stored in plain text in the Chrome profile, in
`chrome.storage.local`. Any code that runs as the extension can read it; web
pages cannot. The extension sends it only to the configured server, and
never writes it to the console or to the sync status. Use `https` for any
server that is not on this computer, because the token travels as a bearer
token.

## Out of scope

Syncing changes and deletes, conflicts, sync on a timer (`chrome.alarms`),
more than one user, and deploying the server. Each gets its own issue.
