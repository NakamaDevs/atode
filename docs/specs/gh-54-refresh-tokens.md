# GH-54 spec: sign in once per device

Issue: [#54](https://github.com/NakamaDevs/atode/issues/54). Status: built.
See [What the build changed](#what-the-build-changed).

## Goal

A person signs in once on each device. Atode does not ask again while the
person uses the device. A device that nobody uses for 30 days is signed out.

## Owner decisions (2026-12-10)

- "A simple refresh/session token combo should help in all clients."
- "If a API token or refresh token is not used in a month, we logout the
  user automatically."
- "W/o setting up TTL and blacklisting it": no `expiresAt` column and no
  denylist. A token is valid while its row exists and its last use is less
  than 30 days ago. Sign-out and revoke delete the row. A cleanup deletes
  idle rows.
- The web app keeps its `HttpOnly` cookie.

## Lifetimes

| Item | Rule |
|---|---|
| Idle limit, every credential | 30 days after the last use |
| Access token | 1 hour after it was issued (`accessIssuedAt`, no `expiresAt`) |
| Refresh grace | 60 seconds |
| `lastUsedAt` precision | 1 minute (as in M8) |
| Web cookie `Max-Age` | 30 days, sent again at most once a day |
| Cleanup | at server start, then once each 24 hours |
| Admin session (#13) | 7 days after sign-in, as before. Not in scope. |

## Decisions of this spec

### The access and refresh split stays

The owner allowed one opaque token for each device as an option. This spec
keeps the split, because only the split gives theft detection. A copied
refresh token works one time at most, and the second use signs the device
out. A copied access token works for 1 hour at most. With one token for each
device, a copied token works as long as someone uses it.

### One row for each signed-in device

The table `device_session` has one row for each device that is signed in.
The row holds the hash of the current refresh token, the hash of the
refresh token before it, and the hash of the current access token. A
rotation changes the row. It adds no row. So the table has as many rows as
there are signed-in devices, and there is nothing to add to a denylist.

A refresh token is `atode_rt_`, then the session id (32 hexadecimal
characters), then a secret (43 characters). The server finds the row by the session id. Then:

- The secret is the current one: the server rotates.
- The secret is the one before, and the rotation was less than 60 seconds
  ago: the server rotates again. This is a client that did not get the
  answer of its first call. The pair of the first call stops working.
- Any other secret: this is a reuse. The server deletes the row and revokes
  the device.
- No row with this id: the server answers 401, and the M9 failure limit
  counts it.

The session id is not a secret by itself, but it is only in a refresh token.
Somebody who has an old refresh token can sign the device out. That is the
purpose of reuse detection.

### Pasted `atode_` tokens

A pasted `atode_` token stays a token that does not rotate. It follows the
30-day idle rule. Reasons:

- A script or a CI job has no safe place to write a new refresh token after
  each rotation, and two runs at the same time would look like a theft.
- The CLI with `ATODE_TOKEN` cannot write to the environment.
- Existing tokens must keep working until a client trades them.

A client with a secret store (the extension, the CLI with the Keychain or
the Secret Service, and through the CLI the Alfred workflow and the local
MCP server) trades the pasted token one time. The trade deletes the
`atode_` token. So for these clients the pasted token is a one-time sign-in
code. Risk that stays: a token in a script works while the script uses it.
The person can revoke it in the web app.

### The server's own token is not traded

The token in the `atodeApiToken` password is the server's own token. The
smoke check, `mise run e2e:deployed`, and the rate limit checks read it from
the VM and use it at each deploy. If a client traded it, the server would
delete it and every deploy check would fail. If the idle rule ended it after
a quiet month, the operator would be locked out.

So for this one token, which the server marks on its client (`seedHash`):

- `device.start` answers `TokenNotTraded`. The client keeps the token and
  sends it as it is.
- The idle rule and the cleanup do not apply.
- A revoke in the web app still deletes it, and the server does not make
  it again at its next start.

This is an exception to the owner's 30-day rule. The operator set the
token in the server's configuration and can change it there. A person who
uses this token in a client gets no rotation: make a token for each device
in the web app.

### Where a client keeps the tokens

The issue says "access token in memory". Two clients do not have a memory
that lasts:

- A CLI command is a new process. With the access token only in memory,
  each command would rotate the refresh token and write the Keychain. The
  CLI keeps the access token in the same Keychain or Secret Service entry
  as the refresh token. A rotation happens once an hour at most.
- Chrome stops the extension's service worker after 30 seconds. The
  extension keeps the access token in `chrome.storage.session` (memory of
  the browser, gone when Chrome closes) and the refresh token in
  `chrome.storage.local`.

### Revoke and sign-out delete rows

`revokeClient` and `rotateToken` delete the token rows and the device
session of the client. The client row stays with `revokedAt`, so the web
app shows the revoked device for 30 days. Then the cleanup deletes it. The
column `api_token.revokedAt` stays for one release: rows that production
revoked before this change must stay refused until the cleanup deletes
them. Nothing writes it any more.

## Not in scope

- GitHub sign-in for native clients (#53). A device still starts with a
  pasted token.
- A sign-out call for native clients. `atode logout` deletes the local
  tokens. The device session on the server ends after 30 idle days, or when
  the person revokes it in the web app.
- Admin sessions (#13).
- Mobile and desktop apps. They use the same `DeviceAuth` class later.

## Acceptance criteria

### Server: device sessions

- **AC1** Given a valid `atode_` token, when a client calls
  `device.start(token)`, then the server returns an access token, a refresh
  token, and the access lifetime in seconds, for the same client (device).
- **AC2** Given AC1, then the `atode_` token row is deleted, and a call
  with that token gets 401.
- **AC3** Given an access token less than 1 hour old, when a client sends
  it as `Authorization: Bearer`, then the link calls work for the account
  of the device.
- **AC4** Given an access token 1 hour old or more, then a call gets 401.
- **AC5** Given the current refresh token, when a client calls
  `device.refresh(token)`, then the server returns a new pair, and the old
  access token gets 401.
- **AC6** Given a refresh token that was rotated more than 60 seconds ago,
  when a client calls `device.refresh` with it, then the call gets 401, the
  device session row is deleted, the device is revoked, and the newest
  access and refresh tokens of that device get 401.
- **AC7** Given a refresh token that was rotated less than 60 seconds ago,
  when a client calls `device.refresh` with it, then the server returns a
  new pair, the device is not revoked, and the pair of the first rotation
  gets 401.
- **AC8** Given a device session with no use for 30 days, then its access
  token and its refresh token get 401. A use of the access token or a
  refresh moves `lastUsedAt`, at most once a minute.
- **AC9** Given a refresh token with an unknown session id, a bad format,
  or an unknown `atode_` token in `device.start`, then the call gets 401
  and counts for the M9 failure limit of the client IP.
- **AC10** The database holds only SHA-256 hashes of access and refresh
  tokens. No token text is in any table, the Serverpod log tables included.
- **AC11** A rotation does not add a row: after 100 rotations of one device
  the table has one row for it.

### Server: revoke, idle rule, cleanup

- **AC12** Given a device with a session, when the person revokes it in the
  web app, then its access token and refresh token get 401 at once, and its
  rows in `device_session` and `api_token` are deleted.
- **AC13** Given a client with a session, when the person rotates its token
  in the web app, then the session is deleted and the new `atode_` token
  works.
- **AC14** Given an `atode_` token with no use for 30 days (or never used
  and made 30 days ago), then a call gets 401. A token used in the last 30
  days works, with no other limit.
- **AC15** When the cleanup runs, then it deletes: device sessions and
  `atode_` tokens idle for 30 days, `atode_` tokens with `revokedAt`, web
  and admin sessions with no use for 30 days (an admin session stops
  working after 7 days, and its row goes 30 days after sign-in), clients
  revoked 30 days ago or more, and clients that are not revoked and have no
  token and no session. It deletes nothing else. It keeps the client that
  got the M7 token at start. It keeps a client that a link names, because
  the `link` table refers to the client that saved each link; when such a
  client has no token and no session, the cleanup marks it revoked, so the
  device list shows it as signed out.
- **AC16** After the cleanup deleted the session of a device, a refresh
  with an old refresh token of that device gets 401 and changes nothing.
- **AC17** The server runs the cleanup at start and once each 24 hours. A
  failure writes one line to standard error, with no token.
- **AC18** The device list of the web app and of the admin site shows the
  last use of a device from its `atode_` tokens and its session.

### Server: web session

- **AC19** Given a web session used less than 30 days ago, when the web app
  calls the `account` endpoint, then the call works and the session's last
  use moves (at most once a day).
- **AC20** Given a web session with no use for 30 days, then the call gets
  401.
- **AC21** Given a call that moved the last use, then the answer sets the
  `atode_session` cookie again with the same value, `Max-Age` of 30 days,
  `HttpOnly`, `Secure`, and the same `SameSite` and `Path` as at sign-in.
  A call that did not move it sets no cookie.
- **AC22** Sign-in sets the cookie with `Max-Age` of 30 days. Sign-out
  deletes the session row.
- **AC23** An admin session still ends 7 days after sign-in, and a use does
  not move that.

### Shared client (`atode_client`)

- **AC24** Given a stored `atode_` token and a store that can write, when
  `DeviceAuth` gives its first header, then it trades the token one time,
  stores the pair, and sends the access token.
- **AC25** Given a stored pair with an access token that is still good,
  then `DeviceAuth` makes no call to `device`.
- **AC26** Given an access token that is past its time less a 60-second
  margin, then `DeviceAuth` refreshes before the call, stores the new pair,
  and the call works (silent refresh).
- **AC27** Given a 401 on a call with an access token, then the client
  refreshes one time and sends the call again.
- **AC28** Given two calls at the same time that both need a refresh, then
  `DeviceAuth` makes one `device.refresh` call.
- **AC29** Given a refresh that the server refuses with 401, then the call
  fails with 401, and `DeviceAuth` does not try that refresh token again.
- **AC30** Given a refresh that fails with a network error, then the stored
  refresh token does not change, and a later call tries again.
- **AC31** Given a store that cannot write (`ATODE_TOKEN`), then
  `DeviceAuth` sends the `atode_` token as it is and makes no trade.

### CLI

- **AC32** `atode login` with a pasted `atode_` token trades it and stores
  the pair in the Keychain or the Secret Service. It prints no token.
- **AC33** A profile that holds an `atode_` token from an earlier version
  trades it at its next call to the server (the one-time migration).
- **AC34** Two `atode` commands of one profile at the same time make one
  rotation: the refresh runs under a lock file of the profile, and the
  second command reads the pair that the first one stored.
- **AC35** With `ATODE_TOKEN` set, the CLI makes no trade and stores
  nothing.
- **AC36** The checkpoint of a GoodLinks import still matches after a
  rotation: the credential mark comes from the session id, not from the
  token that changes.
- **AC37** When the server refuses the refresh, the command says that the
  server refused the token and tells the person to sign in again.

### Chrome extension

- **AC38** Saving the settings with a pasted `atode_` token trades it. The
  extension stores the refresh token in `chrome.storage.local` and the
  access token in `chrome.storage.session`.
- **AC39** An extension that holds an `atode_` token from an earlier
  version trades it at its next sync (the one-time migration).
- **AC40** The options page never shows a stored token. When the extension
  is signed in, the page says so, and a save with an empty token field
  keeps the sign-in if the server URL is the same.
- **AC41** A sync after the access token ran out refreshes silently and
  works.
- **AC42** When the server refuses the refresh, the popup shows "the server
  refused the token", as it does today for a bad token.

### End to end (synthetic data, local server)

- **AC43** One scenario shows, with the compiled CLI and the real server:
  the trade of a pasted token, a silent refresh after the access token ran
  out, the rotation, reuse detection (the device is revoked), the idle
  rule, revoke through the web app's call, no trade with `ATODE_TOKEN`, and
  that the server's own token is not traded. The scenario moves time by
  changing the row times in its own database.
- **AC44** One scenario shows the extension in Chrome: the trade of a token
  that an earlier version stored (the migration), trade at save, a sync
  after the access token ran out, and the options page with no token.
- **AC45** No token is in any output, log, file, URL, or evidence file of
  the scenarios. The scenarios check their own output for `atode_`.

## Design notes

### Tables

`device_session` (new): `id` (UUID), `clientId` (unique, cascade),
`refreshHash`, `previousRefreshHash?`, `rotatedAt?`, `accessHash` (unique),
`accessIssuedAt`, `createdAt`, `lastUsedAt`.

`web_session`: drop `expiresAt`, add `lastUsedAt?`. A row with no
`lastUsedAt` counts from `createdAt`. An old row that had passed its 7 days
and was not yet deleted becomes valid again until 30 days after its
creation. Its cookie has passed its `Max-Age` in the browser, so the risk
is small.

`api_token`: no change. A row with no `lastUsedAt` counts from `createdAt`.

`client`: add `seedHash?`, the hash of the M7 token (`atodeApiToken`) that
the server gave the client at start. Before GH-54 a revoked token row stayed
and stopped the server from making the token again. Now the row is deleted
at a trade or a revoke, so the mark is on the client, and the cleanup keeps
that client.

### Server code

- `DeviceSessions` (new, next to `Accounts`): `start`, `refresh`,
  `authenticate`.
- `DeviceEndpoint` (`device.start`, `device.refresh`), no login needed. The
  token is a call parameter in the POST body, never in the URL. Both calls
  pass the M9 failure limit by hand, because the token is not in the
  `Authorization` header.
- The authentication handler looks at the prefix: `atode_at_` goes to
  `DeviceSessions.authenticate`, any other token to
  `Accounts.authenticateToken`. A refresh token is never a bearer token.
- `cleanup.dart`: `cleanUp(session, now)` and the daily timer, on the
  pattern of the `link_count` timer.
- A middleware sets the cookie again when the `account` endpoint moved the
  last use (a zone value carries the fact).

### Client code

- `DeviceAuth` in `atode_client` implements Serverpod's
  `RefresherClientAuthKeyProvider`. It takes a `CredentialStore` (read,
  write, and a `lock` that the CLI gives as a file lock) and a function
  that opens the `device` calls.
- CLI: the vault entry of a profile holds JSON with the refresh token, the
  access token, and the time the access token ends. An entry that is a bare
  `atode_` token is an old profile.
- Extension: `SyncSettings.token` holds the device credential: a pasted
  token first, the refresh token after the trade.

### Releases

`server` (next minor above `origin/main`, agreed with the #13 agent),
`chrome-extension`, `cli`. `alfred` and `mcp` need no change: they call the
CLI. `web` only if a text changes.

## What the build changed

- The server's own token is not traded and has no idle limit. See the
  decision above. The first design would have broken the deploy checks.
- `client.seedHash` is new. Before, a revoked token row stopped the server
  from making the M7 token again at each start. Rows are now deleted, so
  the mark moved to the client.
- The E2E shows the migration with the extension, not with the CLI. A
  check cannot put an old entry in the macOS Keychain without a prompt on
  the screen. Unit tests cover the CLI migration (GH54-AC33), and both
  clients use the same `DeviceAuth` code.
- A device session is one row, found by the session id in the refresh
  token. There are no retired rows to clean up.
- The `client` table is not fully bounded: a client that saved a link
  stays, because `link.clientId` refers to it. To remove those rows too,
  `link.clientId` must become optional. That is a change of the link
  schema and is not in this issue.
- A local review found five client defects, which are fixed with a test
  each. A save in the extension during a refresh could lose the new
  token. `atode logout` and `atode login` did not wait for a refresh in
  flight. A login whose check failed after the trade lost the pair. A
  pasted token that starts with `atode_at_` or `atode_rt_` (about 1 of
  131072) did not work; the server now makes no such token and both sides
  decide by the whole format. A late 401 for the token before a rotation
  made a second rotation; now a 401 in the 5 seconds after a rotation gets
  the new token.
- Known limit: when `atode login` trades the token and the secret store
  then refuses the write, the pair is lost. Rotate the token in the web
  app and sign in again.
- `mise run smoke` has two new checks: `device.refresh` refuses a made-up
  refresh token, and `device.start` does not trade the token of the check.
- The server tests were written after the first server code, because the
  generated classes had to exist. The tests of `DeviceAuth`, the stores,
  the CLI, and the extension were written first.

## Risks

- A client that loses the answer of a refresh for more than 60 seconds
  (for example a laptop that sleeps in the middle of the call) is signed
  out at its next refresh. The person signs in again.
- A backup of a Keychain or a Chrome profile that is restored later holds
  an old refresh token. Its use signs the device out.
- The first deploy applies the 30-day idle rule to existing `atode_`
  tokens. The oldest production token is from 2026-12-07, so none is idle.
- A rollback to a server before this change, after the migration ran,
  breaks the web app sign-in: the old server writes `web_session.expiresAt`,
  which the migration dropped. The link API still works. Roll forward
  instead, or restore the database backup that the deploy makes.
- The clocks: the server decides every time limit. The client's clock only
  chooses when to refresh early; a wrong clock costs one 401 and one
  refresh.

## Validation plan

1. Unit and integration tests for each AC, written before the code.
2. `mise run verify`.
3. Local E2E (AC43 to AC45) with evidence.
4. `mise run deploy && mise run smoke && mise run e2e:deployed`.
5. Release runs for `server`, `chrome-extension`, and `cli`.
