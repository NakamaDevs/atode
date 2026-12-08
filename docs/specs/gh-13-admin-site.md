# GH-13 spec: private admin site for accounts and clients

Issue: [#13](https://github.com/NakamaDevs/atode/issues/13).
Releases: `admin-v0.1.0` for `apps/admin`, and the next `server-v` release
after `server-v0.4.0` for the server. Milestone: Web app v1.

Status: draft for the owner. Code follows after the owner answers the open
questions.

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
3. **Lock 2 is a GitHub sign-in plus the admin list.** The admin server
   reads the same `atode_session` cookie as the web app, because cookies are
   not isolated by port. It finds the session's account and checks its
   GitHub user id against `ATODE_ADMIN_GITHUB_IDS`. It matches ids, not
   logins, for the reason M8 gives: someone else can take a login after a
   rename. The owner's decision names a "login list"; the ids are the logins
   of the same people, and `gh api users/<login> --jq .id` finds them. Open
   question 1 asks what happens after #31.
4. **A separate app, `apps/admin`.** The public web app never ships admin
   code or admin route names. The two apps share the look through a copy of
   `styles.css`, not a package. Open question 3.
5. **Revoke reuses M8.** The admin revoke calls the same `Accounts` method
   as `account.revokeClient`. It logs who revoked what, without any token or
   hash.

## Acceptance criteria

A test proves a criterion when its name starts with the criterion ID.

### Lock 1: the exe.dev login

**GH13-AC1.** Given the deployed VM, when `ssh exe.dev share show atode-hdd`
runs, then it shows port 8080 as the one public port, and port 8090 is not
public. Proof: deployed smoke check, with its output in the evidence.

**GH13-AC2.** Given a `share show` output that marks 8090 public, or any
port other than 8080, when `mise run smoke` runs, then it fails and names the
port. Proof: unit test of `scripts/smoke.sh` with a fake `ssh`.

**GH13-AC3.** Given no exe.dev login, when curl requests
`https://atode-hdd.exe.xyz:8090/` with `Accept: */*`, then the answer is 401
with `WWW-Authenticate: Basic realm="exe.dev"`, and the server logs no
request. Proof: deployed smoke check.

**GH13-AC4.** Given no exe.dev login, when a browser opens the admin URL,
then it lands on the exe.dev login page. Proof: deployed E2E in headless
Chrome, with a screenshot.

### Lock 2: the admin list

**GH13-AC5.** Given `ATODE_ADMIN_GITHUB_IDS` with ids separated by commas,
when the server starts, then it reads them. Given a value that is not a list
of positive integers, then the server stops with a message that names the
variable. Given no value, then it starts and every admin route answers 403.
Proof: server unit test, and an integration test that starts the server.

**GH13-AC6.** Given a request to an admin route with no session cookie, or
with an unknown or expired session, then the answer is 401 with a JSON body
`{"error":"signed_out","signIn":"<public origin>/auth/github/start"}`.
Proof: server integration test.

**GH13-AC7.** Given a valid session of an account whose GitHub id is not on
the admin list, when it calls any admin route, then the answer is 403 and the
body names no account. Proof: server integration test.

**GH13-AC8.** Given an admin session, when a write route gets an `Origin`
other than the admin origin, then the answer is 403. Proof: server
integration test.

**GH13-AC9.** Given the public port 8080, when any admin path is requested,
then nothing answers it as an admin route. Proof: server integration test
over HTTP.

### What the admin sees

**GH13-AC10.** Given accounts with links, deleted links, and clients, when
an admin lists accounts, then each row has the GitHub login, created time,
the count of links that are not deleted, and the count of clients that are
not revoked, ordered by created time. Proof: server integration test.

**GH13-AC11.** Given an account, when an admin lists its clients, then each
row has the label, created time, last used time or null, and revoked time or
null. No row has a token, a hash, or a link. Proof: server integration test
that also checks the JSON keys.

**GH13-AC12.** Given an admin and a client that is not revoked, when the
admin revokes it, then the next call with its token gets 401, and the server
log names the admin's login and the client id. Revoking it again answers
200 and changes nothing. Proof: server integration test.

**GH13-AC13.** Given more than 500 accounts, when an admin lists accounts,
then the answer pages with a cursor of at most 500 rows. Proof: server
integration test with a smaller page size set in the test.

### The app

**GH13-AC14.** Given the admin app, when a signed-out admin opens it, then it
shows "Sign in with GitHub", which goes to the public sign-in. After sign-in,
the admin opens the admin URL again and sees the accounts. Proof: local E2E
with the stub GitHub, in Chrome.

**GH13-AC15.** Given a signed-in user who is not an admin, when the user
opens the admin app, then it shows "This account is not an admin." and no
account data. Proof: local E2E with the stub GitHub.

**GH13-AC16.** Given an admin, when the admin opens an account and revokes
a client after a confirmation on the page, then the row shows the revoked
time, and the client's token gets 401. Proof: local E2E, with screenshots of
the account list and the client list. The screenshots show only test
accounts.

**GH13-AC17.** Given any admin answer, then it has the same CSP,
`X-Content-Type-Options`, and `Referrer-Policy` headers as the web app
(M10-AC4), and `Cache-Control: no-store` on JSON. Proof: server integration
test.

### Build and deploy

**GH13-AC18.** Given `mise run admin:build`, then it compiles `apps/admin`
with `dart compile js -O2 --no-source-maps`, and the server image holds it
in `/app/admin`. Proof: script unit test, and the image check in
`scripts/server-image.sh`.

**GH13-AC19.** Given the deployed release, when the owner signs in with the
real GitHub account and opens the admin URL, then the owner sees the
accounts. Proof: manual, with a screenshot that the owner checks.

## End outputs

- `apps/admin`: the Jaspr app, with `CHANGELOG.md`, in `releases.toml` as
  component `admin` with tag prefix `admin-v`.
- Server changes: the admin routes, the admin list, the web server on 8090,
  `deploy/compose.yaml` publishing `127.0.0.1:8090`, and the image holding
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
   AC13, AC17). The test server starts the web server on a free port.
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
- `ssh exe.dev` needs the owner's 1Password approval, so the owner runs the
  deploy and the deployed checks.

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

