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

The tests use the full ID. For example, AC1 in this spec means GH54-AC1.

### Server: device sessions

```gherkin
Scenario: GH54-AC1 Exchange a pasted token for a device session
  Given a client has a valid atode_ token
  When it calls device.start(token)
  Then the server returns an access token and a refresh token for the same device
  And it gives the access lifetime in seconds
```

```gherkin
Scenario: GH54-AC2 Retire the pasted token after exchange
  Given the exchange in AC1 succeeded
  When a client tries the original atode_ token
  Then the token row is gone and the call gets 401
```

```gherkin
Scenario: GH54-AC3 Authorize link calls with an access token
  Given the access token is less than 1 hour old
  When the client sends it as Authorization: Bearer
  Then link calls work for the device's account
```

```gherkin
Scenario: GH54-AC4 Expire access tokens after one hour
  Given the access token is at least 1 hour old
  When the client uses it
  Then the call gets 401
```

```gherkin
Scenario: GH54-AC5 Rotate both tokens
  Given a device has the current refresh token
  When the client calls device.refresh(token)
  Then the server returns a new pair and the old access token gets 401
```

```gherkin
Scenario: GH54-AC6 Detect late reuse
  Given a refresh token was rotated more than 60 seconds ago
  When a client calls device.refresh with that token
  Then the call gets 401
  And the server deletes the device session row and revokes the device
  And both of the device's newest tokens get 401
```

```gherkin
Scenario: GH54-AC7 Allow a retry during the rotation window
  Given a refresh token was rotated less than 60 seconds ago
  When a client calls device.refresh with that token
  Then the server returns a new pair and keeps the device active
  And both tokens from the first rotation get 401
```

```gherkin
Scenario: GH54-AC8 Expire an idle device
  Given a device session has had no use for 30 days
  When the client uses its access or refresh token
  Then either token gets 401

Scenario: GH54-AC8 Limit last-use writes
  Given a device session is active
  When the client uses the access token or refreshes
  Then lastUsedAt advances at most once a minute
```

```gherkin
Scenario: GH54-AC9 Count invalid device credentials
  Given a refresh token has a bad format or unknown session ID, or the atode_ token is unknown
  When a client calls device.refresh or device.start with that invalid credential
  Then the call gets 401 and counts toward the M9 failure limit for the client IP
```

```gherkin
Scenario: GH54-AC10 Store only token hashes
  Given the server issued access and refresh tokens
  When I inspect all tables including the Serverpod log tables
  Then the database has only SHA-256 hashes and no token text
```

```gherkin
Scenario: GH54-AC11 Reuse the session row
  Given one device has a session
  When the client rotates its tokens 100 times
  Then the table still has one row for the device
```

### Server: revoke, idle rule, cleanup

```gherkin
Scenario: GH54-AC12 Revoke a device immediately
  Given the device has a session
  When I revoke it in the web app
  Then both tokens get 401 at once
  And the server deletes its device_session and api_token rows
```

```gherkin
Scenario: GH54-AC13 Replace a session from the web app
  Given a client has a session
  When I rotate its token in the web app
  Then the server deletes the session and the new atode_ token works
```

```gherkin
Scenario: GH54-AC14 Expire idle pasted tokens
  Given an atode_ token was last used 30 days ago or was created 30 days ago and never used
  When the client uses it
  Then the call gets 401

Scenario: GH54-AC14 Keep active pasted tokens working
  Given an atode_ token was used within the last 30 days
  When the client uses it again
  Then the token works without any other lifetime limit
```

```gherkin
Scenario: GH54-AC15 Remove expired sessions and tokens
  Given the database contains old and active credentials
  When cleanup runs
  Then it deletes device sessions and atode_ tokens idle for 30 days
  And it deletes atode_ tokens with revokedAt
  And it deletes web sessions idle for 30 days and admin rows 30 days after sign-in
  And admin access already ends after 7 days

Scenario: GH54-AC15 Keep referenced and migrated clients
  Given the database contains clients with different revocation times and references
  When cleanup runs
  Then it removes clients revoked at least 30 days ago
  And it removes unrevoked clients without a token or session
  And it keeps the M7 token's original startup client and every client referenced by a link
  And it marks a referenced client without credentials as revoked
  And the device list shows that client as signed out
  And cleanup deletes nothing else
```

```gherkin
Scenario: GH54-AC16 Reject refresh after cleanup
  Given cleanup deleted a device session
  When the device presents an old refresh token
  Then it gets 401 and nothing changes
```

```gherkin
Scenario: GH54-AC17 Schedule cleanup and report failures
  Given the server starts
  When it schedules cleanup
  Then cleanup runs at startup and every 24 hours
  And a failure writes one line to standard error without a token
```

```gherkin
Scenario: GH54-AC18 Show the latest device use
  Given a device has atode_ tokens or a session
  When I view the device list on the web app or admin site
  Then both lists derive last use from the tokens and session
```

### Server: web session

```gherkin
Scenario: GH54-AC19 Extend active web sessions
  Given a web session was used less than 30 days ago
  When the web app calls the account endpoint
  Then the call works and last use advances at most once a day
```

```gherkin
Scenario: GH54-AC20 Expire an idle web session
  Given the session has had no use for 30 days
  When the web app calls the account endpoint
  Then the call gets 401
```

```gherkin
Scenario: GH54-AC21 Refresh the cookie only when last use changes
  Given the web app has a session
  When a call advances the session's last use
  Then the server sets atode_session again with the same value, SameSite and Path as at sign-in
  And it sets Max-Age to 30 days with HttpOnly and Secure
  And a call that leaves last use unchanged sets no cookie
```

