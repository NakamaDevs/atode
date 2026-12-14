# Architecture

Atode has two clients and one server. The Chrome extension saves links and
syncs them. The web app shows the newest links, deletes archived links, and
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
| Chrome extension | `apps/chrome_extension` | Saves a link, keeps it in `chrome.storage`, and syncs it |
| Web app | `apps/web` | Lists the newest links, deletes archived links, and manages clients and tokens |
| CLI | `packages/atode_cli` | Saves, lists, and searches links from a terminal, with a local copy that it syncs ([cli.md](cli.md)) |
| Atode server | `packages/atode_server` | Serves the API and the web app files on one port |
| Shared packages | `packages/atode_core`, `packages/atode_sync`, `packages/atode_client` | The link model, the sync contract, and the server client |
| exe.dev proxy | [deployment.md](deployment.md) | Terminates HTTPS and forwards to port 8080 |
| Postgres | `deploy/compose.yaml` | Holds links, accounts, clients, tokens, and web sessions |
| GitHub OAuth | [runbooks/github-oauth-app.md](runbooks/github-oauth-app.md) | Confirms who signs in |

## Save a link

A save is local. It does not wait for the server.

```mermaid
sequenceDiagram
    actor User
    participant Popup as Popup or context menu
    participant Commands as WorkerCommands
    participant Saver as TabSaver and LinkSaver
    participant Core as Link.capture (atode_core)
    participant Store as StorageAreaLinkStore
    participant Syncer as LinkSyncer

    User->>Popup: Save this page
    Popup->>Commands: save message with the tab
    Commands->>Saver: saveTab
    Saver->>Core: url and title
    Core-->>Saver: link with a normalized URL
    Saver->>Store: save
    Store-->>Saver: created or duplicate
    Saver-->>Popup: outcome on the toolbar badge
    Saver-)Syncer: linkCreated, only for a new link
```

- A context-menu click calls `TabSaver.saveFromMenu` directly, without
  `WorkerCommands`.
- `TabSaver` is in the extension and shows the badge. `LinkSaver` and
  `StorageAreaLinkStore` are in the shared package `atode_local` (#17).
- A URL that `Link.capture` refuses gives the outcome `refused`. Nothing is
  stored.
- An error in the sync step does not change the outcome of the save.

Code: `apps/chrome_extension/web/background.dart`,
`apps/chrome_extension/lib/src/tab_saver.dart`,
`packages/atode_local/lib/src/link_saver.dart`,
`packages/atode_core/lib/src/link.dart`.

## Sync links

The extension pushes its changes first, then pulls the changes from other
clients. A sync needs a server URL and a sign-in in the extension options:
"Sign in" through the browser, or a pasted token.

```mermaid
sequenceDiagram
    participant Syncer as LinkSyncer
    participant Store as chrome.storage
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
  After a `429`, the extension keeps its queue and tries again later.
- The server refuses a write that puts an account over its link limit.
- `mergeLinkStates` in `atode_sync` decides the merged state of a link.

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
