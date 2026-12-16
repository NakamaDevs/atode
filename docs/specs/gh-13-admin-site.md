# GH-13 spec: private admin site for accounts and clients

Issue: [#13](https://github.com/NakamaDevs/atode/issues/13).
Releases: `admin-v0.1.0` for `apps/admin`, and `server-v0.10.1` for the
server. Milestone: Web app v1.

Status: done. The owner decided on 2026-12-09: "#13 all recommended".
See [Owner answers](#owner-answers). The owner confirmed GH13-AC19 on
2026-12-14. The evidence is in `evidence/admin-v0.1.0/` and
`evidence/server-v0.10.1/`.

## Goal

The owner opens `https://atode-hdd.exe.xyz:8090/` and sees every Atode
account: GitHub login, created date, link count, and client count. The owner
opens an account and sees its clients: label, created, last used, and
revoked. The owner can revoke a client as an emergency stop. Nobody else can
reach the page. Two locks guard it: the exe.dev login in front of a private
port, and an admin list on the server.

## Scope and non-goals

In scope:

- A Jaspr app in `apps/admin`, served on a private port by Serverpod's
  second web server.
- Admin JSON routes on that port only: list accounts, list the clients of
  one account, revoke one client.
- The admin list in `shared/access.env`, and its check on each admin route.
- A smoke check that fails when the admin port is public, and deployed and
  local E2E checks for both locks.

Non-goals:

- Reading the links of other accounts. The issue rules this out for now.
- Creating or deleting accounts, editing the allowlist, or adding clients
  for someone else. The allowlist stays a file on the VM (M8).
- Sign-in on the admin port for people with exe.dev access who are not
  admins. They get a refusal, nothing more.
- The custom domain. #31 moves the public host. The admin port stays on
  `atode-hdd.exe.xyz`, because a private port needs the exe.dev login, and
  the docs do not say that a custom domain serves private ports.

## Research

Primary sources, read on 2026-12-08.

**exe.dev HTTP proxy** ([proxy](https://exe.dev/docs/proxy)):

- "The proxy transparently forwards ports between 3000 and 9999", at
  `https://vmname.exe.xyz:<port>/`.
- "By default, only users with access to the VM can access the HTTP proxy."
  A browser that is not logged in "will be redirected to log into
  `exe.dev`."
- "You may only mark a single port public (with the `share set-public` and
  `share port` commands); these alternate ports can only be accessed by
  users with access to the VM."

**exe.dev tokens** ([https-tokens-for-vms](https://exe.dev/docs/https-tokens-for-vms)):
a request with no credentials whose `Accept` header does not name
`text/html`, such as curl's `*/*`, gets `401 Unauthorized` with
`WWW-Authenticate: Basic realm="exe.dev"`. So a script can prove lock 1
without a browser.

**exe.dev identity headers** ([login-with-exe](https://exe.dev/docs/login-with-exe)):
for an authenticated user the proxy adds `X-ExeDev-UserID` and
`X-ExeDev-Email`, and "these headers are only present when the user is
authenticated." The docs do not say that the proxy removes copies that a
client sends. The Gakushu deployment trusts `X-ExeDev-Email`, but this spec
does not rely on it (see Security).

**exe.dev sharing** ([sharing](https://exe.dev/docs/sharing)): `share show
<vm>` prints the current settings. The docs do not show its output format,
so the smoke check parses what `docs/deployment.md` already records: port
8080, `PUBLIC`, and no users, links, or teams.

**exe.dev custom domains** ([cnames](https://exe.dev/docs/cnames)): the docs
do not say which ports a custom domain serves.

**Cookies and ports** ([RFC 6265 §8.5](https://www.rfc-editor.org/rfc/rfc6265#section-8.5)):
"Cookies do not provide isolation by port." The browser sends the
`atode_session` cookie of `atode-hdd.exe.xyz` to port 8090 too.
`SameSite=Strict` does not block it, because a site is the scheme and the
registrable domain, without the port
([RFC 6265bis, "same-site" requests](https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis)).

**Serverpod 3.4.13 web server** (source in
`serverpod-3.4.13/lib/src/web_server/`): `WebServer` runs on its own port
from `webServer` in the config, with its own `RelicApp`. It routes with
`Route` (any methods, with a `Session`), `StaticRoute`, and `SpaRoute`. The
API server's middleware (the M9 guard, sign-in, the web app) does not run on
it.

## Decisions

1. **Port 8090, Serverpod's web server.** It is inside the proxy range, and
   it is not the public port. The container publishes `127.0.0.1:8090:8090`,
   as 8080 is published today. The admin routes exist only on this server,
   so the public port has no admin code path at all.
2. **Lock 1 is the exe.dev login.** Nothing in Atode can turn it off.
   `share show` proves it, and the smoke check fails when 8090 is public.
3. **Lock 2 is a GitHub sign-in on the admin port, plus the admin list.**
   Since #31 the public sign-in sets its cookie on `atode.nakamadevs.com`,
   so port 8090 on `atode-hdd.exe.xyz` never gets it. The admin port has
   its own sign-in with a second GitHub OAuth App, "Atode Admin", and the
   callback `https://atode-hdd.exe.xyz:8090/auth/github/callback`. It uses
   the same code as the public sign-in (`/auth/github/start` and
   `/auth/github/callback`, state and PKCE, the #43 log lines), with its own
   settings and its own cookies: `atode_admin_oauth` for the state and
   `atode_admin_session` for the session. Cookies are not isolated by port,
   so the names differ: the public server never reads an admin cookie, and
   the admin server never reads `atode_session`. The admin sign-in creates
   no account. It makes a session only when the GitHub id is on
   `ATODE_ADMIN_GITHUB_IDS` and the account exists. Each admin route checks
   the list again, so removing an id ends that admin's access at once. The
   list holds numeric ids, not logins, for the reason M8 gives: someone else
   can take a login after a rename. `gh api users/<login> --jq .id` finds
   the id of a login.
4. **A separate app, `apps/admin`.** The public web app never ships admin
   code or admin route names. The two apps share the look through a copy of
   `styles.css`, not a package.
5. **The admin OAuth App secret is the owner's.** The owner creates the
   OAuth App and writes `shared/github-admin-oauth.env` on the VM. Agents
   never read it. Until it exists, the admin sign-in answers 503, as the
   public sign-in did before M8's OAuth App existed. See
   [Owner steps](#owner-steps).
6. **Revoke reuses M8.** The admin revoke calls the same `Accounts` method
   as `account.revokeClient`. It logs who revoked what, without any token or
   hash.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Lock 1: the exe.dev login

```gherkin
Scenario: GH13-AC1 Keep the admin port private
  Given the VM is deployed
  When I run ssh exe.dev share show atode-hdd
  Then only port 8080 is public and port 8090 stays private
```

Proof: deployed smoke check, with its output in the evidence.

```gherkin
Scenario: GH13-AC2 Report unexpected public ports
  Given share show lists 8090 or any port other than 8080 as public
  When I run mise run smoke
  Then the check fails and names the port
```

Proof: unit test of `scripts/smoke.sh` with a fake `ssh`.

```gherkin
Scenario: GH104-AC1 Read the public ports through the exe.dev API
  Given Keychain holds an exe.dev API key that may run only share show
  When I run mise run smoke
  Then the check reads the ports from the API and does not call ssh exe.dev
```

```gherkin
Scenario: GH104-AC2 Use ssh when the API gives no answer
  Given Keychain holds no exe.dev API key, or exe.dev refuses the key
  When I run mise run smoke
  Then the check reads the ports with ssh exe.dev share show
```

```gherkin
Scenario: GH104-AC3 Keep the exe.dev API key secret
  Given Keychain holds an exe.dev API key
  When I run mise run smoke
  Then no output, evidence file, or process argument holds the key
```

Proof: unit tests of `scripts/smoke.sh` with a fake `security`, `curl`, and
`ssh`, and the deployed smoke check.

```gherkin
Scenario: GH13-AC3 Challenge an unauthenticated HTTP client
  Given curl has no exe.dev login
  When it requests https://atode-hdd.exe.xyz:8090/ with Accept: */*
  Then the response is 401 with WWW-Authenticate: Basic realm="exe.dev"
```

Proof: deployed smoke check. The smoke check does not read the server log,
so it does not prove that the request never reached the server.

```gherkin
Scenario: GH13-AC4 Direct a signed-out browser to exe.dev
  Given the browser has no exe.dev login
  When it opens the admin URL
  Then it lands on the exe.dev login page
```

Proof: deployed E2E in headless Chrome, with a screenshot.

### Lock 2: the admin list

```gherkin
Scenario: GH13-AC5 Read the admin list
  Given ATODE_ADMIN_GITHUB_IDS contains comma-separated positive integers
  When the server starts
  Then it reads those IDs as the admin list

Scenario: GH13-AC5 Reject a malformed admin list
  Given ATODE_ADMIN_GITHUB_IDS is not a list of positive integers
  When the server starts
  Then it stops with a message naming the variable

Scenario: GH13-AC5 Deny admin access without a list
  Given ATODE_ADMIN_GITHUB_IDS is absent
  When the server starts
  Then it runs without granting new admin sessions
  And an earlier admin session gets 403
```

Proof: server unit test, and an integration test that starts the server.

```gherkin
Scenario: GH13-AC6 Require an independent admin session
  Given the atode_admin_session cookie is missing, unknown or expired
  When a client requests an admin route, even with a valid public atode_session cookie
  Then the response is 401 with JSON body {"error":"signed_out","signIn":"/auth/github/start"}
  And the sign-in path belongs to the admin origin
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC7 Deny a removed admin
  Given the session's GitHub ID is no longer on the admin list
  When it calls any admin route
  Then the response is 403 and the body names no account
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC20 Start the admin OAuth flow
  Given the admin port has GitHub sign-in configured
  When a browser opens /auth/github/start
  Then it redirects to GitHub with the "Atode Admin" OAuth App client ID
  And the request includes <admin origin>/auth/github/callback, state and PKCE
  And the server sets atode_admin_oauth

Scenario: GH13-AC20 Report missing admin OAuth settings
  Given shared/github-admin-oauth.env is missing
  When a browser opens /auth/github/start on the admin port
  Then the response is 503
```

Proof: server integration test with the stub GitHub.

```gherkin
Scenario: GH13-AC21 Open a session for an existing admin
  Given the GitHub ID belongs to an existing account on the admin list
  When the callback succeeds
  Then the admin server sets atode_admin_session with HttpOnly, Secure, SameSite=Strict and Path=/
  And it redirects to /

Scenario: GH13-AC21 Refuse an unlisted or unknown user
  Given the GitHub ID is outside the list or has no account
  When the callback runs
  Then the server creates no account or session and redirects to /?signin=not-admin

Scenario: GH13-AC21 Handle a failed admin callback
  Given the admin OAuth callback fails
  When the server handles the failure
  Then it redirects to /?signin=failed and logs one line as in #43
```

Proof: server integration test with the stub GitHub.

```gherkin
Scenario: GH13-AC22 Isolate public sign-in
  Given a browser has an atode_admin_session cookie
  When it signs in on the public port
  Then that port ignores the admin cookie and never sets an admin cookie
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC8 Check the admin origin on writes
  Given a client has an admin session
  When it calls a write route with an Origin other than the admin origin
  Then the server returns 403
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC9 Keep admin routes off the public server
  Given the public server listens on 8080
  When a client requests any admin path on that port
  Then no admin route handles it
```

Proof: server integration test over HTTP.

### What the admin sees

```gherkin
Scenario: GH13-AC10 Summarize accounts
  Given accounts have live links, deleted links and clients
  When an admin lists accounts
  Then rows appear in creation time order with the GitHub login and creation time
  And each row counts only live links and clients without revocation
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC11 Return client metadata only
  Given an account has clients
  When an admin lists those clients
  Then each row shows the label, creation time, last use time or null and revocation time or null
  And no row includes a token, hash or link
```

Proof: server integration test that also checks the JSON keys.

```gherkin
Scenario: GH13-AC12 Revoke a client once
  Given a client is active
  When an admin revokes it
  Then the next call with its token gets 401
  And the server log names the admin's login and the client ID
  And a second revocation returns 200 and changes nothing
```

Proof: server integration test.

```gherkin
Scenario: GH13-AC13 Limit account pages
  Given more than 500 accounts exist
  When an admin lists accounts
  Then each page has at most 500 rows and pagination uses a cursor
```

Proof: server integration test with a smaller page size set in the test.

### The app

```gherkin
Scenario: GH13-AC14 Sign in on the admin port
  Given an admin is signed out
  When the admin opens the app and selects "Sign in with GitHub"
  Then the link starts sign-in on the admin port
  And successful sign-in returns the admin to the app with the accounts visible
```

Proof: local E2E with the stub GitHub, in Chrome.

```gherkin
Scenario: GH13-AC15 Explain a refused admin sign-in
  Given a GitHub user is not an admin
  When the user signs in on the admin port
  Then the app shows "This account is not an admin." without account data
  And it removes the signin query from the address as in the web app (#43)
```

Proof: local E2E with the stub GitHub.

```gherkin
Scenario: GH13-AC16 Show a confirmed revocation
  Given an admin opens an account
  When the admin confirms a client revocation on the page
  Then the row shows the revocation time and the client's token gets 401
```

Proof: local E2E, with screenshots of the account list and the client list.
The screenshots show only test accounts.

```gherkin
Scenario: GH13-AC17 Set the admin response headers
  Given the server handles an admin request
  When it sends the response
  Then CSP, X-Content-Type-Options and Referrer-Policy match M10-AC4
  And JSON responses also include Cache-Control: no-store
```

Proof: server integration test.

### Build and deploy

```gherkin
Scenario: GH13-AC18 Build and ship the admin app
  Given apps/admin contains the app
  When I run mise run admin:build and build the server image
  Then the task uses dart compile js -O2 --no-source-maps
  And the image holds the app in /app/admin
```

Proof: script unit test, and the image check in
`scripts/server-image.sh`.

```gherkin
Scenario: GH13-AC19 Confirm real admin access
  Given the release is deployed
  When the owner signs in with the real GitHub account and opens the admin URL
  Then the owner sees the accounts
```

Proof: manual, with a screenshot that the owner checks.

## End outputs

- `apps/admin`: the Jaspr app, with `CHANGELOG.md`, in `releases.toml` as
  component `admin` with tag prefix `admin-v`.
- Server changes: the admin routes, the admin list, the admin sign-in, the
  web server on 8090, `deploy/compose.yaml` publishing `127.0.0.1:8090` and
  reading `shared/github-admin-oauth.env`, and the image holding
  `/app/admin`.
- `scripts/smoke.sh`: the `share show` port check (GH13-AC1, AC2) and the
  401 check (GH13-AC3).
- `docs/deployment.md`: the admin port, how to add an admin id, and how to
  open the site.
- Releases `admin-v0.1.0` and the next `server-v`, through the release
  workflow.
- Evidence in `evidence/admin-v0.1.0/` and the server release folder:
  `NOTES.md`, the smoke and E2E output, the `share show` output, and the
  screenshots of GH13-AC4, AC16, and AC19.

## Validation plan

Tests that fail first:

1. Server unit tests for the admin list parser (GH13-AC5).
2. Server integration tests for each route and each refusal (GH13-AC6 to
   AC13, AC17), and for the admin sign-in (GH13-AC20 to AC22). The test
   server starts the web server on a free port.
3. The smoke unit tests with a fake `ssh` and fake `curl` (GH13-AC2, AC3).
4. The admin build script tests (GH13-AC18).
5. The E2E scenario `e2e/scenarios/gh13_admin_test.dart` with the stub
   GitHub (GH13-AC14 to AC16).

The full proof is the local E2E plus the deployed checks: smoke with the
`share show` and 401 checks, and the deployed E2E for the exe.dev login page.

Not automatic:

- Real GitHub sign-in (GH13-AC19). The owner signs in by hand, as for M8.
- A logged-in exe.dev user who is not an admin. The E2E cannot hold an
  exe.dev login, so the local E2E proves lock 2 behind a missing lock 1.
- The real "Atode Admin" OAuth App. Until the owner creates it, the
  deployed admin sign-in answers 503, and only the local E2E proves it.

## Security

- Two independent locks. A mistake in Atode cannot open lock 1, and a
  mistake in the exe.dev settings leaves lock 2.
- The admin routes trust no `X-ExeDev-*` header. The docs do not say that
  the proxy removes a forged copy, and lock 2 does not need it.
- No admin answer holds a token, a token hash, a session id, or a link.
- Each write route checks `Origin`, as the web app does (M10-AC7).
- The admin server logs each revoke with the admin's login and the client
  id. It logs no cookie and no token.
- The M9 guard covers the public port only. The admin port has no public
  traffic, so it gets no rate limit in this spec.

## Dependencies and order

- Needs #11 (accounts, sessions, the sign-in code) and #12 (the web app
  look). Both are on main.
- #31 moved the public host to `atode.nakamadevs.com`, so the admin port
  has its own sign-in (decision 3).
- The admin sign-in stays GitHub (owner, 2026-12-10). #53 adds an invite
  screen to this site; see [GH-53](gh-53-client-sign-in.md).

## Risks

- **Two OAuth Apps to keep.** The admin app has its own client secret. A
  leak of it lets nobody in alone: the id must be on the admin list, and
  the exe.dev login stays in front.
- **exe.dev changes its private port rules.** The smoke check catches a
  port that becomes public, and GH13-AC3 catches a port that answers with no
  login.
- **Counts on a large table.** The link count is one grouped query. With
  few accounts it is cheap. GH13-AC13 pages the account list.

## Owner answers

The owner decided on 2026-12-09: "#13 all recommended"
([decision comment](https://github.com/NakamaDevs/atode/issues/13)).

1. **Admin sign-in after #31:** a second GitHub OAuth App, "Atode Admin",
   with its callback on port 8090 of `atode-hdd.exe.xyz`. The owner creates
   it and stores its client secret. Agents never read the secret.
2. **Admin list:** numeric GitHub ids in `ATODE_ADMIN_GITHUB_IDS`, not
   logins.
3. **Code layout:** a separate `apps/admin`.

## Owner steps

These are GitHub settings and a secret, so only the owner does them.

1. Create a GitHub OAuth App at
   <https://github.com/settings/applications/new>:
   - Application name: `Atode Admin`
   - Homepage URL: `https://atode-hdd.exe.xyz:8090/`
   - Authorization callback URL:
     `https://atode-hdd.exe.xyz:8090/auth/github/callback`
   - Enable Device Flow: off
2. Generate a client secret.
3. On the VM, write the client id and secret to
   `/home/exedev/atode/shared/github-admin-oauth.env`, mode 600, owned by
   `exedev`:

   ```sh
   SERVERPOD_PASSWORD_githubAdminClientId=<client id>
   SERVERPOD_PASSWORD_githubAdminClientSecret=<client secret>
   ```

   Never put them in the repository, an issue, or a chat.
4. Add the admin ids to `/home/exedev/atode/shared/access.env`, for example
   `ATODE_ADMIN_GITHUB_IDS=<your GitHub id>`. `gh api users/<login> --jq .id`
   prints the id.
5. Restart the server: `cd atode/current && docker compose up -d server`.
