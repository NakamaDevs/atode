# GH-36 spec: local error and trace view with Sentry Spotlight

Issue: [#36](https://github.com/NakamaDevs/atode/issues/36).
Release: none while it is dev-only tooling. If a change touches the server,
the web app, or the extension code, that component gets an `Unreleased`
changelog line and its next release carries it. A production build must not
change behavior (GH36-AC5).

## Goal

A developer sees the errors and traces of the local server, the local web
app, and a dev build of the extension in one local UI. **No data leaves the
machine.** There is no Sentry DSN for a cloud project, and production does
not report anywhere.

## Research findings that change the plan

Read on 2026-12-08 from the release tags and the registries. Every fact has a
source in [Sources](#sources).

1. **Spotlight 4.x is end of life.** Since 2026-12-05 the Spotlight README
   says "Spotlight has moved to `sentry local` in Sentry CLI v4. Spotlight 4.x
   gets no more updates." `@spotlightjs/spotlight` 5.0.0 (2026-12-06) is
   deprecated and only forwards to the `sentry` CLI >= 4.4.0. The `sentry` CLI
   4.0.0 came out on 2026-12-04. Both are inside the 7-day quarantine until
   about 2026-12-11.
2. **Spotlight 4.12.1 sends its own telemetry to Sentry's cloud.** 4.12.1
   (2026-10-26) is the newest version outside the quarantine. Its npm and
   binary builds start `@sentry/node` with a hard-coded DSN
   (`o1.ingest.us.sentry.io`), with `tracesSampleRate: 1` and logs on. The web
   UI calls `Sentry.init` with the same DSN and records Session Replay for 1%
   of sessions and every session with an error. We found no opt-out flag.
   **This breaks the "no data leaves the machine" rule of the issue.**
3. **Spotlight takes only Sentry envelopes, not OpenTelemetry.** Its server
   accepts `POST /stream` and `POST /api/:id/envelope`. It has no OTLP
   endpoint. The default port is 8969, and the UI is at
   `http://localhost:8969/`.
4. **The Dart SDK (`sentry` 10.7.0, 2026-11-26) has a Spotlight option, with
   limits.** `options.spotlight = Spotlight(enabled: true)` exists since 7.15.0.
   But in 10.7.0 the Dart-layer Spotlight transport runs only on web, Linux,
   and Windows, not on the macOS Dart VM. The owner develops on macOS. A null
   DSN throws, and an empty DSN turns the SDK off. A local dummy DSN such as
   `http://key@localhost:8969/0` would send envelopes to the sidecar's
   `/api/0/envelope/` route on every OS. That is not tested.
5. **No Serverpod integration exists.** Neither sentry-dart nor pub.dev has
   one. We would hook Serverpod's error path ourselves.
6. **The browser SDK works without a DSN.** `@sentry/browser` 11.21.0
   (2026-11-30) has `spotlightBrowserIntegration`, which works with no DSN.
   Sentry's guide for browser extensions says not to use `Sentry.init()`.
   Use a `BrowserClient` with its own `Scope`. The guide has no MV3 service
   worker example. Atode's extension and web app are Dart compiled to JS, so
   the Dart `sentry` package (web support) is the more natural choice than a
   JS SDK.
7. **The web app's CSP blocks it.** The server sends
   `connect-src 'self'` for every static answer (`web_files.dart`, M10-AC4).
   A browser SDK cannot post to `http://localhost:8969` unless a dev-only CSP
   allows it. The extension needs `-A chrome-extension://<id>` on the sidecar
   for CORS.

## Does Spotlight overlap the Aspire dashboard?

Partly. The [Aspire spec](gh-35-aspire-dev-stack.md) sends the server's
OpenTelemetry logs, traces, and metrics to the Aspire dashboard, with the
state of each resource.

| Need | Aspire dashboard (#35) | Spotlight |
|---|---|---|
| Server logs | Yes (OTLP, and stdout of each resource) | Only through a Sentry SDK |
| Server traces | Yes (OTLP) | Yes (Sentry envelopes) |
| Metrics | Yes | No |
| Resource state, start and stop | Yes | No |
| Grouped errors with stack traces | Errors show as log or span events, not grouped | Yes. This is its main value. |
| Browser errors (web app, extension) | Only if the browser sends OTLP, which Dart-compiled JS cannot do today | Yes, through the Sentry SDK |
| Usage data sent to the vendor | Yes by default; `ASPIRE_CLI_TELEMETRY_OPTOUT` and `ASPIRE_DASHBOARD_TELEMETRY_OPTOUT` turn it off | **Yes in 4.12.1, with no opt-out** (finding 2) |

Neither project documents an integration with the other. So Spotlight adds
value only for grouped errors, mostly in the browser parts. For the server,
Aspire covers logs and traces, and it needs no Sentry SDK.

## Decision proposed

Do not ship Spotlight 4.12.1. Split the work:

- **Server:** use the Aspire dashboard (#35) for logs and traces. Add no Sentry
  SDK to the server now.
- **Browser parts (web app, extension):** wait for `sentry local` (Sentry CLI
  v4) to leave the quarantine. Then check it, with a test, for egress to
  Sentry's cloud. Adopt it only if it sends nothing, or if an opt-out turns
  every send off.

The criteria below describe the browser part. They apply once the owner
agrees and the gate GH36-AC1 passes.

## Scope and non-goals

In scope: a pinned local viewer (`sentry local` or a later Spotlight), a
`mise run spotlight` task, a dev-only Sentry SDK in the web app and the
extension's dev build, and tests that a production build has none of it.

Non-goals: a cloud Sentry project; a self-hosted error tracker for production
(owner decision, a later issue); the server SDK (Aspire covers it); OTLP from
the browser.

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID.

**GH36-AC1. No egress.** Given the pinned viewer, when it runs for 2 minutes,
receives a test envelope, and serves its UI to a headless Chrome, then it
opens no connection to any host other than loopback. Proof: script test that
runs the viewer in a Docker container with `--network none` plus a published
loopback port, or on macOS under a deny-all egress rule, and fails on any DNS
lookup or outbound connect it sees. This gate decides the tool. Spotlight
4.12.1 fails it by design (finding 2).

**GH36-AC2.** Given `mise run spotlight`, then the pinned viewer starts on
`127.0.0.1:8969`, not on all interfaces, and the task prints the UI URL.
Proof: script test that checks the listen address with `lsof`.

**GH36-AC3.** Given a dev build of the web app (`ATODE_SPOTLIGHT=1` at build
time), when the app throws a forced error, then the error and its trace show
in the viewer. Proof: local E2E that reads the viewer's `GET /stream` feed.

**GH36-AC4.** Given a dev build of the extension with the same flag, when
the service worker and the popup each throw a forced error, then both show in
the viewer. Proof: local E2E with puppeteer, as in `e2e/scenarios/`.

**GH36-AC5. Production is clean.** Given a release build of the web app and
of the extension (`mise run extension:zip`, the web build of #12), then the
output contains no Sentry SDK code, no `localhost:8969`, and no DSN. The
server's CSP for production still says `connect-src 'self'`. Proof: script
test over the build output, in `verify`.

**GH36-AC6.** Given the dev flag, then the server's static CSP adds
`http://localhost:8969` to `connect-src` only when `ATODE_SPOTLIGHT=1` is set
in its environment and the run mode is `development`. Proof: server unit test
for both modes.

**GH36-AC7.** Given the SDK in a dev build, then it never sends a request
URL query, a cookie, an `Authorization` header, or an Atode token. Proof:
unit test of the `beforeSend` scrubber with a token in each place.

## End outputs

- `docs/specs/gh-36-spotlight-local.md` (this file).
- A `spotlight` mise task and a pinned viewer in `mise.toml` and `mise.lock`.
- `docs/` page "Local debugging" with the run steps.
- Evidence on #36: the GH36-AC1 egress run, and screenshots of a forced web
  and extension error in the viewer.

## Validation plan

1. Fail first: GH36-AC1 against Spotlight 4.12.1. It must fail (it calls
   `o1.ingest.us.sentry.io`). This proves the test can see egress.
2. Pin the candidate (`sentry local`) after its quarantine. Run GH36-AC1. Stop
   and report to the owner if it fails.
3. Write GH36-AC5 to AC7 as failing tests, then the dev wiring.
4. Run the local E2E for AC3 and AC4.

Not verified automatically: the screenshots. The Dart SDK in an MV3 service
worker is untested upstream, so AC4 may show that it does not work.

## Design notes

- The SDK starts only behind a compile-time flag
  (`const bool.fromEnvironment('ATODE_SPOTLIGHT')`), so `dart compile js`
  removes the code from release builds. This is what makes AC5 testable.
- With no DSN the Dart SDK is off (finding 4). For web the Spotlight
  transport runs, but `Sentry.init` still needs a DSN that is not empty. Use a
  loopback dummy DSN (`http://atode@127.0.0.1:8969/0`) and never a real one.
  A test checks that the DSN host is loopback.
- Sample rate 1.0 in dev only. Scrub per GH36-AC7.
- The sidecar's CORS needs the extension's dev ID
  (`-A chrome-extension://<id>`). The dev build has a fixed key, so the ID is
  stable.

## Dependencies and order

- #35 first: it covers the server, and it decides whether Spotlight is still
  worth the browser work.
- #12 (web app) must be on `main` for AC3 and AC6.
- `sentry` CLI v4 quarantine ends about 2026-12-11.

## Risks

- `sentry local` may also report to Sentry with no opt-out. Then the browser
  part stops, and the issue closes with "not adopted".
- Dart-compiled JS in an MV3 service worker may not run the SDK.
- A dev CSP change that leaks into production. AC5 and AC6 guard it.

## Open questions for the owner

1. **Accept the split (Aspire for the server, Spotlight only for the browser
   parts, after an egress test)?** Options: (a) the split; (b) drop #36 and
   rely on Aspire and the browser DevTools; (c) use Spotlight 4.12.1 with
   egress blocked by a firewall rule. Recommendation: (a). If `sentry local`
   fails the egress gate, fall back to (b). Not (c): a firewall rule on each
   developer machine is easy to forget.
2. **Is a third-party tool that reports its own crashes to its vendor
   acceptable, if it sends no Atode data?** Recommendation: no, keep the
   issue's rule strict, because Session Replay can capture Atode data on the
   screen.

## Sources

- Spotlight README and the move to `sentry local`:
  <https://github.com/getsentry/spotlight/blob/main/README.md>
- Spotlight 4.12.1 release:
  <https://github.com/getsentry/spotlight/releases/tag/%40spotlightjs%2Fspotlight%404.12.1>,
  source files `packages/spotlight/src/instrument.ts`,
  `sentry-config.ts`, `ui/lib/instrumentation.ts`,
  `server/routes/index.ts`, `server/utils/cors.ts`
- npm registry: <https://registry.npmjs.org/@spotlightjs/spotlight>,
  <https://registry.npmjs.org/sentry>,
  <https://registry.npmjs.org/@sentry/browser>
- `sentry local`: <https://cli.sentry.dev/commands/local/>
- sentry-dart 10.7.0: <https://github.com/getsentry/sentry-dart/tree/10.7.0>
  (`packages/dart/lib/src/spotlight/`, `sentry.dart`), pub.dev
  <https://pub.dev/packages/sentry>
- Dart options: <https://docs.sentry.io/platforms/dart/configuration/options/>
- Browser extensions guide:
  <https://docs.sentry.io/platforms/javascript/best-practices/shared-environments/>
