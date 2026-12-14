# GH-48 spec: admin site and passkey sign-in in the dev stack

Issue: [#48](https://github.com/NakamaDevs/atode/issues/48).
Milestone: Admin site v1.
Release: none for the tooling. GH48-AC14 changes the server code, but only
for a server with a stub GitHub, which production never has. The server
changelog gets an `Unreleased` line, and the next server release carries it.

## Goal

A developer runs `mise run dev` and can then use the stack as a person does:

1. sign in to the admin site of the stack,
2. make an invite there,
3. open the invite in the web app, make a passkey, and sign in with it.

No real GitHub account, no OAuth App, and no secret are necessary.

## Background

- Since #53, people sign in to the web app with a passkey. A new person
  needs an invite, and only the admin site (#13) makes invites.
- The admin site signs in with GitHub and checks `ATODE_ADMIN_GITHUB_IDS`.
- The stack from #35 builds the web app only. It has no admin app build, no
  GitHub sign-in settings, and no admin list. The admin port exists, but it
  serves nothing useful.
- Aspire picks new ports at each start, so the extension options need a new
  server URL after each restart.

## Decisions

The coordinator chose these defaults on 2026-12-13. The owner can overrule
them.

1. **No development OAuth App.** The stack runs the stub GitHub of the E2E
   tests (`e2e/lib/stub_github.dart`). The server accepts
   `ATODE_GITHUB_WEB_URL` and `ATODE_GITHUB_API_URL` only in the `test` and
   `development` run modes, so production cannot use the stub.
2. **The stub signs in as the stack owner.** It always returns the GitHub
   user `1`, `atode-dev-owner`. That is the owner account that the stack
   already makes from `ATODE_OWNER_GITHUB_ID` and its API token. The stack
   puts that ID on the admin list.
3. **The stub is also the GitHub of the web app.** The web app shows
   "Sign in with GitHub" as its second action (#53). Without settings it
   answers 503. With the stub, it signs in as the stack owner, as in
   production for an owner who linked GitHub.
4. **Fixed ports.** The server uses port 8190 for the API and the web app,
   and 8191 for the admin site, the ports of `config/development.yaml`. The
   URLs then stay the same after a restart. `ATODE_DEV_PORT` and
   `ATODE_DEV_ADMIN_PORT` choose other ports, for a second worktree.
5. **A port in use stops the start.** `mise run dev` checks both ports
   before Aspire starts. It names the port and tells how to choose another
   one. It does not pick a free port in silence, because a changed port
   breaks the extension options and the passkey origin.
6. **The passkey check uses Chrome.** A virtual authenticator answers for
   the person, as in the GH53 E2E. A real authenticator stays a manual step.

## Scope and non-goals

In scope: the AppHost, `scripts/dev_stack.py`, a stub GitHub program for the
stack, a stack acceptance test in `e2e/acceptance/`, and
`docs/development.md`.

Not in scope:

- A real GitHub sign-in in the stack (decision 1).
- A change to the web app or the admin app. The server changes only for
  GH48-AC14.
- `mise run verify`, `mise run e2e`, CI, and production. They stay without
  Aspire (GH35-AC8).

## Acceptance criteria

```gherkin
Scenario: GH48-AC1 Build the admin site before server startup
  Given the AppHost defines admin-build
  When the development stack starts
  Then admin-build runs scripts/admin-build.sh and exits
  And the server waits for it and gets ATODE_ADMIN_DIR set to build/admin
```

Proof: script test on `apphost/apphost.mts`; `mise run dev:check` sees
`admin-build` Finished.

```gherkin
Scenario: GH48-AC2 Route local GitHub sign-in to the stub
  Given the AppHost defines a github resource
  When the stack starts
  Then the resource runs the GitHub stub on loopback
  And ATODE_GITHUB_WEB_URL and ATODE_GITHUB_API_URL point to the stub
  And the server receives the stub client ID and secret for both the web app and admin site
```

Proof: script test on `apphost/apphost.mts`; `mise run dev:check` sees
`github` Running.

```gherkin
Scenario: GH48-AC3 Configure the development admin
  Given the AppHost configures the server
  When it supplies the admin list
  Then ATODE_ADMIN_GITHUB_IDS=1 identifies atode-dev-owner
```

Proof: script test.

```gherkin
Scenario: GH48-AC4 Provide a local GitHub identity
  Given the GitHub stub binds only to 127.0.0.1
  When the server requests authorization, token exchange and GET /user
  Then the stub follows the E2E stub rules
  And GET /user returns {"id": 1, "login": "atode-dev-owner"}
```

Proof: Dart unit test.

```gherkin
Scenario: GH48-AC5 Use default development ports
  Given ATODE_DEV_PORT and ATODE_DEV_ADMIN_PORT are unset
  When mise run dev starts the stack
  Then the server URL is http://localhost:8190 and the admin URL is http://localhost:8191

Scenario: GH48-AC5 Override the two ports
  Given ATODE_DEV_PORT=<a> and ATODE_DEV_ADMIN_PORT=<b> are distinct ports from 1024 to 65535
  When I run mise run dev
  Then the server uses <a> and the admin site uses <b>

Scenario: GH48-AC5 Refuse invalid port settings
  Given a port falls outside 1024 to 65535 or both ports are equal
  When I run mise run dev
  Then startup stops with a message naming the variable
```

Proof: script tests of the port reader; `mise run dev:check` starts its two
stacks on the ports that it chooses.

```gherkin
Scenario: GH48-AC6 Explain a port collision
  Given the stack is stopped and one required port is in use
  When I run mise run dev
  Then the command exits with 1 before Aspire starts
  And the message names the port and variable
  And it explains how to stop the other stack or change ports
```

Proof: script test with a listening socket; `mise run dev:check` starts
stack 2 on the ports of stack 1 and sees the message and no second stack.

```gherkin
Scenario: GH48-AC7 Recognize a running stack
  Given the stack is running
  When I run mise run dev again
  Then the port check accepts the stack's own ports
```

Proof: `mise run dev:check`.

```gherkin
Scenario: GH48-AC8 Keep the URLs after a restart
  Given the stack has server and admin URLs
  When I stop and restart the stack
  Then both URLs stay the same
```

Proof: `mise run dev:check`.

```gherkin
Scenario: GH48-AC9 Sign in to the local admin site
  Given the development stack is running
  And the client follows redirects with its cookies
  When the client opens /auth/github/start on the admin port
  Then it receives the admin session cookie
  And GET /admin/api/me returns 200 with the login atode-dev-owner
```

Proof: `mise run dev:check`, over HTTP with no browser.

```gherkin
Scenario: GH48-AC10 Enroll through an invitation
  Given Chrome has a virtual authenticator and the stack is running
  When I sign in to the admin site, create an invite, open it in the web app and create a passkey
  Then the web app shows the new person's links page

Scenario: GH48-AC10 Sign in again with the passkey
  Given the new person signed out after enrollment
  When they sign in with their passkey
  Then the web app shows their links page again
```

Proof: `e2e/acceptance/dev_stack_sign_in_test.dart`,
which `mise run dev:check` runs against stack 1.

```gherkin
Scenario: GH48-AC11 Report both local URLs
  Given the stack is running
  When I run mise run dev:status
  Then it prints the admin URL and server URL
```

Proof: script test of the status lines.

```gherkin
Scenario: GH48-AC12 Keep secrets out of development check output
  Given the development stack is ready
  When I run mise run dev:check
  Then the output hides API tokens, invite links, recovery codes, session cookies and dashboard tokens
```

Proof: the check fails when its evidence file holds one of the secrets
that it knows; the acceptance test prints none of them.

```gherkin
Scenario: GH48-AC14 Restrict the stub to loopback
  Given the server has ATODE_GITHUB_WEB_URL or ATODE_GITHUB_API_URL set
  When a non-loopback request reaches the API or admin port
  Then the server returns 403 before sign-in or any other route
  And requests from 127.0.0.0/8 or ::1 still work
```

Proof: a unit test of the address rule; an HTTP test that calls the server
through a non-loopback address of the computer; `mise run dev:check` does
the same against the stack. Added on 2026-12-13: the coordinator refused a
firewall note as the fix.

```gherkin
Scenario: GH48-AC13 Describe local sign-in
  Given the development stack has a web app and an admin site
  When I read docs/development.md
  Then it explains sign-in to both sites, port settings and the limits of the local stack
```

Proof: review.

## End outputs

- `apphost/apphost.mts` with `admin-build`, `github`, and fixed ports.
- `e2e/bin/dev_github_stub.dart`, the stub GitHub program of the stack.
- `e2e/acceptance/dev_stack_sign_in_test.dart`.
- `scripts/dev_stack.py`: the port reader, the port check, the admin URL in
  `status`, and the new steps of `check`.
- Tests in `scripts/test_dev_stack.py` and `e2e/test/`.
- `docs/development.md`.
- `build/evidence/dev-check-output.txt` from one passing run (not
  committed).

## Validation plan

1. Fail first: the script tests for AC1 to AC3, AC5, AC6, and AC11, and the
   Dart test for AC4.
2. Then the AppHost, the stub program, and the script changes.
3. `mise run verify`.
4. `mise run dev:check` for AC1, AC2, AC5 to AC10, and AC12.
5. By hand: `mise run dev`, then the admin site and the web app in Chrome
   with the stack URLs.

Not verified: a real authenticator (Touch ID or a security key) against the
stack. A real authenticator works on `http://localhost`, but no automated
check uses one.

## Security

- The stub signs in anyone who can reach the admin port as the stack owner.
  Serverpod 3.4.13 binds both servers to `InternetAddress.anyIPv6`, with no
  setting to change it. So a server with a stub GitHub refuses each request
  that does not come from a loopback address (GH48-AC14). This changes the
  server code, so the server changelog gets an `Unreleased` line.
  Production has no stub, so its behavior does not change.
- The stub client ID and secret are fixed test values, the same as in the
  E2E tests. They open nothing outside the stack.
- The stub binds `127.0.0.1` only.
- No new secret goes into the repository or into `build/dev`.

## Risks

- **Port 8190 or 8191 in use by another program.** AC6 gives the message
  and the variables.
- **Aspire and fixed ports.** The stack keeps `isProxied: false`, so the
  server listens on the port itself. `aspire start --isolated` still gives
  Postgres and the dashboard free ports.
