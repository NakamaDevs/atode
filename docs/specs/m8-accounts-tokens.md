# M8 spec: accounts and per-device tokens with GitHub sign-in

Issue: [#11](https://github.com/NakamaDevs/atode/issues/11).
Release: `server-v0.2.0`.

Until M8 the server has one API token, set in an env file on the VM. M8
replaces it with accounts and per-device tokens. The web app
([#12](https://github.com/NakamaDevs/atode/issues/12)) and the admin site
([#13](https://github.com/NakamaDevs/atode/issues/13)) build on M8.

The owner decided the frame on 2026-12-07:

- An account is a GitHub user. Sign-in is GitHub OAuth only.
- Only GitHub users on a server-side allowlist can create an account.
  Everyone else gets "not invited".
- A new or rotated token is shown exactly once. The server stores only its
  SHA-256 hash. The format is `atode_` plus 43 base64url characters (32 random
  bytes from a secure generator).
- The current links and the current env-file token move to the owner's
  account as its first client, so the installed extension keeps working
  without a change.
- The server keeps trusting the client's `normalizedUrl`. That question is
  open, and M8 does not change it.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. Server tests run against the real Postgres in Docker.

## Research: Serverpod's GitHub provider or our own code flow

Serverpod 3.4.13 has a GitHub identity provider in `serverpod_auth_idp_server`
([API docs](https://pub.dev/documentation/serverpod_auth_idp_server/3.4.9/providers_github/),
[setup guide](https://docs.serverpod.dev/concepts/authentication/providers/github/setup)).
We read its 3.4.13 source in the pub cache. What we found:

- Its endpoint, `GitHubIdpBaseEndpoint.login`, takes `code`, `codeVerifier`,
  and `redirectUri` from the client. The client runs the browser part of the
  flow and keeps `state` and the PKCE verifier. The server never sees `state`,
  so the server cannot check it.
- The client side is `serverpod_auth_idp_flutter`, which uses
  `flutter_web_auth_2`. Atode's web app is Jaspr, not Flutter.
- The server-side web callback route (`FlutterWebAuth2CallbackRoute`) needs
  `serverpod_auth_idp_server` 4.0.0-beta.0 or later
  ([guide for the next version](https://docs.serverpod.dev/next/concepts/authentication/providers/github/setup)).
  3.4.13 does not have it. 4.0.0 is a beta, and Atode pins stable releases.
- It issues Serverpod's own session tokens (JWT or server-side sessions) for
  a client to hold. Issue #12 requires an HttpOnly cookie, and the token
  format above is Atode's own.
- It adds `serverpod_auth_core_server` and `serverpod_auth_idp_server`, with
  19 tables, for one provider.
- It reads the user from `https://api.github.com/user`, a fixed URL, so a
  browser E2E cannot point it at a stub GitHub.
- It stores the GitHub user id and nothing else about the user. We still
  want the login to show in the web app and the admin site.

GitHub documents the web application flow for OAuth Apps
([Authorizing OAuth apps](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps)):
`state` is "an unguessable random string" that protects against cross-site
request forgery, and the app must abort when it does not match. GitHub also
supports PKCE (`code_challenge` with the `S256` method only), and suggests
keeping the verifier in a cookie next to `state`. GitHub matches the
`redirect_uri` against the callback URL of the app, and warns that the
signed-in GitHub user can change, so the app must check the identity after
every sign-in.

**Decision: our own code flow.** It is two routes and one HTTPS client, about
the size of the provider's glue code, with no new tables beyond ours. The
server owns `state` and the PKCE verifier, so it can check both. The GitHub
base URLs are configurable, so the local E2E can use a stub GitHub. We keep
Serverpod for endpoints, models, and migrations.

## Data model

- `account`: UUID id, GitHub user id (unique), GitHub login, created at.
- `client`: UUID id, account, label (1 to 100 characters, for example
  "Chrome on MacBook"), created at, revoked at.
- `api_token`: id, SHA-256 hash of the token (unique), client, created at,
  last used at, revoked at.
- `web_session`: id, SHA-256 hash of the cookie value (unique), account,
  created at, expires at.
- `link` gets `accountId` (whose list) and `clientId` (which client saved it).
  Its unique key becomes (`accountId`, `normalizedUrl`).

```gherkin
Scenario: M8-AC1 Scope unique indexes to accounts
  Given the M8 migrations have run
  When I inspect the database indexes
  Then the only unique link index besides the primary key covers (accountId, normalizedUrl)
  And account has a unique GitHub user ID index
  And api_token and web_session each have a unique index on the hash
```

Proof: test.

## Tokens

```gherkin
Scenario: M8-AC2 Generate independent tokens and store only hashes
  Given the token generator uses 32 bytes from Random.secure() per token
  When it makes two tokens
  Then the tokens differ and each matches ^atode_[A-Za-z0-9_-]{43}$
  And storage holds only the SHA-256 of each complete token and no token text
```

Proof: test.

```gherkin
Scenario: M8-AC3 Detect a leaked token
  Given gitleaks has a rule for the atode_ prefix
  When the secret scan reads a file with a generated token
  Then it reports a finding
```

Proof: test of the rule with a fake token built at test time.

## Link endpoints scoped by account

`link.save` and `link.list` take a bearer token, as before. The server hashes
it and looks up a token that is not revoked, on a client that is not revoked.
It records `lastUsedAt` at most once a minute for each token.

```gherkin
Scenario: M8-AC4 Save the same URL in two accounts
  Given two accounts each have one client
  When both clients save the same normalized URL
  Then each save returns created: true and records the token's account and client
  And each list returns only its own link
```

Proof: test over HTTP with the generated client.

```gherkin
Scenario: M8-AC5 Reject invalid client credentials
  Given the token is unknown, revoked or belongs to a revoked client
  When the client calls save or list
  Then the call fails as unauthenticated and stores nothing
```

Proof: test over HTTP.

```gherkin
Scenario: M8-AC6 Isolate store results and feed cursors
  Given two accounts have links in PostgresLinkStore
  When the M2 linkStoreContract suite runs for one account
  Then every test passes
  And neither the store nor the list feed cursor returns links from the second account
```

Proof: test.

## Sign-in with GitHub

The routes run on the public API port, in front of the Serverpod endpoints.

- `GET /auth/github/start` makes a random `state` and a PKCE verifier. It puts
  both in the `atode_oauth` cookie (HttpOnly, Secure, SameSite=Lax, path
  `/auth/github`, 10 minutes), and redirects to GitHub's authorize URL with
  `client_id`, `redirect_uri`, `state`, `code_challenge`, the `S256` method,
  and an empty scope (the public profile only).
- `GET /auth/github/callback` checks `state` against the cookie, exchanges the
  code with the client secret and the verifier, reads the user from the
  GitHub API, and checks the user's numeric id against the allowlist.

The client id and secret are the `githubClientId` and `githubClientSecret`
passwords. On the VM they come from `shared/github-oauth.env` (mode 600), never
from the repository.

The allowlist is `ATODE_ALLOWED_GITHUB_IDS`, a comma-separated list of
numeric GitHub user ids. The #13 admin list, `ATODE_ADMIN_GITHUB_IDS`, has the
same form. We match on the id, not the login: a user can rename a GitHub
login, and someone else can then claim the old login. A list of logins could
let that person in. The id never changes. To find the id of a login, run
`gh api users/<login> --jq .id`. The server stores the login only to show
it, and updates it at each sign-in. A list entry that is not a positive
integer stops the server at start.

```gherkin
Scenario: M8-AC7 Start GitHub sign-in
  Given GitHub sign-in is configured
  When a browser opens /auth/github/start
  Then the server redirects to GitHub's authorize URL with client_id, redirect_uri and state
  And it includes code_challenge, the S256 method and an empty scope
  And it sets the atode_oauth cookie with HttpOnly, Secure and SameSite=Lax
  And state contains at least 32 random bytes
```

Proof: test.

```gherkin
Scenario: M8-AC8 Handle a failed callback
  Given atode_oauth is missing, state differs, GitHub reports error or the code exchange fails
  When the callback runs
  Then the server creates no account or session
  And it clears atode_oauth and redirects to /?signin=failed
```

Proof: test against a stub GitHub. Each
case logs one `WARNING GitHub sign-in failed: <reason>` line with no code,
state, or cookie value
([#43](https://github.com/NakamaDevs/atode/issues/43)).
See the [callback warnings](gh-43-github-callback.md#server-warnings) for each failure.

```gherkin
Scenario: M8-AC9 Turn away a user without an invitation
  Given the GitHub user ID is absent from the allowlist and has no account
  When the callback runs
  Then the server creates nothing and redirects to /?signin=not-invited
```

Proof: test against a stub GitHub.

```gherkin
Scenario: M8-AC10 Open an allowed user's web session
  Given the GitHub user ID is allowed
  When the callback succeeds
  Then the server finds or creates the account by GitHub user ID and updates the login
  And it creates a web_session with the hash of a random cookie value
  And it sets atode_session with that value, HttpOnly, Secure and SameSite=Strict
  And the cookie uses path / and a lifetime of 7 days
  And it redirects to /
```

Proof: test against a stub GitHub.

```gherkin
Scenario: M8-AC11 Keep the account after a GitHub rename
  Given an allowed user changed their GitHub login
  When that user signs in
  Then the server finds the same account by ID and stores the new login

Scenario: M8-AC11 Keep a reused login separate
  Given a different GitHub user claimed the old login and has a different ID without an invitation
  When that user signs in
  Then the server creates nothing and redirects to /?signin=not-invited
  And the original account keeps its links

Scenario: M8-AC11 Reject an invalid allowlist
  Given an allowlist entry is not a positive integer
  When the server starts
  Then it refuses to start and explains why
```

Proof: test against a stub GitHub.

```gherkin
Scenario: M8-AC12 Report missing OAuth configuration
  Given githubClientId or githubClientSecret is missing
  When a browser opens /auth/github/start
  Then the server replies 503 with "Sign-in is not configured"
  And the rest of the server works
```

Proof: test.

## Account endpoint

The `account` endpoint serves the web app. It reads the `atode_session` cookie,
not a bearer token, so the web app never holds a token in JavaScript. Every
call also needs an `Origin` header equal to the server's public origin. The
cookie is SameSite=Strict, so a cross-site page cannot send it.

```gherkin
Scenario: M8-AC13 Read the signed-in account
  Given the web app has a valid session
  When it calls me
  Then it receives the account's GitHub login

Scenario: M8-AC13 Reject unauthenticated account calls
  Given the cookie is missing or unknown, the session expired or Origin is wrong or missing
  When the web app calls any account method
  Then the call fails as unauthenticated
```

Proof: test over HTTP.

```gherkin
Scenario: M8-AC14 Issue a client token once
  Given the web app has a valid session
  When it calls createClient with a label
  Then it receives the new client and its token once
  And listClients returns only this account's clients with label, created, last used and revoked
  And the list never includes a token or hash

Scenario: M8-AC14 Validate the client label
  Given the web app has a valid session
  When it calls createClient with an empty label or one longer than 100 characters
  Then the server refuses the label
```

Proof: test.

```gherkin
Scenario: M8-AC15 Rotate a client token
  Given the account owns a client
  When the web app calls rotateToken
  Then the old token stops working immediately and the new token works

Scenario: M8-AC15 Revoke a client
  Given the account owns a client
  When the web app calls revokeClient
  Then the server refuses every token for that client

Scenario: M8-AC15 Hide clients of other accounts
  Given a client belongs to another account
  When the web app calls rotateToken or revokeClient for that client
  Then the server reports "not found"
```

Proof: test over HTTP.

```gherkin
Scenario: M8-AC16 End a web session
  Given the web app has a valid session
  When it calls signOut
  Then the server deletes the session row and the cookie stops working
```

Proof: test.

## Migration of the current data

The migration and a start-up step move the M7 data to the owner's account:

- The schema migration creates the tables. When `link` has rows, it makes a
  placeholder account and a client labeled "Migrated client", both with fixed
  UUIDs, and gives them every link.
- At start, when the `atodeApiToken` password is set, the server needs
  `ATODE_OWNER_GITHUB_ID` and `ATODE_OWNER_GITHUB_LOGIN`. It claims the
  placeholder account for that GitHub user, or finds or creates the account.
  Then it makes sure that the old token's SHA-256 hash belongs to the
  "Migrated client" of that account. The step runs at every start and changes
  nothing the second time.

On the VM, `install-exe.sh` writes the owner id and login, and the allowlist
of ids,
to `shared/access.env` on the first install, from `deploy/owner.env`. The owner
can edit that file later. `shared/api-token` stays, so the smoke check and the
deployed E2E keep using the migrated client's token.

```gherkin
Scenario: M8-AC17 Migrate existing links and the owner token
  Given an M7 database holds links
  When the M8 migration runs and the server starts with the old token and the owner's ID and login
  Then every link belongs to the owner's account and its "Migrated client"
  And the old token lists the links
  And a second start changes nothing
```

Proof: test that applies the M7 migrations, saves links, and then applies
M8.

```gherkin
Scenario: M8-AC18 Require owner details for migration
  Given atodeApiToken is set without the owner's ID and login
  When the server starts
  Then it refuses to start and explains why

Scenario: M8-AC18 Skip migration without a token
  Given atodeApiToken is absent
  When the server starts
  Then it runs without a migrated client
```

Proof: test.

## Deploy

```gherkin
Scenario: M8-AC19 Supply production configuration
  Given deploy/compose.yaml defines the server
  When install-exe.sh installs it
  Then the server reads shared/server.env, shared/access.env and optional shared/github-oauth.env
  And the files have mode 600
  And the first install creates shared/access.env from deploy/owner.env and later installs keep it
  And the installer prints no values from these files
```

Proof: script test with fakes.

```gherkin
Scenario: M8-AC20 Smoke test the migrated server
  Given the M8 server is deployed
  When I run mise run smoke
  Then the server refuses a missing token, a wrong token and a well-formed unknown atode_ token
  And save and list work with the migrated client's token
  And /auth/github/start redirects to GitHub or returns 503 before the OAuth App exists
```

Proof: smoke output.

```gherkin
Scenario: M8-AC21 Verify extension sync with a client token
  Given the server is deployed with the migrated client's per-client token
  When I run mise run e2e:deployed
  Then the M5 E2E passes with that token
```

Proof: E2E output.

```gherkin
Scenario: M8-AC22 Sign in with the local GitHub stub
  Given the local stack uses a stub GitHub
  When the M8 E2E opens /auth/github/start in a browser and signs in through the stub
  Then an allowed user receives the session cookie
  And a disallowed ID gets "not invited"
```

The owner signs in once with real GitHub and records the result in the
deployed evidence. The real flow requires a manual check.

Proof: E2E output.

## Owner step: the GitHub OAuth App

Creating the OAuth App is a GitHub settings change, so the owner does it:

- Application name: `Atode`
- Homepage URL: `https://atode-hdd.exe.xyz`
- Authorization callback URL: `https://atode-hdd.exe.xyz/auth/github/callback`
- Device flow: off

Then, on the VM, the owner writes the client id and a new client secret to
`/home/exedev/atode/shared/github-oauth.env` with mode 600:

```sh
SERVERPOD_PASSWORD_githubClientId=<client id>
SERVERPOD_PASSWORD_githubClientSecret=<client secret>
```

The secret never goes into the repository, a chat, a log, or an issue.

## Out of scope

The web app (#12) and the admin site (#13). Rate limiting and bot detection
([#10](https://github.com/NakamaDevs/atode/issues/10)). Server-side URL
normalization. Updates, deletes, and conflicts
([#7](https://github.com/NakamaDevs/atode/issues/7)). Account deletion.

## Evidence

The release `server-v0.2.0` tags commit `a97a4c9`. The owner deployed that
commit on 2026-12-08, and the coordinator checked the owner steps at 05:36Z.
No evidence file holds a token, a client secret, or a session cookie.

| Criterion | Proof |
|---|---|
| M8-AC1 to AC19 | Server and script tests in `mise run verify` on every push |
| OAuth App | "Atode", registered under NakamaDevs (app 4094009). The client id and secret are in 1Password and in `shared/github-oauth.env` (mode 600) on the VM |
| Deploy | Release `0.1.0-a97a4c99c8d3`, image ID `sha256:24b6532c8041327b6c1ef830175a6e808e8af9a0ef898062461a720f47fa9293`, built 2026-12-08 05:33Z |
| M8-AC20 smoke | No token, a wrong token, and an unknown `atode_` token get 401. `/auth/github/start` sends 302 to GitHub with the new client id and the correct callback. Save and list work with the migrated client's token |
| M8-AC21 deployed E2E | 14 passed, 2 skipped, against `https://atode-hdd.exe.xyz/` on commit `a97a4c9`. The 2 skipped tests are M8-AC22, which needs the local stub GitHub |
| M8-AC22 local E2E | 16 of 16 passed on the local stack, with the stub GitHub in place of github.com. A user who is not invited gets "not invited", and the owner gets an HttpOnly, Secure, SameSite=Strict session cookie |
| M8-AC22 real sign-in | The owner signed in through real GitHub and landed on `/` with no `?signin=`. Afterwards the production database held 1 account (GitHub user id 303818) and 1 web session |
| M8-AC17 migration | The installed extension still syncs with its old token, now the "Migrated client". The deployed E2E uses that token |

Limits of this evidence:

- The release name reads `0.1.0`, because the server package version was
  not changed for M8. The tag `server-v0.2.0` is the version of record. The
  commit that adds this section sets it to `0.2.0` for the next deploy.
- `ssh exe.dev share show atode-hdd` was not captured again for this release.
  M8 does not change the published ports. M10 captures it for the admin port.
- Real GitHub sign-in is not automated. The proof is one manual sign-in.
