# GH-27 spec: client sign-in with GitHub, token as fallback

Issue: [#27](https://github.com/NakamaDevs/atode/issues/27).
Releases: the next `server-v` release after `server-v0.3.0`, and the next
`chrome-extension-v` release. Milestone: Chrome extension v1.

Status: on hold, 2026-12-08. The owner asked for Google and Apple sign-in
later and prefers a maintained product to our own authorization server.
[ADR 0001](../decisions/0001-client-sign-in-build-or-buy.md) compares build
and buy and recommends WorkOS AuthKit. If the owner accepts it, the custom
server below is not built, and this spec is rewritten for AuthKit. The
client-side parts (extension Options, registry of redirect targets, the
extension ID, the #31 notes) stay useful either way.

Owner answers of 2026-12-08: question 1 is (c), a manifest `key` plus
`ATODE_EXTENSION_IDS`. Question 2 is (a), consent at every sign-in.
Question 3 is done: the OAuth App has both callbacks.

## Goal

A person connects a client to Atode with one click on "Sign in with GitHub".
The browser opens, GitHub confirms who the person is, Atode asks "Allow
Chrome on macOS to use your Atode links?", and the client gets its own
per-device token. The person never sees or copies the token. Pasting a token
from the web app stays available as "Use a token instead".

The server side is **one generic flow for every public client**: the Chrome
extension (#27), the Alfred workflow (#28), the local MCP server (#29), the
desktop app (#30), the CLI (#34), and the mobile app (#22). Clients differ
only in their redirect target. Atode is the OAuth authorization server.
GitHub is only the identity check behind it.

## Scope and non-goals

In scope:

- The server's authorization server: metadata, authorize, consent, token,
  and revoke endpoints, the client registry with its redirect allowlist, and
  the one-time codes.
- The Chrome extension: "Sign in with GitHub" first in Options, with
  `chrome.identity.launchWebAuthFlow`. "Use a token instead" stays.
- Registry entries for loopback clients (#28, #29 local, #30, #34) and a
  reserved entry for mobile (#22), so those specs can build on a fixed
  contract. Each of those issues ships its own client code.

Non-goals:

- The remote MCP server's extra needs (protected resource metadata, Client
  ID Metadata Documents, audience checks). See
  [What #29 still needs](#what-29-still-needs-on-top). This spec keeps the
  endpoints compatible, so #29 adds and does not change.
- Refresh tokens and expiring access tokens. Atode tokens stay long-lived
  until revoked, as in M8.
- Scopes. Every token has full access to its account's links, as in M8.
- Dynamic Client Registration (RFC 7591). The MCP spec marks it deprecated
  as of 2026-07-28 (see Research).
- The host move itself. #31 owns it. This spec says how the flow behaves
  during and after it.
- Changes to the web app sign-in (#12) or the admin site (#13).

## Research

Primary sources, read on 2026-12-08.

**RFC 8252, OAuth 2.0 for Native Apps**
([rfc8252](https://www.rfc-editor.org/rfc/rfc8252)):

- Native apps "MUST use an external user-agent" (§5, §6), and public native
  clients "MUST implement" PKCE (§6). Servers "SHOULD reject authorization
  requests from native apps that don't use PKCE" (§8.1).
- §7.1 private-use schemes "MUST use a URI scheme based on a domain name
  under their control, expressed in reverse order" (`com.example.app`). §7.2
  claimed `https` redirects "SHOULD" be used where possible.
- §7.3 loopback: the server "MUST allow any port to be specified at the time
  of the request" for `http://127.0.0.1:{port}/{path}` and
  `http://[::1]:{port}/{path}`. §8.3: `localhost` is "NOT RECOMMENDED".
- §8.4: the server "MUST require clients to register their complete redirect
  URI (including the path component)", with "an exact match ... except for
  the port" for loopback.
- §8.5: client authentication with a shared secret for native apps is "NOT
  RECOMMENDED". §8.6: the server "SHOULD NOT process authorization requests
  automatically without user consent or interaction".

**RFC 9700, OAuth 2.0 Security Best Current Practice**
([rfc9700](https://www.rfc-editor.org/rfc/rfc9700)): exact string matching
of redirect URIs except the loopback port (§2.1). "Public clients MUST use
PKCE", servers "MUST support PKCE", and "S256 is the only such method"
(§2.1.1). It recommends publishing `code_challenge_methods_supported`. No
`http` redirects except loopback (§2.6). Codes are invalidated after first
use (§4.2.4).

**RFC 7636** (PKCE, [rfc7636](https://www.rfc-editor.org/rfc/rfc7636)),
**RFC 6749** (OAuth 2.0, [rfc6749](https://www.rfc-editor.org/rfc/rfc6749)),
**RFC 8414** (server metadata, [rfc8414](https://www.rfc-editor.org/rfc/rfc8414)),
**RFC 9207** (`iss` in the authorization response,
[rfc9207](https://www.rfc-editor.org/rfc/rfc9207)), **RFC 7009** (token
revocation, [rfc7009](https://www.rfc-editor.org/rfc/rfc7009)), and
**RFC 8707** (`resource`, [rfc8707](https://www.rfc-editor.org/rfc/rfc8707))
define the standard parameters and error codes used below. RFC 6749 §4.1.2.1
says the server must not redirect when `client_id` or `redirect_uri` is
wrong; it shows an error to the user instead. RFC 6749 §4.1.2 says a reused
code should revoke the tokens issued from it.

**MCP authorization**, latest version 2026-07-28
([authorization](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization)).
The root page links only to this version. We found no changelog, so a later
version is possible; #29 checks again.

- Authorization servers "MUST provide" RFC 8414 metadata or OpenID Connect
  Discovery. If `code_challenge_methods_supported` is absent, clients "MUST
  refuse to proceed". Clients "MUST use the `S256`" method.
- Client registration priority: pre-registered client, then Client ID
  Metadata Documents (CIMD, "SHOULD support"), then Dynamic Client
  Registration ("MAY", and "deprecated as of protocol version 2026-07-28").
- "All redirect URIs MUST be either localhost or use HTTPS", validated
  exactly against registered values.
- Clients "MUST include the `resource` parameter" (RFC 8707). MCP servers
  "MUST validate that tokens presented to them were specifically issued for
  their use".
- MCP servers "MUST implement" RFC 9728 protected resource metadata, found
  through `WWW-Authenticate: Bearer resource_metadata="..."` on 401 or a
  well-known URI.
- Authorization servers "SHOULD include the `iss` parameter" (RFC 9207).

**Chrome `chrome.identity`**
([identity API](https://developer.chrome.com/docs/extensions/reference/api/identity)):
`getRedirectURL(path)` gives `https://<extension-id>.chromiumapp.org/<path>`.
`launchWebAuthFlow({url, interactive: true})` opens a window and resolves
with the final redirect URL. The API needs the `identity` permission. Chrome
advises not to start an interactive flow when the extension first launches.

**Chrome manifest `key`**
([key](https://developer.chrome.com/docs/extensions/reference/manifest/key)):
the `key` field keeps the same extension ID for an unpacked extension. The
public key comes from the Chrome Web Store Developer Dashboard ("View public
key") after an upload that is not published. Without `key`, an unpacked
extension's ID depends on its folder, so the chromiumapp.org redirect host
changes with the folder.

**GitHub OAuth Apps**
([authorizing OAuth apps](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps)):
without wildcard matching, "the redirect URL must exactly match the callback
URL". The page now describes more than one callback URL per app ("redirect
users to the first callback URL configured") and refers to "Apps that had a
single callback URL enabled prior to August 3, 2026". Codes expire after 10
minutes. PKCE takes `S256` only. #31 assumed one callback host; the owner
must check whether the "Atode" app (4094009) can hold two.

**Decision.** Atode runs its own small authorization server on top of the
M8 GitHub code flow. Clients never talk to GitHub. So the GitHub OAuth App
keeps one callback on the server's own host, whatever the number of clients
and redirect targets. We write the endpoints ourselves, like M8, and add no
dependency. Serverpod 3.4's auth packages issue their own session tokens and
cannot check `state` on the server (see M8 spec), so they do not fit.

## The flow

```text
client                       Atode server                    GitHub
  | 1 make verifier, state     |                               |
  | 2 open browser: GET /oauth/authorize?...                   |
  |--------------------------->| 3 check client_id, redirect_uri,
  |                            |   PKCE; store pending request  |
  |                            | 4 302 to M8 GitHub flow ------>|
  |                            |<------ 5 /auth/github/callback |
  |                            | 6 allowlist; consent page      |
  |                    7 person clicks Allow (POST)             |
  |                            | 8 one-time code, 60 s          |
  |<-- 9 302 redirect_uri?code&state&iss                        |
  | 10 POST /oauth/token code + verifier                        |
  |--------------------------->| 11 check, create or reuse client,
  |<-- 12 {access_token: atode_..., client label, login}        |
```

### Client registry and redirect allowlist

Each kind of client is a pre-registered public client. It has a fixed
`client_id`, no secret, and a list of redirect patterns. The registry lives
in server code, with the extension IDs from configuration.

| `client_id` | Issues | Redirect patterns | Default label |
|---|---|---|---|
| `atode-chrome-extension` | #27 | `https://<id>.chromiumapp.org/oauth`, `<id>` in `ATODE_EXTENSION_IDS` | `Chrome on <OS>` |
| `atode-cli` | #34 | `http://127.0.0.1:{port}/callback`, `http://[::1]:{port}/callback` | `CLI on <OS>` |
| `atode-alfred` | #28 | as `atode-cli` | `Alfred on macOS` |
| `atode-desktop` | #30 | as `atode-cli` | `Desktop on <OS>` |
| `atode-mcp-local` | #29 | as `atode-cli` | `MCP on <OS>` |
| `atode-mobile` | #22 | reserved: `com.nakamadevs.atode:/oauth` and a claimed `https://<canonical host>/app/oauth`; #22 decides | `<Phone> app` |

Matching rules:

- Exact string match of the whole redirect URI, after no normalization.
- For loopback entries only, `{port}` matches 1 to 65535 in decimal without
  leading zeros. The host must be the literal `127.0.0.1` or `[::1]`.
  `localhost` is refused (RFC 8252 §8.3).
- No query, no fragment, no user info in any redirect URI.
- `ATODE_EXTENSION_IDS` is a comma-separated list of 32-character IDs of the
  letters `a` to `p`. A bad entry stops the server at start, like
  `ATODE_ALLOWED_GITHUB_IDS`.

### Endpoints

All routes run in the M8 middleware position on the public API port. Every
response sets `Cache-Control: no-store`. No route logs a `code`, a
`code_verifier`, a `state`, a token, or a cookie value.

**`GET /.well-known/oauth-authorization-server`** returns RFC 8414 metadata:

```json
{
  "issuer": "<public origin>",
  "authorization_endpoint": "<public origin>/oauth/authorize",
  "token_endpoint": "<public origin>/oauth/token",
  "revocation_endpoint": "<public origin>/oauth/revoke",
  "response_types_supported": ["code"],
  "grant_types_supported": ["authorization_code"],
  "code_challenge_methods_supported": ["S256"],
  "token_endpoint_auth_methods_supported": ["none"],
  "revocation_endpoint_auth_methods_supported": ["none"],
  "authorization_response_iss_parameter_supported": true
}
```

`<public origin>` is `publicOrigin(pod)`, the configured origin, never a
request header.

**`GET /oauth/authorize`** takes `response_type=code`, `client_id`,
`redirect_uri`, `state`, `code_challenge`, `code_challenge_method=S256`, and
the Atode extensions `device_name` (optional label) and `installation_id`
(optional, see "Named clients"). It also takes `resource` (RFC 8707) and
`scope`: `resource` must be absent or equal to the public origin; `scope`
must be absent or empty. Then:

1. An unknown `client_id`, or a `redirect_uri` that the registry does not
   allow, gets a 400 HTML error page. The server never redirects there.
2. Any other bad parameter redirects to `redirect_uri` with an RFC 6749
   error (`invalid_request`, `unsupported_response_type`, `invalid_target`)
   and the `state`.
3. Otherwise the server stores a pending request (see Data), sets the
   `atode_authz` cookie (HttpOnly, Secure, SameSite=Lax, path `/oauth`,
   10 minutes) to its random key, and redirects into the M8 GitHub flow.

The flow always goes through GitHub, also when a web session exists. GitHub
skips its own prompt for an app that the user has already authorized, so
this costs one redirect. It checks the identity at each client sign-in, as
GitHub advises.

**`GET /auth/github/callback`** (M8) keeps its checks. When an `atode_authz`
cookie names a live pending request, then after the allowlist check it
attaches the account to the request and redirects to `GET /oauth/consent`.
It does not create a web session for a client sign-in.

**`GET /oauth/consent`** shows: the GitHub login, the client kind, the
label, and the redirect host (`<id>.chromiumapp.org`, `127.0.0.1 port N`).
It has Allow and Deny buttons that POST to `/oauth/consent` with a random
form value stored on the pending request.

**`POST /oauth/consent`** needs the `atode_authz` cookie, the matching form
value, and `Origin` equal to the public origin. Allow makes a one-time code
and redirects to `redirect_uri?code=…&state=…&iss=<public origin>`. Deny
redirects with `error=access_denied`. Either way the pending request ends.

**`POST /oauth/token`** takes `application/x-www-form-urlencoded`:
`grant_type=authorization_code`, `code`, `redirect_uri`, `client_id`,
`code_verifier`, and an optional `resource`. It answers JSON:

```json
{
  "access_token": "atode_…",
  "token_type": "Bearer",
  "atode_client_id": "<uuid>",
  "atode_client_label": "Chrome on macOS",
  "atode_github_login": "<login>"
}
```

There is no `expires_in` and no `refresh_token`: the token lives until it is
revoked. Errors follow RFC 6749 §5.2 with status 400 (`invalid_request`,
`invalid_grant`, `invalid_client`, `unsupported_grant_type`). The endpoint
answers CORS for `chrome-extension://<id>` origins in `ATODE_EXTENSION_IDS`,
and no other origin, because the extension has no host permissions today.

**`POST /oauth/revoke`** (RFC 7009) takes `token` and `client_id`. A valid
token revokes its client and all of the client's tokens. It answers 200 for
an unknown token too, as RFC 7009 §2.2 requires. Signing out in a client
calls it.

### One-time codes

- 32 random bytes from `Random.secure()`, base64url, 43 characters. The
  server stores only the SHA-256.
- Lifetime 60 seconds. Single use: the first token request marks it used,
  whatever the outcome.
- Bound to the pending request: `client_id`, the exact `redirect_uri`, the
  `code_challenge`, the account, the label, and the installation id.
- A second use of a code fails with `invalid_grant` and revokes the client
  and token that the first use made (RFC 6749 §4.1.2).

### Named clients

Each sign-in creates or reuses one M8 `client` row.

- The client sends `installation_id`: a random UUID that it makes once at
  install and keeps in local storage. It is not a secret.
- When the account has a client that is not revoked, with the same
  `client_id` kind and `installation_id`, the token request **reuses** it:
  it revokes that client's old tokens and issues a new one (the M8
  `rotateToken`). It keeps the label unless the request sent a new
  `device_name`.
- Otherwise it **creates** a client with the label from `device_name`, or
  the default label of the kind.
- Without `installation_id` every sign-in creates a new client.

The label rules of M8 apply: 1 to 100 characters after trim.

### Data

New table `authorization_request` (server only):

- `id`, `keyHash` (SHA-256 of the cookie key, unique), `clientKind`,
  `redirectUri`, `state`, `codeChallenge`, `deviceName`, `installationId`,
  `accountId` (null until GitHub returns), `formValueHash`, `codeHash`
  (unique, null until Allow), `codeExpiresAt`, `usedAt`, `issuedClientId`,
  `createdAt`, `expiresAt` (10 minutes).

`client` gets `kind` (the registry `client_id`, nullable for M8 clients)
and `installationId` (nullable), with a unique index on (`accountId`,
`kind`, `installationId`) where both are set.

A cleanup step deletes requests older than one day.

### Rate limits and logging (#10)

- The M9 IP limit covers every new route.
- A failed token request (`invalid_grant`, `invalid_client`) counts as an
  authentication failure in the M9 failure limit of the client IP.
- At most 5 live pending requests for each client IP. More get 429 with
  `Retry-After`.
- The server logs one line for each refused request: the route, the error
  code, and the client kind. Never a parameter value.

### The Chrome extension

- `manifest.json` gets the `identity` permission. It keeps no host
  permissions.
- Options shows "Sign in with GitHub" first, with the server URL field
  (default: the canonical host). "Use a token instead" opens today's token
  form.
- Sign-in: make a 32-byte verifier and `state`, call
  `chrome.identity.launchWebAuthFlow({url, interactive: true})` with the
  authorize URL and `redirect_uri = chrome.identity.getRedirectURL('oauth')`.
  Check `state` and `iss` on the returned URL, post the code to the token
  endpoint, and save the server URL and token through the existing
  `saveSettings` command. The token never shows in the page.
- The label is `Chrome on <OS>`, from `chrome.runtime.getPlatformInfo()`.
- Signed in, Options shows "Signed in as <login> (Chrome on macOS)" and Sign
  out. Sign out calls `/oauth/revoke`, then `clearSettings`.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.
Server tests run the real server against Postgres, with the stub GitHub.

### Metadata and registry

**GH27-AC1.** Given the server, when a client reads
`/.well-known/oauth-authorization-server`, then it gets the JSON above, with
`issuer` equal to the public origin and `code_challenge_methods_supported`
equal to `["S256"]`. Proof: integration.

**GH27-AC2.** Given the registry, when a redirect URI is checked, then these
pass: `https://<allowed id>.chromiumapp.org/oauth`,
`http://127.0.0.1:49152/callback`, `http://[::1]:8080/callback` for the
loopback kinds. These fail: another extension ID, a different path, a
trailing slash change, `localhost`, `http://127.0.0.1/callback` with no
port, port 0 or 65536, a leading zero port, a query, a fragment, user info,
and a loopback URI for the extension kind. Proof: unit.

**GH27-AC3.** Given `ATODE_EXTENSION_IDS` with an entry that is not 32
letters from `a` to `p`, when the server starts, then it refuses to start
and names the variable. Proof: unit.

### Authorize and consent

**GH27-AC4.** Given an unknown `client_id` or a redirect URI that is not
allowed, when `/oauth/authorize` runs, then it answers 400 with an HTML
error page, sets no cookie, and does not redirect. Proof: integration.

**GH27-AC5.** Given an allowed redirect URI, when `code_challenge` is
missing, `code_challenge_method` is not `S256`, `response_type` is not
`code`, `state` is missing, or `resource` is another value, then the server
redirects to the redirect URI with the RFC 6749 error and the `state`, and
stores nothing. Proof: integration.

**GH27-AC6.** Given a valid request, when `/oauth/authorize` runs, then it
stores a pending request, sets `atode_authz` (HttpOnly, Secure,
SameSite=Lax, path `/oauth`), and redirects into the GitHub flow. Proof:
integration.

**GH27-AC7.** Given a pending request and a GitHub user who is not on the
allowlist and has no account, when the callback runs, then it creates
nothing and redirects to `redirect_uri?error=access_denied&state=…`.
Proof: integration with the stub GitHub.

**GH27-AC8.** Given a pending request and an allowed user, when the callback
runs, then it creates no web session and redirects to `/oauth/consent`,
which shows the login, the label, and the redirect host. Proof: integration.

**GH27-AC9.** Given the consent page, when the POST has no cookie, a wrong
form value, a wrong `Origin`, or an expired request, then it answers 400 and
issues no code. Proof: integration.

**GH27-AC10.** Given Allow, then the server redirects to
`redirect_uri?code=…&state=…&iss=<public origin>`. Given Deny, then it
redirects with `error=access_denied`, and the request ends. Proof:
integration.

### Token

**GH27-AC11.** Given a code and the right verifier, `redirect_uri`, and
`client_id`, when the client posts to `/oauth/token`, then it gets an
`atode_` token that `link.list` accepts, the client id, the label, and the
login. The response has `Cache-Control: no-store`. Proof: integration.

**GH27-AC12.** Given a code, when the token request has a wrong verifier, a
wrong `redirect_uri`, a wrong `client_id`, or comes after 60 seconds, then
it fails with `invalid_grant` or `invalid_client`, issues no token, and the
code no longer works. Proof: integration with a fake clock.

**GH27-AC13.** Given a code that was already exchanged, when it is posted
again, then the request fails with `invalid_grant`, and the token from the
first exchange stops working. Proof: integration.

**GH27-AC14.** Given an account with a client of kind
`atode-chrome-extension` and installation id X, when the same installation
signs in again, then no new client is made, the old token is refused, and
the new token works. With installation id Y, or none, a second client is
made. Proof: integration.

**GH27-AC15.** Given the database after any sign-in, then no table holds a
token, a code, a verifier, or a cookie key in clear: only SHA-256 hashes.
Given the server log of a full sign-in, then it holds none of those values
and no `state`. Proof: integration that searches the rows and the captured
log.

**GH27-AC16.** Given a token request from `chrome-extension://<allowed id>`,
then the response has `Access-Control-Allow-Origin` with that origin. From
another origin, it has no CORS header. The preflight answers the same way.
Proof: integration.

**GH27-AC17.** Given failed token requests from one IP, when they pass the
M9 failure limit, then the next request gets 429 with `Retry-After`. Given
5 live pending requests from one IP, then a sixth authorize gets 429.
Proof: integration with a fake clock.

### Revoke

**GH27-AC18.** Given a token, when the client posts it to `/oauth/revoke`,
then the client and all its tokens are revoked, and the answer is 200. An
unknown token also gets 200. Proof: integration.

### Chrome extension

**GH27-AC19.** Given Options with no settings, then "Sign in with GitHub" is
the first action, and "Use a token instead" is a secondary link that opens
today's form. Proof: unit test of the options view.

**GH27-AC20.** Given a returned URL with a wrong `state`, a wrong `iss`, or
an `error`, when the extension reads it, then it saves nothing and shows
"Sign-in failed" or "Not invited" for `access_denied`. Proof: unit with a
fake `chrome.identity`.

**GH27-AC21.** Given a fresh extension, the local stack, and the stub
GitHub, when a person clicks "Sign in with GitHub" and Allow, then the
extension saves a page and it syncs, Options shows the login and the label,
and the token never appears in the page DOM. Sign out revokes the client.
Proof: local E2E (puppeteer-dart, with a fixed `key` so the ID is known).

**GH27-AC22.** Given a fresh extension, when the person uses "Use a token
instead" with a token from the web app, then it syncs as today. Proof:
local E2E (the M5 test, unchanged).

### Deployed

**GH27-AC23.** Given the deployed server, when `mise run smoke` runs, then
the metadata answers 200 with the issuer of the deployed origin, and an
authorize request with an unknown `client_id` answers 400. Proof: smoke
output.

**GH27-AC24.** Given production and the real GitHub, when the owner signs in
once from the packed extension, then the extension syncs, and the web app's
client list shows "Chrome on macOS". Proof: manual, recorded in evidence
without a token or cookie.

## End outputs

- `server-v0.4.0` (or the next free server version), with
  `packages/atode_server/CHANGELOG.md` entries.
- `chrome-extension-v0.5.0` (or the next free version), with
  `apps/chrome_extension/CHANGELOG.md` entries, and the zip from the
  release workflow.
- This spec, updated with an Evidence section.
- `evidence/server-v<version>/NOTES.md` and
  `evidence/chrome-extension-v<version>/NOTES.md`: test, smoke, deployed E2E,
  and local E2E output; a screenshot of Options and of the consent page; the
  manual sign-in record.
- A short page `docs/client-sign-in.md` for the authors of #22, #28, #29,
  #30, and #34: the registry, the parameters, and an example exchange.

## Validation plan

Tests that fail first, in order:

1. Unit: registry matching (AC2), `ATODE_EXTENSION_IDS` parsing (AC3).
2. Integration: metadata (AC1), authorize errors (AC4, AC5), pending
   request (AC6), the callback branches with the stub GitHub (AC7, AC8),
   consent (AC9, AC10), token (AC11 to AC14, AC16), hashes and logs (AC15),
   limits (AC17), revoke (AC18).
3. Extension unit tests (AC19, AC20).
4. Local E2E (AC21, AC22): the extension, the server, and the stub GitHub.
   The stub GitHub already serves M8; it needs no change.

Full proof: the local E2E of AC21, then `mise run deploy && mise run smoke
&& mise run e2e:deployed`, then the owner's one manual sign-in (AC24).

The release notes carry the E2E, smoke, and deployed E2E output, two
screenshots, and the manual record. No token, code, cookie, or client
secret.

Not automated: a real GitHub sign-in (manual, AC24), and
`launchWebAuthFlow` on Chrome for Linux and Windows (only macOS is checked).

## Dependencies and order

- Builds on M8 (#11) and M9 (#10), both on main.
- #31 (host move): implement #27 after #31 lands, or with the canonical host
  in config. See "Host move" below.
- Blocks #22, #28, #29, #30, and #34. They can start their specs now from
  the registry and the endpoints above.
- #15 release workflow for both releases.

### Host move (#31)

- The issuer, the metadata URLs, and the GitHub callback all come from the
  one configured public origin. After #31 that is
  `https://atode.nakamadevs.com`.
- GitHub sees only the server's own callback. The client redirects
  (chromiumapp.org, loopback, mobile) never reach GitHub. So adding clients
  never needs a new GitHub callback.
- On the old host, `/.well-known/oauth-authorization-server` and
  `/oauth/*` answer 308 to the same path on the canonical host. A 308 keeps
  the method and body of the token POST. The `atode_authz` cookie is then
  set on the canonical host only, so the whole browser part runs on one
  host.
- Shipping #27 before #31 works too: the issuer is then the old host, and
  #31 changes one config value. A client that saved the old server URL
  keeps working through the 308.

### What #29 still needs on top

The remote MCP server (Streamable HTTP) needs these on top of this spec. The
local MCP server (stdio) needs none of them; it uses `atode-mcp-local`.

1. **Protected resource metadata (RFC 9728)** at
   `/.well-known/oauth-protected-resource/<mcp path>`, with
   `authorization_servers: ["<public origin>"]`, and
   `WWW-Authenticate: Bearer resource_metadata="…"` on each 401.
2. **Audience binding (RFC 8707).** Accept `resource=<MCP URL>` in authorize
   and token, store it on the client, and have the MCP endpoint refuse a
   token issued for another resource. Decide whether an MCP token may call
   the link API.
3. **Client ID Metadata Documents** for MCP clients that Atode does not
   know (the MCP "SHOULD"): an HTTPS `client_id` URL, fetched with SSRF
   limits, whose `redirect_uris` the server checks. Advertise
   `client_id_metadata_document_supported: true`.
4. **`localhost` redirects** for those clients: the MCP spec says
   "localhost or HTTPS", and some MCP clients use
   `http://localhost:<port>/callback`. This spec refuses `localhost` for
   Atode's own clients. #29 decides whether CIMD clients may use it, and
   shows the host on the consent page as the MCP spec requires.
5. **Scopes**, if #29 wants read-only agents: `scopes_supported` and a
   `scope` on the client.

## Risks

- **Unpacked extension IDs.** Without a manifest `key`, the ID depends on
  the folder, and every new folder needs a new `ATODE_EXTENSION_IDS` entry.
  Open question 1.
- **Consent page on top of GitHub.** Two screens on the first sign-in. The
  consent page is what stops a hostile app from getting a token silently
  through a registered loopback kind (RFC 8252 §8.6).
- **Any local process can use a loopback kind.** A program on the machine
  can start a flow as `atode-cli`. The consent page names the kind and the
  port, and the person must click Allow. This is the RFC 8252 model.
- **SameSite and redirects.** The pending request uses its own Lax cookie on
  `/oauth`, not the Strict session cookie, because a Strict cookie is not
  sent after the redirect from GitHub.
- **Long-lived tokens.** A stolen client token works until revoked, as in M8.
  The web app's client list and revoke stay the defense.
- **The MCP spec moves fast.** 2026-07-28 deprecated DCR. #29 must re-read
  the current version.

## Open questions for the owner

1. **How does the server know the extension ID?**
   (a) Add a manifest `key` from the Chrome Web Store dashboard, so every
   install has one ID. (b) List each unpacked ID in `ATODE_EXTENSION_IDS` by
   hand. (c) Both: `key` now, the variable for extra test IDs.
   Recommendation: (c). It needs one unpublished upload to the dashboard,
   which is an owner step.
2. **Consent page every time, or once per client?** (a) Every sign-in shows
   Allow. (b) Skip it when the same installation of the same kind signs in
   again. Recommendation: (a). It is one click, and RFC 8252 §8.6 asks for
   user interaction.
3. **Can the "Atode" OAuth App (4094009) hold two callback URLs?** GitHub's
   docs now describe several callback URLs per app. If yes, (a) add the new
   host's callback next to the old one during #31, so sign-in never stops.
   If no, (b) switch the one callback at deploy time, as #31 plans.
   Recommendation: check the app settings; prefer (a).
