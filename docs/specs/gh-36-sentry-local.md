# GH-36 spec: a local error and trace view with `sentry local`

Issue: [#36](https://github.com/NakamaDevs/atode/issues/36).
Release: none for the tool, because local development tooling is not a released
component. If a change touches the server, the web app, or the extension
code, that component gets an `Unreleased` changelog line, and its next
release carries it. A production build must not change behavior
(GH36-AC7).

Revised on 2026-12-08 after an owner direction on #36: use `sentry local`
(Sentry CLI v4), not Spotlight 4.x.

## Goal

A developer sees the errors and traces of the local server, the local web
app, and a dev build of the extension in one local view. **No data leaves the
machine**, including the tool's own telemetry, update checks, analytics, and
session replay. There is no Sentry DSN for a cloud project, and production
does not report anywhere.

## Research

Read on 2026-12-08 from the registry metadata and the source at tag
`cli@4.7.0` of [getsentry/toolkit](https://github.com/getsentry/toolkit),
which holds Sentry CLI v4. It does not hold the old Rust `sentry-cli`. We
installed and ran nothing. Sources are in [Sources](#sources).

### Versions and the 7-day rule

Publish times from the `time` field of
[registry.npmjs.org/sentry](https://registry.npmjs.org/sentry):

| Version | Published (UTC) | 7 days old at (UTC) |
|---|---|---|
| **4.0.0** | 2026-12-04 06:38 | **2026-12-11 06:38** |
| 4.0.1 | 2026-12-04 08:19 | 2026-12-11 08:19 |
| 4.1.0 | 2026-12-05 04:16 | 2026-12-12 04:16 |
| 4.4.0 | 2026-12-05 21:17 | 2026-12-12 21:17 |
| 4.7.0 (latest) | 2026-12-07 22:36 | 2026-12-14 22:36 |

- No v4 release is 7 days old today. **The plan pins the first v4 release
  that is 7 or more days old on the day of the install.** That is 4.0.0 from
  2026-12-11 06:38 UTC, or a later one if the install happens later. Nothing
  is installed before then.
- We read the source of 4.7.0. Before the pin, the implementer reads the
  same files at the pinned tag and records any difference on #36. Spotlight
  5.0.0 forwards to `sentry` >= 4.4.0, so 4.0.0 may lack parts of `local`.
- `sentry` 0.51.0 (2026-11-24) is already eligible and has `local`, but it is
  a pre-v4 line. The owner asked for v4, so the spec does not use it.

### Install and pin

- The standalone binary embeds Node.js. It needs no Node at run time. The
  darwin-arm64 file is about 109 MB. Each GitHub release asset has a SHA-256
  digest. Targets include darwin arm64 and linux x64.
- The mise registry entry `sentry` points to `aqua:getsentry/sentry-cli`,
  the old v3 Rust tool. **Do not use it.** Pin v4 with the `github` backend
  (`github:getsentry/toolkit`, tag `cli@<version>`) and checksums in
  `mise.lock`, as GH4 requires. If the backend cannot handle the `cli@` tag
  prefix, use `npm:sentry`, which needs Node. #35 may add Node anyway. That
  check is the first implementation step.

### What `sentry local` runs

- `sentry local` (or `local serve`) starts an in-memory server. The flags
  are `--port` (default **8969**), `--host` (default `localhost`),
  `--allowed-origin`, `--max-envelopes` (default 500), and `--open`.
  `sentry local run -- <cmd>` starts a command with `SENTRY_SPOTLIGHT` set to
  the server's `/stream` URL.
- Endpoints: `POST /stream` and `POST /api/:projectId/envelope/` take Sentry
  envelopes. `GET /stream` is a server-sent event feed, and `GET /health`
  reports health.
- **No OTLP endpoint and no MCP server.** It takes Sentry envelopes only.
- No login: the docs say "No authentication required".
- CORS allows `http(s)://localhost`, `127.0.0.1`, and `[::1]` on any port,
  the origins in `--allowed-origin`, and `https://local.sentry.dev`.

### What could leave the machine

| Path | Default | Turn it off |
|---|---|---|
| The CLI's own errors and usage data, sent to a hard-coded DSN at `o1.ingest.us.sentry.io` | **On**. The docs say: "The CLI sends usage data and error reports about itself to Sentry." | `SENTRY_CLI_NO_TELEMETRY=1`, or `DO_NOT_TRACK=1`, or `sentry cli defaults telemetry off`. Then the SDK client starts with `enabled: false`, and the cache is deleted. |
| A send cache: while telemetry is on, failed sends are cached (up to 100 envelopes) and sent on later runs. `local` retries every 5 minutes. | On with telemetry | The same opt-out. The variable must be set **before the first run**, or a first run can fill the cache. |
| Update check against npm, GitHub, or `release-registry.services.sentry.io`, about once a day | On | `SENTRY_CLI_NO_UPDATE_CHECK=1` |
| **The viewer UI.** `GET /` redirects to `https://local.sentry.dev`, a hosted page that reads the local stream. That page mounts `@vercel/analytics`, and its URL contains `?url=http://localhost:8969/stream&session=...`. | On whenever a person opens the UI | **No flag.** Do not open the hosted viewer. See the decision below. |

The viewer source has no Sentry browser SDK and no Replay. So the replay
risk of Spotlight 4.12.1 is gone. The analytics risk is new.

### Pointing the SDKs at it

- **Dart server (Serverpod, Dart VM).** In `sentry` 10.7.0 (2026-11-26, the
  newest stable version outside the quarantine), the Spotlight transport runs
  only when `isWeb || isLinux || isWindows` (`sentry_client.dart`, lines
  82-91, tag 10.7.0). 10.8.0-beta.2 has the same code. The Dart SDK does not
  read `SENTRY_SPOTLIGHT`. So on macOS, the server uses the DSN form that the
  `sentry local` docs give for SDKs without Spotlight support: a loopback DSN
  `http://atode@127.0.0.1:8969/0`. It posts to `/api/0/envelope/` on every
  OS. Serverpod 3.4.13 reports exceptions through
  `ExperimentalFeatures(diagnosticEventHandlers: ...)` with `ExceptionEvent`.
  A handler there calls `Sentry.captureException`.
- **Web app (Dart compiled to JS, from #12).** The Dart `sentry` package
  supports web. It uses the same loopback DSN. The server's CSP for static
  files is `connect-src 'self'` (M10-AC4), so it blocks a post to port 8969.
  Two ways out: a dev-only CSP exception, or a same-origin tunnel route on
  the server for development only. See open question 2.
- **Extension (MV3, Dart compiled to JS).** Nothing is documented.
  `--allowed-origin` accepts only http and https values, so
  `chrome-extension://<id>` cannot be listed. The ingest handler does not
  reject an unknown origin. Only the CORS allow header is missing. With
  `host_permissions` for `http://127.0.0.1:8969/*`, an extension page or the
  service worker can post anyway. We read this in the source and did not
  test it. The Dart SDK in an MV3 service worker is not tested upstream.

### Does it add anything over the Aspire dashboard?

The [Aspire spec](gh-35-aspire-dev-stack.md) shows the server's console logs,
and its traces if the owner accepts traces there.

| Need | Aspire dashboard (#35) | `sentry local` |
|---|---|---|
| Server console logs | Yes | No |
| Server traces | Only with new OpenTelemetry code (#35 question 2) | Yes, with the Sentry SDK |
| Server exceptions as structured events: stack trace, request, tags, breadcrumbs | Only as log lines | **Yes** |
| Metrics, resource state | Yes | No |
| Browser errors (web app, extension) | No: Dart-compiled JS sends no OTLP today | **Yes** |
| Error grouping into issues | No | Not confirmed in the local viewer |
| Source maps for dart2js stack traces | No | Not confirmed |
| Data sent to the vendor | Usage data by default, with opt-out variables | Telemetry and update check by default, with opt-out variables. **The hosted viewer has no opt-out.** |

So `sentry local` adds something for the server too: exceptions as
structured events with the request and the stack, through one small
`ExceptionEvent` handler. The server part stays in scope. If #35 adds
OpenTelemetry traces, the Sentry server traces can stay off, and the server
sends exceptions only.

## Decision proposed

1. Pin the first v4 release that is 7 or more days old on the install day
   (4.0.0 at the earliest, from 2026-12-11). Install nothing before then.
2. Run it only through `mise run sentry-local`. The task sets
   `SENTRY_CLI_NO_TELEMETRY=1`, `DO_NOT_TRACK=1`, and
   `SENTRY_CLI_NO_UPDATE_CHECK=1`, and binds `--host 127.0.0.1`.
3. **Do not use the hosted viewer at `local.sentry.dev`.** Read the events in
   the terminal (`sentry local` output, `sentry local event list --json`).
   A locally built viewer from `apps/local` in getsentry/toolkit is a later
   option. It needs its own npm dependencies and its own egress test. This is
   open question 1.
4. Server: send exceptions through the `ExceptionEvent` handler with the
   loopback DSN. Web app and extension: dev builds only, behind a
   compile-time flag.

## Scope and non-goals

In scope: the pinned CLI, the `sentry-local` task, a dev-only Sentry SDK in
the server, the web app, and the extension dev build, the egress test, and
tests that a production build has none of it.

Non-goals: a cloud Sentry project; Spotlight 4.x; a self-hosted error tracker
for production (owner decision, a later issue); OTLP; a locally built viewer
(unless the owner picks it in question 1).

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID.

**GH36-AC1. No egress.** Given the pinned CLI started by
`mise run sentry-local`, when it runs for 6 minutes (longer than the 5-minute
retry), receives one envelope from each SDK, and answers
`sentry local event list --json`, then it opens no connection and makes no
DNS lookup to any host other than loopback. The test also runs the CLI once
**without** the opt-out variables and expects it to fail. That proves the
test can see egress. Proof: script test that runs the CLI in a Linux
container with `--network none` and one published loopback port, and fails
on any outbound connect or DNS lookup in its trace. The macOS run uses a
deny-all egress rule by hand, recorded on #36.

**GH36-AC2. Pinned and quarantined.** Given `mise.toml` and `mise.lock`, then
the CLI is Sentry CLI v4 from getsentry/toolkit, pinned at a version whose
release is at least 7 days older than the commit that adds it, with a URL
and a SHA-256 for `linux-x64` and `macos-arm64`. It is not the mise
`sentry` (aqua `getsentry/sentry-cli`) entry. Proof: the GH4-AC1 script test,
and a new script test that checks the backend and the release date.

**GH36-AC3. Local only.** Given `mise run sentry-local`, then the server
listens on `127.0.0.1:8969` only, and the task environment has
`SENTRY_CLI_NO_TELEMETRY=1`, `DO_NOT_TRACK=1`, and
`SENTRY_CLI_NO_UPDATE_CHECK=1`. The task never prints or opens a
`local.sentry.dev` URL. Proof: script test that reads the task, and `lsof` in
the GH36-AC1 run.

**GH36-AC4. Server exceptions.** Given the server in development mode with
`ATODE_SENTRY_LOCAL=1`, when an endpoint throws a forced error, then
`sentry local event list --json` shows the error with its stack trace and
the endpoint name. Without the variable, or in the production run mode, the
server starts no Sentry client. Proof: server integration test against a
fake envelope receiver, and a local run by hand.

**GH36-AC5. Web app errors.** Given a dev build of the web app
(`ATODE_SENTRY_LOCAL=true` as a compile-time define), when the app throws a
forced error, then the event list shows it. Proof: local E2E that reads
`GET /stream`.

**GH36-AC6. Extension errors.** Given a dev build of the extension with the
same define and `host_permissions` for `http://127.0.0.1:8969/*`, when the
service worker and the popup each throw a forced error, then both show in
the event list. Proof: local E2E with puppeteer, as in `e2e/scenarios/`. If
the Dart SDK does not run in the MV3 service worker, record that on #36, and
this criterion covers the popup only.

**GH36-AC7. Production is clean.** Given a release build of the web app and
of the extension, and the production server image, then they contain no
Sentry DSN, no `127.0.0.1:8969`, and, for the two browser builds, no Sentry
SDK code. The production extension manifest has no `127.0.0.1:8969` host
permission. The server's production CSP still says `connect-src 'self'`.
Proof: script test over the build output, in `verify`.

**GH36-AC8. Scrubbing.** Given the SDK in a dev build, then an event never
holds a URL query, a cookie, an `Authorization` header, or an Atode token.
Proof: unit test of the `beforeSend` scrubber, with a token in each place.

**GH36-AC9. Loopback DSN only.** Given any Sentry client in the code, then
its DSN host is `127.0.0.1` or `localhost`. Proof: unit test of the
configuration, plus a script test that searches the code for `sentry.io`
and `ingest`.

## End outputs

- `docs/specs/gh-36-sentry-local.md` (this file).
- A pinned Sentry CLI v4 in `mise.toml` and `mise.lock`, and a
  `sentry-local` mise task.
- The server `ExceptionEvent` handler, and the dev-only SDK setup in the web
  app and the extension.
- A "Local debugging" page in `docs/`: how to start it, how to read events,
  and why not to open the hosted viewer.
- Evidence on #36: the GH36-AC1 egress output (both runs), and terminal
  output of a forced error from the server, the web app, and the extension.

## Validation plan

1. Wait for the quarantine. On or after 2026-12-11 06:38 UTC, pick the newest
   v4 release that is 7 or more days old. Read `telemetry.ts`,
   `version-check.ts`, `commands/local/server.ts`, and
   `allowed-origins.ts` at its tag. Record any change against this spec.
2. Fail first: GH36-AC2, AC3, AC7, and AC9 as script tests. They fail before
   the pin and the task exist.
3. GH36-AC1 runs the CLI without the opt-outs first and must see egress, then
   with them and must see none. If the second run sees egress, stop and
   report to the owner.
4. GH36-AC8 and the AC4 integration test fail first, then the server handler
   and the scrubber.
5. Local E2E for AC5 and AC6.

Not verified automatically: the macOS egress run, and the parts of AC4 to AC6
that run by hand.

## Design notes

- Compile-time flags (`bool.fromEnvironment('ATODE_SENTRY_LOCAL')`) let
  `dart compile js` drop the SDK from release builds. That makes AC7
  testable.
- The server reads `ATODE_SENTRY_LOCAL` at start, and only in the
  development run mode. The DSN is a constant with a loopback host.
- With no DSN, the Dart SDK is off. An empty DSN closes it. So the loopback
  DSN is required, and it is not a secret.
- If the web app needs a CSP change (open question 2), it applies only when
  the run mode is `development` and `ATODE_SENTRY_LOCAL=1`. A server unit
  test covers both modes.
- The send cache: make sure the opt-out variables are set in the task, so the
  first run never fills a cache.

## Dependencies and order

- The pin waits until 2026-12-11 06:38 UTC at the earliest.
- #12 (web app) must be on `main` for AC5.
- #35: if it adds Node, `npm:sentry` becomes a fallback install route. If it
  adds OpenTelemetry traces, the server sends only exceptions to Sentry.

## Risks

- A later v4 release can change the telemetry or the update check. The pin,
  the quarantine, and the AC1 rerun on each update cover this.
- 4.0.0 may lack `local` features that 4.7.0 has. Validation step 1 checks.
- The terminal view is less comfortable than a web UI. That is the price of
  the egress rule until a local viewer exists.
- Dart-compiled JS in an MV3 service worker may not run the SDK.
- A dev CSP change or host permission that leaks into production. AC7 guards
  it.
- A 109 MB binary in the mise cache of each machine.

## Open questions for the owner

1. **How to view events?** (a) Terminal only, with no hosted viewer;
   (b) build the `apps/local` viewer from getsentry/toolkit and serve it on
   loopback, with its own pinned npm dependencies and its own egress test;
   (c) allow the hosted `local.sentry.dev` viewer, which sends page views to
   Vercel Analytics and puts the local stream URL in the page URL. I
   recommend (a) now and (b) as a follow-up issue if the terminal view is
   too hard to use. Not (c): it breaks the rule.
2. **How does the web app reach port 8969 under its CSP?** (a) A dev-only CSP
   exception for `http://127.0.0.1:8969`; (b) a dev-only same-origin tunnel
   route on the server that forwards envelopes to 8969. I recommend (a). It
   is smaller, and AC7 proves that production keeps `connect-src 'self'`.
3. **Server traces in Sentry too, or exceptions only?** (a) Exceptions only,
   and traces come from Aspire (#35); (b) exceptions and traces in Sentry.
   I recommend (a), so each signal has one home.

## Sources

- Sentry CLI v4 source, tag `cli@4.7.0`:
  <https://github.com/getsentry/toolkit/releases/tag/cli%404.7.0>.
  Files: `apps/cli-docs/src/fragments/commands/local.md` (published as
  <https://cli.sentry.dev/commands/local/>),
  `apps/cli-docs/src/content/docs/migrating-from-spotlight.md`,
  `apps/cli-docs/src/fragments/configuration.md` (Telemetry),
  `packages/cli/src/lib/telemetry.ts`, `constants.ts`, `version-check.ts`,
  `packages/cli/src/commands/local/server.ts`, `allowed-origins.ts`,
  `run.ts`, `apps/local/src/main.tsx`, `apps/local/README.md`.
- npm publish times: <https://registry.npmjs.org/sentry>
- The mise `sentry` entry (v3, not used):
  <https://github.com/jdx/mise/blob/main/registry/sentry.toml>
- sentry-dart 10.7.0: <https://pub.dev/packages/sentry>,
  <https://github.com/getsentry/sentry-dart/tree/10.7.0>
  (`packages/dart/lib/src/sentry_client.dart`,
  `lib/src/spotlight/spotlight.dart`)
- Spotlight end of life:
  <https://github.com/getsentry/spotlight/blob/main/README.md>
- Serverpod 3.4.13 diagnostic events:
  <https://github.com/serverpod/serverpod/tree/3.4.13/packages/serverpod/lib/src/server/diagnostic_events>
