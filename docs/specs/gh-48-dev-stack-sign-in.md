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

**GH48-AC1.** Given the AppHost, then it has an `admin-build` resource that
runs `scripts/admin-build.sh` and ends, and the server waits for it and gets
`ATODE_ADMIN_DIR` set to `build/admin`. Proof: script test on
`apphost/apphost.mts`; `mise run dev:check` sees `admin-build` Finished.

**GH48-AC2.** Given the AppHost, then it has a `github` resource that runs
the stub GitHub on the loopback interface, and the server gets
`ATODE_GITHUB_WEB_URL` and `ATODE_GITHUB_API_URL` set to the stub URL, and
the stub client ID and secret for both the web app and the admin site. Proof:
script test on `apphost/apphost.mts`; `mise run dev:check` sees `github`
Running.

**GH48-AC3.** Given the AppHost, then the server gets
`ATODE_ADMIN_GITHUB_IDS=1`, the GitHub ID of `atode-dev-owner`. Proof:
script test.

**GH48-AC4.** Given the stub GitHub program, when the server asks it, then
it plays the authorize page, the token exchange, and `GET /user` with the
same rules as the E2E stub, and `GET /user` returns `{"id": 1, "login":
"atode-dev-owner"}`. It binds `127.0.0.1` only. Proof: Dart unit test.

**GH48-AC5.** Given no `ATODE_DEV_PORT` and no `ATODE_DEV_ADMIN_PORT`, when
`mise run dev` starts the stack, then the server URL is
`http://localhost:8190` and the admin URL is `http://localhost:8191`. Given
`ATODE_DEV_PORT=<a>` and `ATODE_DEV_ADMIN_PORT=<b>`, then the stack uses
`<a>` and `<b>`. A value that is not a port from 1024 to 65535, or two equal
ports, stops the start with a message that names the variable. Proof: script
tests of the port reader; `mise run dev:check` starts its two stacks on the
ports that it chooses.

**GH48-AC6.** Given a port of the stack is in use, when `mise run dev`
starts a stack that does not run, then it ends with 1 before Aspire starts.
The message names the port and its variable, and tells how to stop the other
stack or choose another port. No Aspire stack starts. Proof: script test with
a listening socket; `mise run dev:check` starts stack 2 on the ports of
stack 1 and sees the message and no second stack.

**GH48-AC7.** Given a stack that runs, when `mise run dev` runs again, then
the port check does not refuse the ports of the stack itself. Proof:
`mise run dev:check`.

**GH48-AC8.** Given a stack, when it stops and starts again, then the server
URL and the admin URL stay the same. Proof: `mise run dev:check`.

**GH48-AC9.** Given a stack, when a client opens `/auth/github/start` on the
admin port and follows the redirects with its cookies, then it gets the admin
session cookie, and `GET /admin/api/me` answers 200 with the login
`atode-dev-owner`. Proof: `mise run dev:check`, over HTTP with no browser.

**GH48-AC10.** Given a stack, when Chrome with a virtual authenticator signs
in to the admin site, makes an invite, opens the invite in the web app, and
makes a passkey, then the web app shows the links page of the new person.
When the person signs out and signs in with the passkey, the web app shows
the links page again. Proof: `e2e/acceptance/dev_stack_sign_in_test.dart`,
which `mise run dev:check` runs against stack 1.

**GH48-AC11.** Given `mise run dev:status`, then it prints the admin URL as
well as the server URL. Proof: script test of the status lines.

**GH48-AC12.** Given the output of `mise run dev:check`, then it holds no
API token, invite link, recovery code, session cookie, or dashboard login
token. Proof: the check fails when its evidence file holds one of the secrets
that it knows; the acceptance test prints none of them.

**GH48-AC14.** Given a server with a stub GitHub (`ATODE_GITHUB_WEB_URL` or
`ATODE_GITHUB_API_URL` set), when a request comes from an address that is
not a loopback address, then the server answers 403 on the API port and on
the admin port, before the sign-in or any other route. A request from
`127.0.0.0/8` or `::1` works as before. Proof: a unit test of the address
rule; an HTTP test that calls the server through a non-loopback address of
the computer; `mise run dev:check` does the same against the stack. Added on
2026-12-13: the coordinator refused a firewall note as the fix.

**GH48-AC13.** Given `docs/development.md`, then it tells how to sign in to
the admin site and to the web app of the stack, how the ports work, and the
limits below. Proof: review.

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
