# GH-27 spec: client sign-in with GitHub through WorkOS AuthKit

Issue: [#27](https://github.com/NakamaDevs/atode/issues/27).
Releases: the next free `server-v` and `chrome-extension-v` versions.
Milestone: Chrome extension v1.
Decision: [ADR 0001](../decisions/0001-client-sign-in-build-or-buy.md). The
owner chose WorkOS AuthKit on 2026-12-08.

Status: spec. The spike criteria (GH27-AC1 to AC6) run first, after the
owner steps. Product code waits for the spike result.

## Goal

A person connects a client to Atode with one click on "Sign in with GitHub".
The browser opens AuthKit, GitHub confirms who the person is, and the client
gets its own credentials for this device. The person never sees or copies a
token. "Use a token instead" stays for pasted `atode_` tokens.

AuthKit is the authorization server for every public client: the Chrome
extension (#27), Alfred (#28), the local MCP server (#29), the desktop app
(#30), the CLI (#34), and mobile (#22). Google and Apple are added later as
AuthKit settings, not as Atode code. The Atode server becomes a resource
server: it checks AuthKit's access tokens and keeps its own accounts,
clients, and links.

## Scope and non-goals

In scope:

- The spike that checks what the AuthKit docs leave open (GH27-AC1 to AC6).
- The server: AuthKit access tokens on every endpoint, accounts linked by
  GitHub id, one Atode client per AuthKit session, and revoke from the web
  app.
- The Chrome extension: "Sign in with GitHub" first, token refresh, sign
  out. "Use a token instead" stays.
- The registered redirect targets for the other clients, so #22, #28, #29,
  #30, and #34 can build on them.

Non-goals:

- Our own authorization server. The `/oauth/*` endpoints, the consent page,
  the one-time codes, and the `authorization_request` table of the earlier
  draft are dropped.
- Google and Apple sign-in. They wait for the owner's answer on the
  allowlist (open question 1).
- Moving the web app (#12) to AuthKit (open question 2). The web app keeps
  the M8 GitHub routes and its session cookie.
- The remote MCP server's RFC 9728 metadata and audience check (#29).
- Changes to the admin site (#13).

## Research

The ADR has the comparison and its sources. The AuthKit facts this spec
relies on, from the WorkOS docs read on 2026-12-08:

- Public OAuth apps "Must use Proof Key for Code Exchange (PKCE)" and have no
  client secret ([Connect OAuth](https://workos.com/docs/authkit/connect/oauth)).
- Production redirect URIs must be HTTPS. "The sole exception is the use of
  http://127.0.0.1 in production environments to support native clients",
  and a wildcard may replace the port for loopback addresses
  ([redirect URI](https://workos.com/docs/reference/authkit/authentication/get-authorization-url/redirect-uri)).
  That page is about AuthKit sign-in. The Connect page does not repeat it,
  so GH27-AC2 checks it.
- A device flow exists for command-line clients
  ([CLI auth](https://workos.com/docs/authkit/cli-auth)).
- Access tokens are JWTs, verified against
  `https://<authkit domain>/oauth2/jwks`. The MCP page shows RFC 8414 metadata
  at `/.well-known/oauth-authorization-server` with
  `code_challenge_methods_supported: ["S256"]`, Client ID Metadata Documents,
  Dynamic Client Registration, and RFC 8707 `resource` giving `aud`. The
  default access token lifetime there is 5 minutes. Refresh tokens need
  `offline_access`
  ([MCP](https://workos.com/docs/authkit/mcp)).
- After a refresh, "Replace the stored refresh token after every successful
  exchange" ([CLI auth](https://workos.com/docs/authkit/cli-auth)).
- Sessions: `GET /user_management/users/{id}/sessions` lists sessions with
  `ip_address` and `user_agent`. `POST /user_management/sessions/revoke`
  revokes one, by the `sid` claim of the access token
  ([sessions](https://workos.com/docs/reference/user-management/session)).
- GitHub, Google, and Apple take our own OAuth credentials. The default
  WorkOS credentials work only in staging
  ([GitHub](https://workos.com/docs/integrations/github-oauth),
  [Google](https://workos.com/docs/integrations/google-oauth),
  [Apple](https://workos.com/docs/integrations/apple)).

Not found in the docs, so the spike checks it: chromiumapp.org redirects,
CORS on the token endpoint for an extension origin, the upstream GitHub user
id, the screens AuthKit shows on a repeat sign-in, and custom URL schemes for
mobile.

Chrome's `chrome.identity.launchWebAuthFlow` and the manifest `key` are
described in the Chrome docs
([identity](https://developer.chrome.com/docs/extensions/reference/api/identity),
[key](https://developer.chrome.com/docs/extensions/reference/manifest/key)).
`launchWebAuthFlow` needs the `identity` permission. Without `key`, an
unpacked extension's ID depends on its folder.

## Owner steps before the spike

Accounts, settings, and keys are the owner's. Agents never create a WorkOS
account and never see an API key in a chat, an issue, a file, or a log.

1. Create the WorkOS account and the **staging** environment first.
2. In WorkOS, set GitHub as a provider with our own OAuth credentials. Add
   the callback URL that WorkOS shows to the "Atode" GitHub OAuth App (it
   allows up to 10; it has 2 now).
3. In WorkOS, register the redirect URIs of the spike (the table below) and
   tell the agent the public client ids and the AuthKit domain. These are
   not secrets.
4. Put the staging API key in 1Password. The agent runs commands with
   `op run` and an `op://` reference, so the key goes from 1Password into the
   process and is never printed.
5. Add the manifest `key` from the Chrome Web Store dashboard (decision of
   2026-12-08), so the extension ID is fixed.

Production comes after the spike passes: a production environment, the
production redirect URIs, and the production API key in
`shared/workos.env` (mode 600) on the VM.

## Redirect targets

Each client kind is a public client in WorkOS, with PKCE and no secret.
The redirect URIs are registered in the WorkOS dashboard. The owner's
decision on extension IDs (both a `key` and the unpacked IDs) now means:
register the redirect for the `key` ID and for each unpacked development ID.

| Client kind | Issue | Redirect URI | Default label |
|---|---|---|---|
| `chrome-extension` | #27 | `https://<id>.chromiumapp.org/oauth` | `Chrome on <OS>` |
| `cli` | #34 | `http://127.0.0.1:{port}/callback`, or the device flow | `CLI on <OS>` |
| `alfred` | #28 | as `cli` | `Alfred on macOS` |
| `desktop` | #30 | as `cli` | `Desktop on <OS>` |
| `mcp-local` | #29 | as `cli` | `MCP on <OS>` |
| `mobile` | #22 | a claimed HTTPS link on the Atode host, or a custom scheme if the spike finds support; #22 decides | `<Phone> app` |

Clients read the endpoints from
`https://<authkit domain>/.well-known/oauth-authorization-server`, not from
fixed paths. So a move to Logto Cloud changes the issuer and the client ids,
not the client code.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Spike (first, against the WorkOS staging environment)

The spike writes `docs/research/<date>-authkit-spike.md` with each result,
the request and response shapes with tokens removed, and screenshots. It
puts no product code on `main`.

**GH27-AC1. chromiumapp.org redirect.** Given a public client with
`https://<id>.chromiumapp.org/oauth` registered, when a test extension calls
`launchWebAuthFlow` with an S256 challenge, then it gets the code back on
that URL, and it exchanges the code at the token endpoint from the
`chrome-extension://<id>` origin. The record says whether the token endpoint
answers CORS for that origin or the manifest needs a host permission for the
AuthKit domain. Proof: manual run, recorded. **If AuthKit refuses this
redirect, stop and switch to the Logto Cloud fallback.**

**GH27-AC2. Loopback with any port.** Given a public client with the
loopback redirect, when a Dart test program listens on a random port of
`127.0.0.1` and starts the flow, then AuthKit redirects to that port with a
code, and the exchange works. Two runs use two different ports. Proof:
manual run, recorded.

**GH27-AC3. GitHub numeric id.** Given a GitHub sign-in through AuthKit,
when the server reads the WorkOS user with the staging key, then it finds
the upstream GitHub user id (the number from `gh api user --jq .id`). The
record names the field or the API call. If none gives it, the record says
so, and GH27-AC9 keys the allowlist on the AuthKit user id instead. Proof:
manual run, recorded.

**GH27-AC4. Consent screen.** Given a person who has signed in once, when the
same client signs in again, then the record shows each screen AuthKit and
GitHub show, and whether a request parameter makes AuthKit ask again. The
owner chose consent at every sign-in. If AuthKit cannot show a screen each
time, the owner chooses between accepting that and a one-click confirm in
each client. Proof: screenshots.

**GH27-AC5. Token facts.** Given an access token and a refresh token, then
the record lists the JWT `alg`, `kid`, `iss`, `sub`, `sid`, `aud` (with and
without `resource`), the lifetime, and whether the refresh token changes on
each refresh. Proof: decoded headers and claims, with signatures removed.

**GH27-AC6. Session revoke.** Given a session, when the server revokes it
with `POST /user_management/sessions/revoke`, then the next refresh fails,
and the record says how long the last access token stays valid. Proof:
manual run, recorded.

### Logto Cloud fallback

If GH27-AC1 fails, the same criteria run against a Logto Cloud development
tenant. Logto documents the chromiumapp.org redirect in its
[Chrome extension guide](https://docs.logto.io/quick-starts/chrome-extension)
and JWT access tokens with `aud` from `resource`
([API resources](https://docs.logto.io/authorization/global-api-resources)).
The free plan allows 3 applications
([pricing](https://logto.io/pricing)), so the native kinds share one Logto
application. The rest of this spec stays, with "AuthKit" read as "Logto".
Only per-session revoke changes: Logto revokes grants per application, not
per device ([grants](https://docs.logto.io/sessions/grants-management)), so
GH27-AC11 then revokes the grant and relies on our own `revokedAt`.

### Server

**GH27-AC7. AuthKit tokens accepted.** Given a valid AuthKit access token,
when a client calls `link.save` or `link.list`, then the call works for the
linked account. `atode_` tokens keep working as before. Proof: integration
test with a test issuer and test keys.

**GH27-AC8. Bad tokens refused.** Given a JWT with a bad signature, another
`iss`, another `aud`, an `exp` in the past, `alg` `none` or `HS256`, or an
unknown `kid`, when a client calls any endpoint, then the call fails as
unauthenticated and counts as one failure in the M9 failure limit. An
unknown `kid` makes the server fetch the JWKS again at most once a minute.
Proof: integration.

**GH27-AC9. Account link and allowlist.** Given a token with an AuthKit
`sub` the server has not seen, when the first call arrives, then the server
reads the user's GitHub id (GH27-AC3) and links `sub` to the account with
that GitHub id, or creates one when the id is on `ATODE_ALLOWED_GITHUB_IDS`.
An id that is not allowed and has no account gets "not invited", and the
server stores nothing. Proof: integration with a stub WorkOS API.

**GH27-AC10. One client per session.** Given a new `sid`, when the client
calls `client.register` with its kind and label, then the server creates an
M8 client for that `sid`. The web app's `listClients` shows it with label,
kind, created, and last used. A call with an unregistered `sid` creates a
client labeled `Unknown device`. Proof: integration.

**GH27-AC11. Revoke from the web app.** Given a client with a `sid`, when the
web app calls `revokeClient`, then the server revokes the AuthKit session and
sets `revokedAt`, and the next call with any token of that `sid` fails at
once, before the token expires. If the WorkOS call fails, the client is
still revoked in Atode, and the server logs one line. Proof: integration
with a stub WorkOS API.

**GH27-AC12. JWKS cache.** Given cached keys, when the JWKS URL cannot be
reached, then tokens signed with cached keys still work. With no cached key,
token calls fail as unauthenticated and the server logs one line per minute
at most. Proof: integration.

**GH27-AC13. Secrets and logs.** Given a full sign-in and API use, then no
log line and no table holds an access token, a refresh token, a code, a
verifier, or the WorkOS API key. The key comes only from the environment
(`SERVERPOD_PASSWORD_workosApiKey`, from `shared/workos.env` on the VM). The
server refuses to start when the AuthKit issuer is set without the key, or
the reverse. Proof: integration that searches rows and the captured log.

### Chrome extension

**GH27-AC14. Options layout.** Given Options with no settings, then "Sign in
with GitHub" is the first action, and "Use a token instead" opens today's
token form. Proof: unit test of the view.

**GH27-AC15. Sign-in result.** Given the URL that `launchWebAuthFlow`
returns, when `state` does not match, an `error` is present, or the token
exchange fails, then the extension saves nothing and shows "Sign-in failed".
A "not invited" answer from the server shows "Not invited". Proof: unit test
with a fake `chrome.identity` and a fake token endpoint.

**GH27-AC16. Refresh.** Given an access token that has expired, when the
extension syncs, then it refreshes, stores the new refresh token in place of
the old one, and retries once. When the refresh fails, it shows "Signed out"
in Options and keeps the local links. Proof: unit test with a fake clock.

**GH27-AC17. Sign out.** Given a signed-in extension, when the person signs
out, then the extension asks the Atode server to revoke its client (which
revokes the AuthKit session) and clears the tokens. Proof: unit test.

### End to end

**GH27-AC18. Local E2E.** Given the local stack and a stub authorization
server that signs JWTs with a test key, when a fresh extension (fixed `key`)
signs in, then it saves a page and the page syncs, and the token never
appears in the page DOM. Sign out revokes the client. Proof: local E2E
(puppeteer-dart).

**GH27-AC19. Token fallback E2E.** Given a fresh extension, when the person
pastes a token from the web app, then it syncs as today. Proof: the M5 E2E,
unchanged.

**GH27-AC20. Deployed.** Given the deployed server, when `mise run smoke`
runs, then a JWT from the wrong issuer and an expired JWT are refused. Given
production AuthKit and the real GitHub, when the owner signs in once from
the packed extension, then the extension syncs, and the web app lists the
client. Proof: smoke output and a manual record without tokens.

## End outputs

- `docs/research/<date>-authkit-spike.md` with the spike results.
- The next `server-v` and `chrome-extension-v` releases, with changelog
  entries and evidence under `evidence/<tag>/`.
- `docs/client-sign-in.md` for the authors of #22, #28, #29, #30, and #34:
  the discovery URL, client ids, redirect targets, refresh, and
  `client.register`.
- This spec, with an Evidence section.

## Validation plan

1. Owner steps, then the spike (GH27-AC1 to AC6). The spike decides AuthKit
   or Logto before any product code.
2. Tests that fail first: JWT checks and the JWKS cache (AC8, AC12) as unit
   and integration tests with a test key pair; account link and allowlist
   (AC9) and revoke (AC11) against a stub WorkOS API; client per `sid`
   (AC10); secrets (AC13); extension units (AC14 to AC17).
3. Local E2E (AC18, AC19) with the stub authorization server.
4. `mise run deploy && mise run smoke && mise run e2e:deployed`, then the
   owner's manual production sign-in (AC20).

Release notes carry the spike summary, test, smoke, and E2E output, and
screenshots. Never a token, a code, a cookie, or the API key.

Not automated: real GitHub sign-in through AuthKit (the spike and AC20 are
manual), and Chrome on Linux and Windows.

## Design notes

### Server

- The authentication handler takes either an `atode_` token (M8) or a JWT.
  For a JWT it checks: signature against the cached JWKS, `alg` from an
  allowlist (the value GH27-AC5 records), `iss` equal to the configured
  issuer, `aud` when configured, and `exp` with 60 seconds of leeway.
- After the checks, it maps `sub` to the account (`account.authSubject`) and
  `sid` to the client (`client.sessionId`). A revoked client refuses the
  call.
- Configuration: `ATODE_AUTH_ISSUER`, `ATODE_AUTH_AUDIENCE` (optional), and
  the password `workosApiKey`. The JWKS URL comes from the issuer's metadata.
- M9: a failed JWT check counts like a failed `atode_` token.
- The server calls the WorkOS API only for the first sight of a `sub`
  (GH27-AC9) and for revoke (GH27-AC11), with a 10-second timeout, like the
  M8 GitHub calls.

### Changes to the M8 accounts and tokens code

Kept: `account`, `client`, `api_token`, the `atode_` format, `web_session`,
the M8 GitHub routes for the web app, and the M9 limits.

Added:

- `account.authSubject`: the AuthKit user id, unique, nullable.
- `client.kind` (the client kind, nullable for M8 clients) and
  `client.sessionId` (the AuthKit `sid`, unique, nullable).
- `client.register(kind, label)` on the link API side, with the JWT.
- `Accounts.authenticateJwt(...)` next to `authenticateToken`.
- `revokeClient` also revokes the AuthKit session when the client has a
  `sessionId`.

### Clients

- The extension uses plain OAuth calls: `launchWebAuthFlow`, a `fetch` to the
  token endpoint, and the refresh grant. It stores the refresh token in
  `chrome.storage.local`, as it stores the `atode_` token today. The
  manifest gets the `identity` permission.
- `atode_client` gets an auth provider that returns a fresh access token and
  refreshes when needed. The other clients reuse it.
- The label is `Chrome on <OS>`, from `chrome.runtime.getPlatformInfo()`.

### Dependencies

- No WorkOS SDK. The server and clients use plain OAuth and HTTPS calls.
- JWT signature checks need one JOSE package for Dart, or the signature
  check written on `pointycastle`. The implementer picks it with sources,
  pinned, and at least 7 days old.

### Host move (#31)

AuthKit has its own domain, so #31 does not change the issuer. It changes
the mobile claimed-HTTPS redirect, if #22 uses one, and the
`ATODE_AUTH_AUDIENCE` value if we set it to the Atode origin. The GitHub
OAuth App keeps the two Atode callbacks for the web app and adds the WorkOS
callback.

### What #29 still needs

RFC 9728 protected resource metadata on the MCP endpoint with
`authorization_servers` set to the AuthKit issuer, `WWW-Authenticate` with
`resource_metadata` on each 401, Client ID Metadata Documents turned on in
WorkOS, and an `aud` check for the MCP URL
([MCP](https://workos.com/docs/authkit/mcp)).

## Dependencies and order

1. Owner steps (WorkOS account, GitHub provider, redirect URIs, staging key
   in 1Password, manifest `key`).
2. Spike (AC1 to AC6). If AC1 fails, the Logto fallback.
3. Server (AC7 to AC13), then the extension (AC14 to AC17), then E2E and
   release.

Blocks #22, #28, #29, #30, and #34. Builds on M8 (#11) and M9 (#10).

## Risks

- **The spike fails AC1.** Then Logto Cloud, with its 3-application limit.
- **Vendor terms change.** Atode has no passwords, so a move to another OIDC
  provider costs one new sign-in per person (ADR 0001).
- **Short access tokens.** A 5-minute lifetime means a refresh about every
  5 minutes of use. Every client needs the refresh path, and a refresh token
  that rotates must be saved before it is used again.
- **Revoke delay.** Our `revokedAt` check closes it for the Atode API. The
  WorkOS session revoke closes refresh.
- **Consent.** AuthKit may skip screens on a repeat sign-in (AC4).

## Open questions for the owner

1. **Allowlist for Google and Apple.** (a) An allowlist of verified email
   addresses. (b) An invite link that binds the provider identity at first
   sign-in. Recommendation: (b). Apple can hide the real email behind a
   relay address.
2. **Move the web app sign-in to AuthKit?** (a) Later, in its own issue, so
   there is one sign-in for all clients. (b) Keep the M8 GitHub routes for
   the web app. Recommendation: (a), after #27 ships.