```gherkin
Scenario: GH54-AC22 Start and end a web session
  Given a person uses the web app
  When they sign in and later sign out
  Then sign-in sets the cookie with Max-Age of 30 days
  And sign-out deletes the session row
```

```gherkin
Scenario: GH54-AC23 Keep the admin session lifetime fixed
  Given an admin signed in
  When the admin continues to use the session
  Then it still ends 7 days after sign-in
```

### Shared client (`atode_client`)

```gherkin
Scenario: GH54-AC24 Exchange a writable stored token once
  Given a writable store holds an atode_ token
  When DeviceAuth supplies its first header
  Then it exchanges the token once, stores the pair and sends the access token
```

```gherkin
Scenario: GH54-AC25 Use an active access token directly
  Given a stored pair has an access token outside the refresh margin
  When DeviceAuth supplies a header
  Then it makes no call to device
```

```gherkin
Scenario: GH54-AC26 Refresh before expiry
  Given the access token has reached the 60-second margin before expiry or has expired
  When DeviceAuth prepares a call
  Then it refreshes silently, stores the new pair and the call works
```

```gherkin
Scenario: GH54-AC27 Recover from one unauthorized call
  Given a call used an access token
  When the server returns 401
  Then the client refreshes once and repeats the call
```

```gherkin
Scenario: GH54-AC28 Share one refresh between calls
  Given two concurrent calls need a refresh
  When DeviceAuth prepares their headers
  Then it makes one device.refresh call
```

```gherkin
Scenario: GH54-AC29 Stop retrying a rejected refresh token
  Given the client requests a refresh
  When the server refuses with 401
  Then the call fails with 401 and DeviceAuth never retries that refresh token
```

```gherkin
Scenario: GH54-AC30 Recover from a network error
  Given a refresh encounters a network error
  When the client handles the failure
  Then the stored refresh token stays unchanged and a later call tries again
```

```gherkin
Scenario: GH54-AC31 Use a read-only token directly
  Given ATODE_TOKEN supplies an atode_ token through a read-only store
  When DeviceAuth prepares a header
  Then it sends the original token without exchanging it
```

### CLI

```gherkin
Scenario: GH54-AC32 Save the pair in the CLI vault
  Given I have a pasted atode_ token
  When I run atode login with the token
  Then the CLI exchanges it and stores the pair in the Keychain or Secret Service
  And it prints no token
```

```gherkin
Scenario: GH54-AC33 Migrate a CLI profile once
  Given an older CLI version stored an atode_ token in the profile
  When the CLI makes its next server call
  Then it exchanges that token once
```

```gherkin
Scenario: GH54-AC34 Serialize refresh across CLI processes
  Given two atode commands for one profile need a refresh at the same time
  When the commands refresh under the profile's lock file
  Then the first rotates once and the second reads the stored pair
```

```gherkin
Scenario: GH54-AC35 Leave the environment token alone
  Given ATODE_TOKEN is set
  When I run a CLI command
  Then the CLI makes no exchange and stores nothing
```

```gherkin
Scenario: GH54-AC36 Keep the import checkpoint valid
  Given a GoodLinks checkpoint uses a credential mark from the session ID
  When the tokens rotate
  Then the checkpoint still matches because the mark is independent of the changing token
```

```gherkin
Scenario: GH54-AC37 Explain a refused CLI refresh
  Given the CLI needs a new access token
  When the server refuses the refresh
  Then the command reports that the server refused the token and asks me to sign in again
```

### Chrome extension

```gherkin
Scenario: GH54-AC38 Split extension storage by token lifetime
  Given I pasted an atode_ token in the extension
  When I save the settings
  Then the extension exchanges the token
  And it stores the refresh token in chrome.storage.local
  And it stores the access token in chrome.storage.session
```

```gherkin
Scenario: GH54-AC39 Migrate the extension once
  Given an older extension version stored an atode_ token
  When the extension next syncs
  Then it exchanges that token once
```

```gherkin
Scenario: GH54-AC40 Keep sign-in when the server stays the same
  Given the extension is signed in
  When I open Options and save an empty token field with the same server URL
  Then the page shows the sign-in state without showing any stored token
  And the extension keeps the sign-in
```

```gherkin
Scenario: GH54-AC41 Refresh the extension session silently
  Given the access token has expired
  When the extension syncs
  Then it refreshes silently and sync succeeds
```

```gherkin
Scenario: GH54-AC42 Display a refused extension refresh
  Given the extension requests a refresh
  When the server refuses
  Then the popup shows "the server refused the token" as for a bad token
```

### End to end (synthetic data, local server)

```gherkin
Scenario: GH54-AC43 Check device sessions with the compiled CLI
  Given the compiled CLI uses a real server and the test controls row times in its own database
  When one scenario exercises the device session lifecycle
  Then it checks pasted token exchange, silent refresh after expiry and rotation
  And it confirms that reuse revokes the device
  And it checks the idle rule and revocation through the web app's call
  And neither ATODE_TOKEN nor the server's own token is exchanged
```

```gherkin
Scenario: GH54-AC44 Check token migration and refresh in Chrome
  Given Chrome has the extension with a token stored by an earlier version
  When one scenario checks migration, saving a pasted token and syncing after access expiry
  Then both exchanges work and sync succeeds after expiry
  And the options page shows no token
```

```gherkin
Scenario: GH54-AC45 Check scenario output for secrets
  Given the CLI and extension scenarios ran
  When they check their own output for atode_
  Then no token appears in output, logs, files, URLs or evidence files
```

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
