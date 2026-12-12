# Local debugging with `sentry local`

`sentry local` shows the uncaught errors of the local server, a development
web app, and a development extension in one terminal. Nothing leaves the
machine. Spec: [GH-36](specs/gh-36-sentry-local.md). Issue:
[#36](https://github.com/NakamaDevs/atode/issues/36).

The owner decided on 2026-12-11:

1. Read events in the terminal only. Do not open the hosted viewer at
   `local.sentry.dev`. It loads analytics from a third party.
2. The web app's CSP allows the receiver only in development.
3. The server sends exceptions only. Traces go to the Aspire dashboard
   ([development.md](development.md)).

## Start it

```sh
mise install              # once: Sentry CLI 4.0.0, about 120 MB
mise run sentry-local     # leave it open in its own Rex tab
```

The task starts `sentry local serve --host 127.0.0.1 --port 8969` with
`SENTRY_CLI_NO_TELEMETRY=1`, `DO_NOT_TRACK=1`, and
`SENTRY_CLI_NO_UPDATE_CHECK=1`. Without these variables the CLI sends its
own usage data to Sentry and checks for updates (see the egress check
below). The task hides every line that names `local.sentry.dev`.
`ATODE_SENTRY_LOCAL_PORT` changes the port.

Each event prints one line. This line is from the egress check's test
event:

```text
05:57:50 [ERROR]   [SERVER]  ProbeError: GH36 egress probe [logger:gh36_egress]
```

## Send errors to it

| Part | How | Logger |
|---|---|---|
| Server | Run it in the development run mode with `ATODE_SENTRY_LOCAL=1` | `atode_server` |
| Web app | `mise run web:build:dev` writes `build/web-dev/`. Serve it with `ATODE_WEB_DIR=build/web-dev` and `ATODE_SENTRY_LOCAL=1`. | `atode_web` |
| Extension | `mise run extension:build:dev` writes `build/extension-dev/`. Load that folder unpacked in Chrome. | `atode_extension_worker`, `atode_extension_popup`, `atode_extension_options` |

For a port other than 8969, set `ATODE_SENTRY_LOCAL_PORT` for the server and
for both dev builds: the browser builds have the port compiled in.

What an event holds: the exception type, the message, the stack frames, and,
for the server, the endpoint, method, and path. The writer removes Atode
tokens, bearer values, cookies, and URL queries. An event never holds a
request header, a cookie, or a body. The server does not report a refused
token or session (401, 403).

The browser parts post with `fetch` in `no-cors` mode as `text/plain`, so
the extension needs no new permission. A post that fails is dropped: a
development build works the same when `sentry local` is not running.

## Release builds stay clean

The defines `ATODE_SENTRY_LOCAL` and `ATODE_SENTRY_LOCAL_PORT` are compile-time
constants. A release build has them off, so dart2js leaves the reporter out.
`scripts/web-build.sh` and `scripts/extension_build.py check` fail a release
build that holds the reporter. Only `scripts/web-build.sh --dev` makes a dev web
build: the server's `ATODE_SENTRY_LOCAL=1` does not, so a shell that
exports it still makes a checked release build. In production the server's CSP keeps
`connect-src 'self'`, and the server sends nothing.

## Checks

| Task | What it proves | Output |
|---|---|---|
| `mise run sentry-local:egress` | GH36-AC1. The linux-x64 binary runs twice in a container with no network. With the CLI defaults it looks up `o1.ingest.us.sentry.io`, `api.github.com`, and `release-registry.services.sentry.io`. With the three opt-outs it looks up nothing and connects nowhere, and it still prints the test event. Needs Docker. | `build/evidence/sentry-local-egress.txt` |
| `mise run acceptance:sentry-local` | GH36-AC4 to AC6. A real `sentry local`, a development server, the dev web app, and the dev extension in headless Chrome. One forced error in each part arrives. Port 8969 must be free. | `build/evidence/sentry-local-check.txt` |

Neither task is in `verify` or CI.

## Update the CLI

Pick the newest v4 release that is at least 7 days old. Read
`packages/cli/src/lib/telemetry.ts`, `lib/version-check.ts`, and
`commands/local/server.ts` at its tag in
[getsentry/toolkit](https://github.com/getsentry/toolkit). Change the
version in `mise.toml` and the constants in `scripts/sentry_local.py`, run
`mise run tools:lock`, and run `mise run sentry-local:egress` again.
