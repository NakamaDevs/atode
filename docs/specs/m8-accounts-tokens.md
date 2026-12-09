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

**M8-AC1.** Given the applied migrations, when we read the indexes, then the
`link` table's only unique index besides the primary key is on (`accountId`,
`normalizedUrl`), `account` has a unique index on the GitHub user id, and
`api_token` and `web_session` each have a unique index on the hash. Proof:
test.

## Tokens

**M8-AC2.** Given the token generator, when it makes a token, then the token
matches `^atode_[A-Za-z0-9_-]{43}$`, it comes from 32 bytes of
`Random.secure()`, and two tokens differ. The stored value is the SHA-256 of
the whole token, and the token itself is stored nowhere. Proof: test.

**M8-AC3.** Given a gitleaks rule for the `atode_` prefix, when the secret scan
reads a file with a generated token, then it reports a finding. Proof: test
of the rule with a fake token built at test time.

## Link endpoints scoped by account

`link.save` and `link.list` take a bearer token, as before. The server hashes
it and looks up a token that is not revoked, on a client that is not revoked.
It records `lastUsedAt` at most once a minute for each token.

**M8-AC4.** Given two accounts with one client each, when each saves the same
normalized url, then each gets `created: true`, and each `list` returns only
its own link. A `save` stores the account and the client of the token.
Proof: test over HTTP with the generated client.

**M8-AC5.** Given a token that is unknown, revoked, or on a revoked client,
when a client calls `save` or `list`, then the call fails as unauthenticated
and stores nothing. Proof: test over HTTP.

**M8-AC6.** Given the M2 `linkStoreContract` suite, when it runs against
`PostgresLinkStore` for one account, then every test passes, and a second
account's links never show. The list feed cursor of one account never returns
another account's links. Proof: test.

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

**M8-AC7.** Given `/auth/github/start`, when a browser opens it, then the
response is a redirect to GitHub's authorize URL with the parameters above,
and it sets the `atode_oauth` cookie with HttpOnly, Secure, SameSite=Lax. The
`state` has at least 32 random bytes. Proof: test.

**M8-AC8.** Given a callback with no `atode_oauth` cookie, a `state` that does
not match it, an `error` from GitHub, or a failed code exchange, when it runs,
then it creates no account and no session, clears the `atode_oauth` cookie,
and redirects to `/?signin=failed`. Proof: test against a stub GitHub. Each
case logs one `WARNING GitHub sign-in failed: <reason>` line with no code,
state, or cookie value
([#43](https://github.com/NakamaDevs/atode/issues/43)).

**M8-AC9.** Given a GitHub user whose id is not on the allowlist and has no
account, when the callback runs, then it creates nothing and redirects to
`/?signin=not-invited`. Proof: test against a stub GitHub.

**M8-AC10.** Given an allowed user id, when the callback runs, then the server
finds the account by GitHub user id, or creates it, and updates its login.
It creates a `web_session` and sets the `atode_session` cookie (HttpOnly,
Secure, SameSite=Strict, path `/`, 7 days) to a random value whose hash is
stored. Then it redirects to `/`. Proof: test against a stub GitHub.

**M8-AC11.** Given an allowed user who renames the GitHub login, when that
user signs in, then the server finds the same account by id and stores the
new login. Given another GitHub user who has claimed the old login, with a
different id, when that user signs in, then the server creates nothing and
redirects to `/?signin=not-invited`, and the first account keeps its links.
Given an allowlist entry that is not a positive integer, when the server
starts, then it refuses to start and says why. Proof: test against a stub
GitHub.

**M8-AC12.** Given no `githubClientId` or `githubClientSecret`, when a browser
opens `/auth/github/start`, then the server answers 503 with "Sign-in is not
configured". The rest of the server works. Proof: test.

## Account endpoint

The `account` endpoint serves the web app. It reads the `atode_session` cookie,
not a bearer token, so the web app never holds a token in JavaScript. Every
call also needs an `Origin` header equal to the server's public origin. The
cookie is SameSite=Strict, so a cross-site page cannot send it.

**M8-AC13.** Given a valid session, when the web app calls `me`, then it gets
the account's GitHub login. With no cookie, an expired session, an unknown
cookie, or a wrong or missing `Origin`, every `account` method fails as
unauthenticated. Proof: test over HTTP.

**M8-AC14.** Given a valid session, when the web app calls `createClient` with
a label, then it gets the new client and its token, once. `listClients`
returns the account's clients with label, created, last used, and revoked,
and never a token or a hash. A label that is empty or longer than 100
characters is refused. Proof: test.

**M8-AC15.** Given a client, when the web app calls `rotateToken`, then the old
token is refused at once, and the new token works. When it calls
`revokeClient`, then every token of that client is refused. A client of
another account is "not found" for both. Proof: test over HTTP.

**M8-AC16.** Given a valid session, when the web app calls `signOut`, then the
session row is deleted, and the cookie no longer works. Proof: test.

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

**M8-AC17.** Given an M7 database with links, when the M8 migration runs and
the server starts with the old token and the owner's id and login, then every
link belongs to the owner's account and its "Migrated client", and the old
token lists them. A second start changes nothing. Proof: test that applies
the M7 migrations, saves links, and then applies M8.

**M8-AC18.** Given the `atodeApiToken` password without the owner's id and
login, when the server starts, then it refuses to start and says why. With no
`atodeApiToken`, the server starts and has no migrated client. Proof: test.

## Deploy

**M8-AC19.** Given `deploy/compose.yaml` and `install-exe.sh`, then the server
reads `shared/server.env`, `shared/access.env`, and `shared/github-oauth.env`
(optional, mode 600). The first install writes `shared/access.env` from
`deploy/owner.env` and keeps it afterwards. The install never prints a value
from these files. Proof: script test with fakes.

**M8-AC20.** Given the deployed server, when `mise run smoke` runs, then a call
with no token, a wrong token, and a well-formed unknown `atode_` token are
refused, and `save` and `list` work with the migrated client's token.
`/auth/github/start` answers with a redirect to GitHub, or 503 before the
OAuth App exists. Proof: smoke output.

**M8-AC21.** Given the deployed server, when `mise run e2e:deployed` runs, then
the M5 E2E passes with the migrated client's token, which is now a per-client
token. Proof: E2E output.

**M8-AC22.** Given the local stack and a stub GitHub, when the M8 E2E runs,
then a browser signs in through `/auth/github/start` and the stub, and gets
the session cookie. A user id that is not allowed gets "not invited". Real
GitHub sign-in cannot be automated, so the deployed check of the real flow is
one manual sign-in by the owner, recorded in the evidence. Proof: E2E output.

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
