# GH-35 spec: Aspire for the local development stack

Issue: [#35](https://github.com/NakamaDevs/atode/issues/35).
Release: none. Local development tooling is not a released component. If the
server gets OpenTelemetry code (GH35-AC6), the server's `Unreleased` changelog
gets a line, and its next release carries it.

## Goal

One command, `mise run dev`, starts Atode's local stack: Postgres, the
Serverpod server, and the web app build that the server serves. One local
dashboard shows the state, logs, and traces of each part. Two worktrees can
run the stack at the same time without port or data collisions. `verify`,
`mise run e2e`, and production do not need Aspire.

## Research

Read on 2026-12-08. Sources are in [Sources](#sources).

### Version

- **Aspire 17.0.0**, released 2026-11-17 (NuGet `Aspire.Cli` 17.0.0 on
  2026-11-18). It is outside the 7-day quarantine. 17.0.1 (2026-12-03) is
  not.
- mise can pin the CLI: the mise registry entry for `aspire` is
  `github:microsoft/aspire`, and the release ships
  `aspire-cli-osx-arm64-17.0.0.tar.gz` and a Linux build, each with a
  `.sha512` file. So `aspire = "17.0.0"` goes in `[tools]`, and `mise.lock`
  gets a URL and a checksum for both `lockfile_platforms`.
- The CLI ships as a bundle: a Native AOT CLI, a self-contained AppHost
  server with its own .NET runtime, a Native AOT dashboard, and DCP (the
  process and container orchestrator). The bundle spec says a TypeScript
  AppHost needs no global .NET SDK. That spec is marked "Draft".

### AppHost language options

| Option | Status in 17.0 | What it adds to the repository |
|---|---|---|
| **TypeScript** (`apphost.mts`) | Stable since 13.4 (2026-06-01): "TypeScript AppHosts are now fully supported alongside C#." | Node 20.19+, 22.13+, or 24+ and a package manager, pinned in `mise.toml`. An npm lockfile for the AppHost's packages. No .NET SDK. |
| **C# file-based** (`apphost.cs`) | Supported. Needs the Aspire CLI bundle (ASPIRE013). | The .NET 10 SDK, pinned in `mise.toml`, plus NuGet packages. |
| **C# project** | Supported. `Aspire.AppHost.Sdk` is deprecated in 17.0. | Same as file-based, plus a `.csproj`. |
| Python, Java, Rust | Experimental, behind flags | Not for us. |
| Go | Preview | Not for us. |

The repository has no .NET and no Node today. Both choices add one runtime.
Node is smaller to pin and is already common in agent tooling. The C# option
adds a .NET 10 SDK of several hundred megabytes for one file.

**Recommendation: a TypeScript AppHost**, with Node pinned through mise and a
committed lockfile, every package at least 7 days old. This is open question 1.

### How the Dart parts run

Aspire runs the server as an **executable**, not a container:
`addExecutable("server", "dart", "packages/atode_server", ["run",
"bin/main.dart", "--mode", "development", "--apply-migrations"])`. A
container (`addDockerfile` on `deploy/Dockerfile`) would rebuild an AOT image
on each change. That is slow, and the deploy already covers the image.

Serverpod reads its settings from environment variables, which the E2E
harness already uses (`SERVERPOD_DATABASE_NAME`,
`SERVERPOD_API_SERVER_PORT`, `SERVERPOD_API_SERVER_PUBLIC_PORT`). Aspire
injects each Postgres property as a variable (`<DB>_HOST`, `_PORT`,
`_USERNAME`, `_PASSWORD`, `_DATABASENAME`), and `withEnvironment` maps them
to the Serverpod names. No connection-string parser is needed.

The web app (#12, `apps/web`) is static files from `dart compile js`, served
by the server from `ATODE_WEB_DIR`. Aspire runs the web build as a second
executable that ends. The server waits for it to complete.

### Postgres

`addPostgres` with `withImageTag` pinned to the same image as
`scripts/server-db-up.sh` (`postgres:17.12-alpine`, by digest with
`withImageSHA256`). Aspire's default is Postgres 18.6. We keep 17.12 to
match the server tests.

### Parallel worktrees

`aspire run --isolated` (and `aspire start --isolated`) gives "randomized
ports and isolated user secrets, allowing copies of the same AppHost in
different directories, such as separate Git worktrees, to run
simultaneously". Without `--isolated`, the dashboard and OTLP ports are fixed
in the launch profile, so two worktrees collide. We did not confirm that
`--isolated` also gives separate volume names.

### Logs and traces in the dashboard

- The dashboard shows the console output of every resource without any SDK.
  So server logs work from day one.
- **Serverpod 3.4.13 has no OpenTelemetry.** Serverpod issue #5003 ("Add
  OpenTelemetry metrics export") is open. 3.4.13 has only an experimental
  `diagnosticEventHandlers` hook with one event type, `ExceptionEvent`.
- **Dart OpenTelemetry SDKs:** `dartastic_opentelemetry` 0.12.0
  (2026-10-11) has traces, metrics, and logs, with OTLP HTTP/protobuf and
  gRPC span exporters, and reads the `OTEL_EXPORTER_OTLP_*` variables. It is
  pre-1.0. `opentelemetry_wk` 0.18.11 (Workiva, 2026-10-08) has traces only
  (metrics alpha, logs not done).
- Aspire injects `OTEL_EXPORTER_OTLP_ENDPOINT`, `_PROTOCOL`, `_HEADERS` (the
  API key), and `OTEL_SERVICE_NAME` into an executable only after
  `withOtlpExporter()`. gRPC is the default. The dashboard accepts OTLP/HTTP,
  but an AppHost does not turn that endpoint on by default
  (`ASPIRE_DASHBOARD_OTLP_HTTP_ENDPOINT_URL`). The endpoints use HTTPS with
  the Aspire dev certificate, so the Dart exporter must trust it.

So traces need our own Relic middleware that opens a span for each request
with `dartastic_opentelemetry`. That is new server code and a new pre-1.0
dependency. This is open question 2.

### Telemetry to Microsoft

The Aspire CLI and, from 17.0, the dashboard send usage data to Microsoft by
default. `ASPIRE_CLI_TELEMETRY_OPTOUT=true` and
`ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true` turn it off. The `dev` task sets
both (GH35-AC3).

### Production

Production stays Docker Compose on exe.dev (`deploy/compose.yaml`), deployed
with `mise run deploy`. Aspire can publish to Docker Compose, but our compose
file has hand-made security choices (loopback port, Chainguard images, env
files that the owner writes). A generated file would lose them. No change.

## Scope and non-goals

In scope: the AppHost, the pinned CLI and runtime, `mise run dev`, the
Postgres resource, the server and web build resources, console logs in the
dashboard, the extension's dev build pointing at the local server, and the
docs page.

Non-goals: Aspire in `verify`, in CI, or in `mise run e2e`; Aspire deploy or
publish; metrics; a production OpenTelemetry collector; the admin site (#13)
until it exists.

## Acceptance criteria

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID.

**GH35-AC1.** Given `mise.toml` and `mise.lock`, then the Aspire CLI is
pinned at 17.0.0 and the AppHost runtime (Node or .NET, per question 1) at a
version at least 7 days old, each with a URL and a checksum for `linux-x64`
and `macos-arm64`. Proof: the GH4-AC1 script test, which already checks every
tool.

**GH35-AC2.** Given `mise run dev`, then it runs `aspire start --isolated`
for the AppHost, and the dashboard shows the resources `postgres`, `atode`
(the database), `web-build`, and `server`, each `Running` or, for
`web-build`, `Finished`. Proof: local run; `aspire describe` output on #35.

**GH35-AC3.** Given `mise run dev`, then `ASPIRE_CLI_TELEMETRY_OPTOUT=true`
and `ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true` are set for the CLI, the
AppHost, and the dashboard. Proof: script test that reads the task, and a
manual check of the dashboard environment in `aspire describe`.

**GH35-AC4.** Given the Postgres resource, then its image is
`postgres:17.12-alpine` pinned by the same digest as
`scripts/server-db-up.sh`. Proof: script test that compares the two files.

**GH35-AC5.** Given two worktrees, when `mise run dev` runs in both, then
both stacks start, with different host ports for Postgres, the server, and
the dashboard. A link saved in one stack does not show in the other. Proof:
local run by hand, recorded on #35.

**GH35-AC6.** Given the server under Aspire, then its console log shows in
the dashboard. If the owner accepts traces (question 2), then a request to
`link.list` shows as a trace with the endpoint and method name, and no token,
cookie, or URL query in any attribute. Proof: local run with a screenshot;
for the trace attributes, a server unit test of the middleware.

**GH35-AC7.** Given the stack, when the extension's dev build has the
server URL from the dashboard in its options and saves a link, then the link
shows in the web app of that stack. Proof: local run by hand, with
screenshots on #35.

**GH35-AC8.** Given a checkout with no Aspire CLI and no Node or .NET, then
`mise run verify` and `mise run e2e` still pass. Proof: `verify` keeps no
`aspire` step (script test over `mise.toml`), and one `verify` run with the
tools hidden from `PATH`.

**GH35-AC9.** Given `mise run dev` stops (Ctrl-C or `aspire stop`), then the
server process and the Postgres container stop, and no Atode process stays.
Proof: local run; `ps` and `docker ps` output on #35.

## End outputs

- `apphost/` with the AppHost file (`apphost.mts` or `apphost.cs`) and its
  lockfile.
- `mise.toml` and `mise.lock` entries for the Aspire CLI and the runtime.
- A `dev` mise task (POSIX, ShellCheck-clean if it is a script).
- `docs/local-development.md`: how to start, stop, and read the dashboard,
  and how the extension dev build connects.
- Evidence on #35: `aspire describe`, dashboard screenshots with the server
  log (and a trace, if accepted), and the GH35-AC7 save.

## Validation plan

1. Fail first: script tests for GH35-AC1, AC3, AC4, and AC8 against the
   current `mise.toml`. They fail: there is no `aspire` tool and no `dev`
   task.
2. Add the AppHost and the task. Make the script tests pass. Run
   `mise run verify`.
3. Manual proofs: AC2, AC5, AC7, AC9 with two worktrees in two Rex tabs.
4. If traces are accepted: the middleware unit test (AC6) fails first, then
   the middleware.

Not verified automatically: the dashboard itself, the parallel run, and the
extension save. They need a desktop and a headed Chrome.

## Design notes

- The `dev` task does not touch `atode-postgres` on port 54390. The tests and
  the E2E keep using it.
- Secrets: the local API token and the Postgres password are Aspire
  parameters, generated for each run. No secret goes in the repository. The
  GitHub OAuth App for local sign-in, if needed, comes from the owner's
  1Password item through an environment variable, never from a file in the
  repository.
- The dashboard has a login token in its URL. The task prints the URL to the
  terminal only. Do not paste it in issues or evidence.
- If traces land, the middleware never records the `Authorization` header,
  cookies, or a URL query (GH35-AC6). The exporter runs only when
  `OTEL_EXPORTER_OTLP_ENDPOINT` is set and the run mode is `development`.

### Relation to #23 and #37

Aspire does not replace the per-run test databases of
[GH-23](gh-23-test-db-per-run.md) or [GH-37](gh-37-e2e-db-per-run.md).
`verify` and `mise run e2e` must run without Aspire (GH35-AC8), and Aspire
creates databases for each running AppHost, not for each test run. The
`--isolated` mode solves the same problem for the developer stack that GH-23
and GH-37 solve for tests: two worktrees at the same time. The two
mechanisms stay separate and use separate Postgres containers.

### Relation to #36

The dashboard covers server logs and traces. See the overlap table in
[GH-36](gh-36-spotlight-local.md).

## Dependencies and order

- #12 (web app) for the `web-build` resource. Before #12 lands, the stack has
  Postgres and the server only.
- #37 is independent.
- #36 waits for this spec's question 2.

## Risks

- The bundle spec is a draft. If a TypeScript AppHost still needs a .NET SDK
  on some path, the TypeScript option loses its main advantage. The first
  implementation step checks this on a machine with no .NET.
- `dartastic_opentelemetry` is pre-1.0. Its API can change.
- The Aspire dev certificate must be trusted by the Dart OTLP exporter.
- Aspire release cadence is fast (13.4 in June, 17.0 in November). Each update
  is a new pin with a quarantine.
- Volume isolation under `--isolated` is not confirmed. If volumes are
  shared, use no data volume (fresh data each run) or a name with the
  worktree slug.

## Open questions for the owner

1. **AppHost language?** (a) TypeScript, which adds Node and npm packages;
   (b) C# file-based, which adds the .NET 10 SDK. Recommendation: (a).
2. **Traces now?** (a) Console logs only, no new server dependency; (b) also
   traces through `dartastic_opentelemetry` 0.12.0 (pre-1.0) and our own
   middleware. The issue's "Done when" asks for traces. Recommendation: (b),
   in a second step after (a) works, so the stack lands first.
3. **Keep local dev data between runs?** (a) A named volume for each
   worktree; (b) fresh data on each start. Recommendation: (a), because
   GitHub sign-in and tokens take setup each time.

## Sources

- Aspire 17.0.0 release: <https://github.com/microsoft/aspire/releases/tag/v17.0.0>,
  <https://aspire.dev/whats-new/aspire-17/>, <https://www.nuget.org/packages/Aspire.Cli/17.0.0>
- TypeScript AppHost: <https://aspire.dev/whats-new/aspire-13-4/>,
  <https://aspire.dev/app-host/typescript-apphost/>
- Prerequisites and ASPIRE013: <https://aspire.dev/get-started/prerequisites/>,
  <https://aspire.dev/diagnostics/aspire013/>
- Bundle spec (draft): <https://github.com/microsoft/aspire/blob/main/docs/specs/bundle.md>
- Install and mise: <https://aspire.dev/get-started/install-cli/>,
  <https://github.com/jdx/mise/blob/main/registry/aspire.toml>
- Executables: <https://aspire.dev/app-host/executable-resources/>
- Postgres: <https://aspire.dev/integrations/databases/postgres/postgres-host/>,
  <https://aspire.dev/integrations/databases/postgres/postgres-connect/>
- `--isolated`: <https://aspire.dev/reference/cli/commands/aspire-run/>,
  <https://aspire.dev/reference/cli/commands/aspire-start/>
- Telemetry and OTLP: <https://aspire.dev/fundamentals/telemetry/>,
  <https://aspire.dev/dashboard/configuration/>,
  <https://github.com/microsoft/aspire/blob/main/src/Aspire.Hosting/OtlpConfigurationExtensions.cs>
- Microsoft usage data: <https://aspire.dev/reference/cli/microsoft-collected-cli-telemetry/>,
  <https://aspire.dev/dashboard/microsoft-collected-dashboard-telemetry/>
- Dart OpenTelemetry: <https://pub.dev/packages/dartastic_opentelemetry>,
  <https://pub.dev/packages/opentelemetry_wk>
- Serverpod: <https://github.com/serverpod/serverpod/issues/5003>,
  <https://github.com/serverpod/serverpod/tree/3.4.13/packages/serverpod/lib/src/server/diagnostic_events>