- Needs #11 (accounts, sessions) and #12 (the web app look, the session
  cookie reuse). Both are on main.
- #31 moves the public host. See open question 1: after the move, the
  session cookie lives on `atode.nakamadevs.com`, and port 8090 on
  `atode-hdd.exe.xyz` no longer gets it.
- #27 adds an authorization server. It does not change admin sign-in.

## Risks

- **#31 breaks the shared cookie.** See open question 1.
- **exe.dev changes its private port rules.** The smoke check catches a
  port that becomes public, and GH13-AC3 catches a port that answers with no
  login.
- **Counts on a large table.** The link count is one grouped query. With
  few accounts it is cheap. GH13-AC13 pages the account list.

## Open questions for the owner

1. **How does the admin sign in after #31 moves the public host?** After the
   move, the session cookie belongs to `atode.nakamadevs.com`, and the
   admin port on `atode-hdd.exe.xyz` does not get it.
   - a. A second GitHub OAuth App, "Atode Admin", with the callback
     `https://atode-hdd.exe.xyz:8090/auth/github/callback`. The admin port
     gets its own sign-in and its own cookie. One more owner step.
   - b. Keep the old public host signing in only for the admin.
   - c. Trust `X-ExeDev-Email` and match it against a list of emails.
   - **Recommendation: a.** It does not depend on the public host, and it
     keeps lock 2 a GitHub check, as you decided. Until #31 lands, the
     shared cookie works, so the first release can ship without it.
2. **Ids or logins in the admin list?** Recommendation: ids, in
   `ATODE_ADMIN_GITHUB_IDS`, as the M8 allowlist does, because a login can
   change owner after a rename.
3. **One app or two?** Recommendation: a separate `apps/admin`, so the
   public web app never ships admin code. The cost is a second small build.
