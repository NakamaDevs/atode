# Architecture

Atode has two clients and one server. The Chrome extension saves links on
the server and reads them from it. The web app shows the newest links, deletes archived links, and
manages the clients of an account. The server stores the links in Postgres
and signs people in with a passkey, or with GitHub as a second way.

[![The Atode architecture map](images/architecture-map.png)](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e)

The image shows the top level of the map. Open the
[3D map](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e) to
look inside the extension, the web app, and the server.

The image is a copy from 2026-12-09. It does not change when the map changes.
Replace `docs/images/architecture-map.png` after a change to the top level.

## Parts

| Part | Code | What it does |
| --- | --- | --- |
| Chrome extension | `apps/chrome_extension` | Saves a link on the server, and lists and searches the links of the server. It keeps no link library |
| Web app | `apps/web` | Lists the newest links, deletes archived links, and manages clients and tokens |
| CLI | `packages/atode_cli` | Saves, lists, and searches links from a terminal, with a local copy that it syncs ([cli.md](cli.md)) |
| Atode server | `packages/atode_server` | Serves the API and the web app files on one port |
| Shared packages | `packages/atode_core`, `packages/atode_sync`, `packages/atode_client` | The link model, the sync contract, and the server client |
| exe.dev proxy | [deployment.md](deployment.md) | Terminates HTTPS and forwards to port 8080 |
| Postgres | `deploy/compose.yaml` | Holds links, accounts, clients, tokens, and web sessions |
| GitHub OAuth | [runbooks/github-oauth-app.md](runbooks/github-oauth-app.md) | Confirms who signs in |

## Save a link

