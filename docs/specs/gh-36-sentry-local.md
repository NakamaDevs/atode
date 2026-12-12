# GH-36 spec: a local error view with `sentry local`

Issue: [#36](https://github.com/NakamaDevs/atode/issues/36).
Release: none for the tool, because local development tooling is not a released
component. The server, the web app, and the extension get dev-only code, so
each gets an `Unreleased` changelog line and a release. A production build
must not change behavior (GH36-AC7).

History:

- 2026-12-08: first version, based on Spotlight 4.x.
- 2026-12-08: revised after an owner direction on #36: use `sentry local`
  (Sentry CLI v4), not Spotlight 4.x.
- 2026-12-12: the owner decisions of 2026-12-11 are in. The pin is 4.0.0,
  and its source was read at its tag. The design uses a small envelope
  writer of our own, not the Sentry Dart SDK (see
  [Design change](#design-change-our-own-envelope-writer)).

## Goal

A developer sees the errors of the local server, the local web app, and a
dev build of the extension in one terminal. **No data leaves the machine**,
including the tool's own telemetry, update checks, analytics, and session
replay. There is no Sentry DSN for a cloud project, and production does not
report anywhere.

## Owner decisions (2026-12-11)

Relayed by the coordinator and recorded on #36:

1. **Events are read in the terminal only.** Nobody opens the hosted
   `local.sentry.dev` viewer.
2. **The web app gets a `connect-src` exception for development only.** A
   test proves that production keeps `connect-src 'self'`.
3. **The server sends exceptions only.** Traces stay in Aspire (#35).

## Research

Read on 2026-12-08 at tag `cli@4.7.0`, and again on 2026-12-12 at the pinned
tag `cli@4.0.0`, in [getsentry/toolkit](https://github.com/getsentry/toolkit).
That repository holds Sentry CLI v4. It does not hold the old Rust
`sentry-cli`. Sources are in [Sources](#sources).

### Version and the 7-day rule

| Version | npm publish (UTC) | GitHub release (UTC) | 7 days old at (UTC) |
|---|---|---|---|
| **4.0.0** | 2026-12-04 06:38 | 2026-12-04 06:32 | **2026-12-11 06:38** |
| 4.0.1 | 2026-12-04 08:19 | 2026-12-04 08:10 | 2026-12-11 08:19 |
| 4.7.0 | 2026-12-07 22:36 | 2026-12-07 22:35 | 2026-12-14 22:36 |
| 4.8.0 | 2026-12-10 01:59 | 2026-12-10 01:57 | 2026-12-17 01:59 |

The owner asked for the first v4 release that is 7 or more days old. That is
**4.0.0**. The dates were checked again on 2026-12-12 from
[registry.npmjs.org/sentry](https://registry.npmjs.org/sentry) and the GitHub
releases API.

### What 4.0.0 does (read at `cli@4.0.0`)

- `sentry local` runs `local serve`: an in-memory receiver that prints each
  event in the terminal ("Start the server and tail events").
  `--format json` prints NDJSON. `--port` defaults to **8969**, and `--host`
  to `localhost`. `--open` (open the hosted viewer) defaults to `false`.
- Ingest: `POST /stream`, `POST /api/:projectId/envelope/`, and
  `POST /api/:projectId/envelope`. The ingest takes the content types
  `application/x-sentry-envelope` and **`text/plain`**
  (`receiver-ingest.ts`, lines 196-200). `GET /health` answers `OK`.
- `GET /` redirects to the hosted viewer (`server.ts`, lines 433-437). No
  bundled UI.
- No OTLP endpoint and no MCP server for `local`.
- Telemetry opt-outs, in this order (`lib/telemetry.ts`, lines 140-170):
  `SENTRY_CLI_NO_TELEMETRY=1`, then `DO_NOT_TRACK=1`, then a stored
  preference. The default is **on**.
- Update check opt-out: `SENTRY_CLI_NO_UPDATE_CHECK=1`
  (`lib/version-check.ts`, line 465).

### What could leave the machine

| Path | Default | Turn it off |
|---|---|---|
| The CLI's own errors and usage data, to a DSN at `o1.ingest.us.sentry.io` | On | `SENTRY_CLI_NO_TELEMETRY=1` and `DO_NOT_TRACK=1`. Set them before the first run, so no send cache fills. |
| Update check (npm, GitHub, `release-registry.services.sentry.io`) | On | `SENTRY_CLI_NO_UPDATE_CHECK=1` |
| The hosted viewer at `local.sentry.dev`, which loads Vercel Analytics | Only when a person opens it | No flag. Owner decision 1: never open it. |

### Pointing the parts at it

- **Dart SDK limit.** In `sentry` 10.7.0, the Spotlight transport runs only
  on web, Linux, and Windows, not on the macOS Dart VM
  (`sentry_client.dart`, lines 82-91). An empty DSN turns the SDK off.
- **Browser and extension.** A `text/plain` POST is a "simple" request, so
  a `fetch` with `mode: 'no-cors'` needs no CORS preflight. The receiver
  does not reject an unknown origin. So an extension page or its service
  worker can post an envelope with no new `host_permissions`. The web app's
  CSP still blocks it, so the web app needs owner decision 2.

## Design change: our own envelope writer

The 2026-12-08 spec planned the Sentry Dart SDK. This version writes the
envelopes with a small library of our own, `package:atode_core/sentry_envelope.dart`.

Reasons:

- **No new dependency.** The SDK would be the only new package. Our writer
  uses only the Dart SDK. #35 chose the same path for traces: its OTLP
  exporter is our own code (`src/telemetry/tracing.dart`).
- **No macOS gap.** The SDK's Spotlight transport does nothing on the macOS
  Dart VM. Our writer posts to `/api/0/envelope/` the same way on every
  platform.
- **Exceptions only** (owner decision 3). We need one event type, not
  sessions, traces, or breadcrumbs.
- **A clean production build is easy to prove.** The web app and the
  extension import the writer only behind a compile-time flag, so
  `dart compile js` drops it from release builds.

The library is not exported from `atode_core.dart`. An envelope is three
lines: an envelope header, an item header, and the event JSON. The event has
`event_id`, `timestamp`, `platform`, `level`, `logger`, `tags`, and one
`exception` value with `type`, `value`, and parsed stack frames.

## Scope and non-goals

In scope: the pinned CLI, the `sentry-local` task, the egress test, the
envelope writer, a dev-only reporter in the server, the web app, and the
extension dev build, the dev-only CSP exception, and tests that a production
build has none of it.

Non-goals: a cloud Sentry project; the Sentry SDK; traces in Sentry (owner
decision 3); a viewer UI (owner decision 1); a self-hosted error tracker for
production; OTLP.

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID.

**GH36-AC1. No egress.** Given the pinned CLI with the environment of
`mise run sentry-local`, when it runs for 6 minutes (longer than its
5-minute retry) and receives an envelope, then it makes no DNS lookup and no
connection to any host other than loopback. A second run **without** the
opt-out variables must show a lookup, which proves that the test can see
egress. Proof: `mise run sentry-local:egress` runs the linux-x64 binary in a
`python:3.14.6-trixie` container (pinned by digest; the slim image lacks
`libatomic.so.1`, which the binary needs) with
`--network none`. A logging DNS server on loopback answers every name with a
loopback address and records it, and a TCP listener records every connect.
Its pure logic has script tests in `verify`. The container run is evidence
on #36, because it needs Docker and a download.

**GH36-AC2. Pinned and quarantined.** Given `mise.toml` and `mise.lock`, then
the CLI is `github:getsentry/toolkit` at 4.0.0, with a URL and a SHA-256 for
`linux-x64` and `macos-arm64`, and not the mise `sentry` entry (aqua
`getsentry/sentry-cli`, the v3 tool). The recorded release date is at least
7 days before the pin date. Proof: the GH4-AC1 script test, and a new script
test.

**GH36-AC3. Local only.** Given `mise run sentry-local`, then it runs
`sentry local serve --host 127.0.0.1 --port 8969` (the port can change with
`ATODE_SENTRY_LOCAL_PORT`), with `SENTRY_CLI_NO_TELEMETRY=1`,
`DO_NOT_TRACK=1`, and `SENTRY_CLI_NO_UPDATE_CHECK=1`, never with `--open`.
It hides any output line that names `local.sentry.dev`. Proof: script test.

**GH36-AC4. Server exceptions.** Given the server in the development run mode
with `ATODE_SENTRY_LOCAL=1`, when an endpoint method throws, then one
envelope arrives at `http://127.0.0.1:8969/api/0/envelope/` with the
exception type, the message, the stack frames, and the tags `endpoint` and
`method`. Without the variable, or in any other run mode, the server sends
nothing. Proof: server unit test of the configuration, and an integration
test with a fake receiver.

**GH36-AC5. Web app errors.** Given a dev build of the web app
(`mise run web:build:dev`, which passes `-DATODE_SENTRY_LOCAL=true`), when
the app has an uncaught error, then `sentry local` prints it. Proof: unit
test of the reporter with a fake `fetch`; local E2E by hand, recorded on #36.

**GH36-AC6. Extension errors.** Given a dev build of the extension
(`mise run extension:build:dev`), when the service worker or the popup has
an uncaught error, then `sentry local` prints it. The dev manifest has the
same permissions as the release manifest. Proof: unit test of the reporter;
local E2E by hand, recorded on #36. If an MV3 service worker blocks the
post, record that on #36, and this criterion covers the popup only.

**GH36-AC7. Production is clean.** Given a release build of the web app and
of the extension, then no output file holds `api/0/envelope`, `8969`, or
`sentry_key`. The release extension manifest is unchanged. Proof: script
test over each build, in `verify` through the existing build checks.

**GH36-AC8. Scrubbing.** Given an exception whose message or frames hold an
Atode token (64 hexadecimal characters), a `Bearer` value, a cookie, or a URL
with a query, then the envelope holds none of them. Proof: unit test of the
writer.

**GH36-AC9. Loopback only.** Given the reporter of each part, then it refuses
every receiver URL whose host is not `127.0.0.1`, `localhost`, or `[::1]`.
No Sentry SDK is in any `pubspec.yaml`, and no code outside tests names
`sentry.io`. Proof: unit tests, and a script test that searches the code.

**GH36-AC10. CSP exception.** Given the server in the development run mode
with `ATODE_SENTRY_LOCAL=1`, then the web app's CSP has
`connect-src 'self' http://127.0.0.1:<port>`. In every other case it is the
M10-AC4 policy with `connect-src 'self'`. Proof: server unit test for both
cases.

## End outputs

- This spec.
- `github:getsentry/toolkit` 4.0.0 in `mise.toml` and `mise.lock`, and the
  tasks `sentry-local`, `sentry-local:egress`, `web:build:dev`, and
  `extension:build:dev`.
- `package:atode_core/sentry_envelope.dart`, the server reporter, and the
  dev-only reporters of the web app and the extension.
- `docs/local-debugging.md`: how to start it, how to read events, and why
  not to open the hosted viewer.
- Evidence on #36 and in `build/evidence/`: the AC1 output of both runs, and
  terminal output of a forced error from each part.
- Changelog lines and releases for the server, the web app, and the
  extension.

## Validation plan

1. Fail first: script tests for AC2, AC3, AC7, AC9 and the AC1 logic; Dart
   unit tests for AC4, AC8, AC9, AC10; the AC4 integration test.
2. Make them pass. Run `mise run verify`.
3. Run `mise run sentry-local:egress` (AC1). If the run with the opt-outs
   shows egress, stop and report to the owner.
4. By hand: forced errors from the server, the web app, and the extension
   with `mise run sentry-local` in its own Rex tab (AC4 to AC6).

Not verified automatically: the container run of AC1, and the browser parts
of AC5 and AC6.

## Design notes

- Flags: the server reads `ATODE_SENTRY_LOCAL` and
  `ATODE_SENTRY_LOCAL_PORT` at start, only in the development run mode. The
  web app and the extension read `bool.fromEnvironment('ATODE_SENTRY_LOCAL')`
  and `int.fromEnvironment('ATODE_SENTRY_LOCAL_PORT', defaultValue: 8969)`.
- The receiver URL is `http://127.0.0.1:<port>/api/0/envelope/`. The
  envelope header holds `dsn: http://atode@127.0.0.1:<port>/0`. The key
  `atode` is not a secret.
- Browser posts use `fetch` with `mode: 'no-cors'`, `Content-Type:
  text/plain`, and `keepalive: true`. A failed post is dropped quietly, so a
  developer without `sentry local` running sees no change.
- The server posts with `dart:io` `HttpClient`, at most one post in flight
  for each error, with a 2-second timeout. A failure is written to the log
  once and then ignored.
- Scrubbing happens in the writer, so every part gets it.

## Dependencies and order

- 4.0.0 passed the quarantine on 2026-12-11.
- #35 is on `main`. Its traces stay separate.
- Pushes wait for the owner's history rewrite (coordinator, 2026-12-12).

## Risks

- A later CLI release can change the telemetry or the update check. Each new
  pin repeats AC1.
- An MV3 service worker can drop a `no-cors` post when it stops.
  `keepalive: true` reduces that.
- A dev flag that leaks into production. AC7 and AC10 guard it.
- A 122 MB binary in the mise cache of each machine.

## Sources

- Sentry CLI v4 source at `cli@4.0.0`:
  <https://github.com/getsentry/toolkit/tree/cli%404.0.0>. Files:
  `packages/cli/src/commands/local/index.ts`, `server.ts`,
  `receiver-ingest.ts`, `loopback.ts`, `ui.ts`,
  `packages/cli/src/lib/telemetry.ts`, `version-check.ts`,
  `env-registry.ts`.
- `sentry local` docs: <https://cli.sentry.dev/commands/local/>
- Release assets and digests:
  <https://github.com/getsentry/toolkit/releases/tag/cli%404.0.0>
- npm publish times: <https://registry.npmjs.org/sentry>
- The mise `sentry` entry (v3, not used):
  <https://github.com/jdx/mise/blob/main/registry/sentry.toml>
- sentry-dart 10.7.0: <https://github.com/getsentry/sentry-dart/tree/10.7.0>
- Sentry envelope format: <https://develop.sentry.dev/sdk/data-model/envelopes/>
- Serverpod 3.4.13 diagnostic events:
  <https://github.com/serverpod/serverpod/tree/3.4.13/packages/serverpod/lib/src/server/diagnostic_events>
