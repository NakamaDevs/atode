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

**M5-AC1.** Given a server URL and a token, when the extension stores them,
then `chrome.storage.local` holds them under one key, `atode.settings.v1`,
never in `chrome.storage.sync`. The URL must be absolute `http` or `https`
with a host and no user info, query, or fragment. The stored URL ends with `/`, which the
Serverpod client needs. The token must have at least 32 characters, like the
server's own rule (M4-AC13). Invalid input throws `FormatException` and stores
nothing. Unreadable stored settings count as no settings. Proof: unit test.

**M5-AC2.** Given the options page, when the user enters a URL and a token
and clicks Save, then the page sends them to the worker. The worker stores
them (M5-AC1) and checks the server with one `list` call. It shows "Connected." on success, "The
server refused the token." on an unauthenticated error, and "Could not reach
the server." on any other error. The token field is a password field. Invalid
input shows the reason and stores nothing. "Turn off sync" removes the
settings and shows "Sync is off.". Proof: unit test of the options
controller, and E2E.

## The sync run

The worker owns the sync, as it owns every write. Sync state lives under
`atode.sync.v1`: the server URL that the state belongs to, the pull cursor,
the keys of links still to push, and the result of the last run.

**M5-AC3.** Given settings and a server, when a sync runs, then the worker
pushes the links still to push, then calls `pullAll` from the stored cursor,
saves each pulled link in the local store, and stores the new cursor. A
pulled link whose normalized url is already stored leaves the local link
unchanged (M2-AC2). Proof: unit test with a fake backend. Replaced by
[M11-AC16 and M11-AC17](m11-sync-changes.md): the worker now sends and
pulls link states, and a pulled state replaces a local link with no unsent
change.

**M5-AC4.** Given a local save that creates a link, then its key joins the
links to push. A successful push removes the keys it sent. A key whose link
was deleted before the push is dropped and not sent. When the settings get a
server URL that differs from the one in the sync state (including the first
setup), then every local link becomes a link to push, and the cursor resets.
A run that started for the old server writes nothing to the new server's
state, and the links it pulls after the change join the links to push.
Proof: unit test. Since M11, the reset pushes link states and keeps unsent
changes and deletes ([M11-AC18](m11-sync-changes.md)).

**M5-AC5.** Given no settings, when sync starts, then the worker opens no
backend and stores no result. The popup shows "Sync is off." (M5-AC7).
When you turn sync off and reconnect to the same server, the extension
queues all local links again (M5-AC4).

If the server is down or the token is wrong, the local save still returns
its own result. The worker keeps the queue and cursor and records the
error in the last sync result. The next sync tries again. If the server
rejects the stored cursor, the worker pulls everything again. A database
reset can cause this (M4-AC11). Unit tests cover these cases. The E2E
test stops and restarts the server.

**M5-AC6.** The worker starts a sync after a save that creates a link, when
the popup opens (a `sync` message), after the options page stores settings,
and when the worker starts. Only one sync runs at a time. A request during a
run starts exactly one more run after it, so no request is lost. Proof: unit
test of the single run, and E2E for the save, popup, and settings triggers.
No test covers the sync at worker start.

Since #38 a save waits 2 s for more saves, at most 10 s, before its sync
starts (GH38-AC10). The popup, the settings, and the worker start still sync
at once.

**M5-AC7.** Given the popup, when it opens, then a status line shows "Sync is
off." with a "Set up sync" link to the options page, "Not synced yet." before
the first run ends, "Synced at HH:MM." after a good run, or "Sync failed:
<reason>." after a failed run. When the sync that the popup
started pulls links, the list shows them. Proof: unit test of the popup
controller, and E2E.

Since #38 the status line can also show "Sync waits: too many requests.
Next try at HH:MM." after a `429` (GH38-AC7).

## Build and manifest

**M5-AC8.** Given the build, then the manifest has version `0.2.0` and an
`options_ui` page, `options.html`, that opens in a tab. The permissions stay
`storage`, `contextMenus`, and `activeTab`, with no host permissions. Since
#38 they also include `alarms` (GH38-AC8, M3-AC11). The
server allows cross-origin calls (Serverpod sends
`Access-Control-Allow-Origin: *` and allows the `Authorization` header), so
the worker needs no host permission. The M3-AC11 build checks still hold for
the new page. M5 replaces the M3-AC11 and M3-AC12 version and zip name with
0.2.0. The zip is `build/atode-chrome-extension-0.2.0.zip`. Proof:
`extension_build.py` tests, and E2E.

## End to end

**M5-AC9.** Given a fresh Chrome profile with the built extension, a real
Serverpod server, and its Postgres in Docker, when the E2E configures the
options page, then:

1. a link saved in the extension reaches the server's `list`;
2. a link that another client saves on the server shows in the popup after
   the popup opens;
3. with the server stopped, a save still works locally, and after the server
   starts again, the next sync pushes it.

The E2E uses its own database and a random token for each run. Proof: E2E.

**M5-AC10.** Given macOS and agent-desktop v1.3.1, when the acceptance script
opens the options page from the toolbar button's menu, enters the URL and
token, clicks Save, and then saves a page with the toolbar button, then the
page shows "Connected.", the popup shows "Saved." and "Synced at …", and the
link reaches the server. Proof: `mise run acceptance:desktop:sync`
(`scripts/acceptance_desktop_sync.py`), its step log, snapshots, and
screenshots. The toolbar clicks and the right-click are physical; the Options
menu item and Save use the accessibility press, as in M3-AC14.

**M5-AC11.** Given the extension Dart tests, when `mise run verify` runs, then
they pass. Proof: the verify output.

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