A save in the extension goes to the server at once. When the server gives
no answer, the link waits in the browser (#77).

```mermaid
sequenceDiagram
    actor User
    participant Popup as Popup or context menu
    participant Commands as WorkerCommands
    participant Saver as TabSaver
    participant Links as LinkService
    participant Core as Link.capture (atode_core)
    participant Server as link endpoint
    participant Outbox as Outbox (chrome.storage)

    User->>Popup: Save this page
    Popup->>Commands: save message with the tab
    Commands->>Saver: saveTab
    Saver->>Links: save
    Links->>Core: url and title
    Core-->>Links: link with a normalized URL
    Links->>Server: link.save
    alt the server answers
        Server-->>Links: created or duplicate
    else no answer, or no server
        Links->>Outbox: add the link state
    end
    Links-->>Saver: created, duplicate, or queued
    Saver-->>Popup: outcome on the toolbar badge
```

- A context-menu click calls `TabSaver.saveFromMenu` directly, without
  `WorkerCommands`.
- A URL that `Link.capture` refuses gives the outcome `refused`. Nothing is
  stored.
- A link that a full account refuses waits in the outbox too, with the
  message of the server. A link that the server refuses as not valid does
  not wait.
- The outbox is one value in `chrome.storage.local`. The worker sends it
  with `link.update` when it starts, when the popup opens, after a save
  that got an answer, and each minute by an alarm while it has links.

Code: `apps/chrome_extension/web/background.dart`,
`apps/chrome_extension/lib/src/tab_saver.dart`,
`apps/chrome_extension/lib/src/link_service.dart`,
`packages/atode_core/lib/src/link.dart`.

## Read links in the extension

The extension keeps no link library. The popup asks the worker, and the
worker asks the server (#77). It needs a server URL and a sign-in in the
extension options: "Sign in" through the browser, or a pasted token.

```mermaid
sequenceDiagram
    participant Popup
    participant Links as LinkService (worker)
    participant Guard as Request guard
    participant Endpoint as LinkEndpoint
    participant PStore as PostgresLinkStore

    Popup->>Links: list, or search with a query
    Links->>Guard: link.recent or link.search, 50 links, with the build
    Guard->>Endpoint: pass, after the token lookup
    Endpoint->>PStore: statePage
    PStore-->>Endpoint: link states, newest first, and the next place
    Endpoint-->>Links: states with no customAttributes, and a cursor
    Links-->>Popup: rows, and "More" when a cursor came
    Popup->>Links: mark read, mark unread, or archive, with the state
    Links->>Guard: link.update with the changed state
```

- All requests go through the exe.dev proxy. The diagram leaves it out.
- A page has the clocks of each link and no `customAttributes`. The merge
  on the server keeps the attributes when a client sends a state with an
  empty map and the same clock.
- The worker keeps the last first page, at most 50 links. The popup shows
  it when the server gives no answer.
- "Mark read", "Mark unread", and "Archive" need an answer from the
  server. They have no queue.
- The server refuses a client build below the minimum of
  `ATODE_MIN_CLIENT_VERSIONS`. The popup shows the message.

Code: `apps/chrome_extension/lib/src/link_service.dart`,
`apps/chrome_extension/lib/src/server_check.dart`,
`packages/atode_server/lib/src/links/link_endpoint.dart`.

## Sync links

The CLI, the desktop app, and the phone app keep a copy of the links. Each
pushes its changes first, then pulls the changes from other clients.

```mermaid
sequenceDiagram
    participant Syncer as LinkSyncer
    participant Store as Local store
    participant Backend as ServerpodSyncBackend
    participant Guard as Request guard
    participant Links as LinkEndpoint
    participant PStore as PostgresLinkStore
    participant DB as Postgres

    Syncer->>Store: read settings, sync state, and unsent links
    Syncer->>Backend: pushStates, deletes first
    Backend->>Guard: link.update with the token
    Guard->>Links: pass, after the token lookup
    Links->>PStore: mergeAll
    PStore->>DB: merge each state in one transaction
    DB-->>PStore: merged states
    Links-->>Backend: merged states
    Backend-->>Syncer: merged states
    Syncer->>Store: apply the merged states
    Syncer->>Backend: pullChanges from the stored cursor
    Backend->>Guard: link.changes with the token
    Guard->>Links: pass
    Links->>PStore: feed, with deleted links
    PStore->>DB: read rows after the cursor
    Links-->>Backend: states, next cursor, hasMore
    Backend-->>Syncer: states and the new cursor
    Syncer->>Store: apply the states, store the cursor
```

- All requests go through the exe.dev proxy. The diagram leaves it out.
- The request guard answers `429` for a rate limit and `403` for a bot block.
  After a `429`, the client keeps its queue and tries again later.
- The server refuses a write that puts an account over its link limit.
- `mergeLinkStates` in `atode_sync` decides the merged state of a link.
- The diagram shows the phone app. The CLI and the desktop app have their
  own copy of this flow in `packages/atode_cli/lib/src/sync/`.

Code: `packages/atode_local/lib/src/link_syncer.dart`,
`packages/atode_client/lib/src/serverpod_sync_backend.dart`,
`packages/atode_server/lib/src/guard/request_guard.dart`,
`packages/atode_server/lib/src/links/link_endpoint.dart`,
`packages/atode_server/lib/src/links/postgres_link_store.dart`.

## Sign in with a passkey, and client sign-in

A passkey is the first way to sign in ([#53](specs/gh-53-client-sign-in.md)).
The server checks each WebAuthn answer with its own code
(`packages/atode_server/lib/src/passkeys/`). A new person gets an account
with an invite link from the admin site. [passkeys.md](passkeys.md) is the
guide for people.

The extension and the CLI open the sign-in page of the server in a browser
and get a one-time code back, with PKCE. They trade the code for a device
session (`packages/atode_server/lib/src/handoff/`).
[client-sign-in.md](client-sign-in.md) is the guide for client authors. The
map does not draw these parts yet.

## Sign in with GitHub

The web app has no token. The server sets a session cookie after GitHub
confirms the user.

```mermaid
sequenceDiagram
    actor User
    participant Web as Web app
    participant Server as GitHub sign-in (server)
    participant GitHub
    participant Accounts as Accounts and WebSessions
    participant DB as Postgres

    User->>Web: Sign in
    Web->>Server: GET /auth/github/start
    Server-->>Web: redirect to GitHub, with a state and PKCE cookie
    Web->>GitHub: /login/oauth/authorize
    User->>GitHub: Approve
    GitHub-->>Web: redirect with code and state
    Web->>Server: GET /auth/github/callback
    Server->>GitHub: POST /login/oauth/access_token with the verifier
    Server->>GitHub: GET /user
    GitHub-->>Server: GitHub id and login
    Server->>Accounts: find or create the account, create a session
    Accounts->>DB: account and web session rows
    Server-->>Web: redirect to / with the session cookie
    Web->>Server: account endpoint calls with the cookie
```

- A callback with a wrong state, an error, or a refusal from GitHub redirects
  to `/?signin=failed`.
- A GitHub user with no account who is not on the allowlist gets
  `/?signin=not-invited`.
- Sign-in answers `503` until the OAuth App settings exist on the server.

Code: `packages/atode_server/lib/src/auth/github_sign_in.dart`,
`packages/atode_server/lib/src/accounts/account_endpoint.dart`,
`apps/web/lib/src/account_api.dart`.
