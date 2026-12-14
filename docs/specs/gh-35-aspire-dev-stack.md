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

## Owner decisions

The owner answered on 2026-12-09 ("all recommended"). The answers are on
[#35](https://github.com/NakamaDevs/atode/issues/35).

1. **AppHost language: TypeScript.** Node is pinned in `mise.toml`, and the
   npm packages are pinned in `apphost/package-lock.json`.
2. **Logs first, then traces.** Step 1 delivers the stack and the console
   logs (GH35-AC1 to AC5, the log part of AC6, AC8, AC9). Step 2 adds traces
   (the trace part of AC6, and AC10). The trace dependency must be at least 7
   days old and pinned.
3. **One named data volume for each worktree** (GH35-AC5).

The owner also set these rules for the work: no telemetry leaves the machine,
with proof (GH35-AC3), and nothing in production changes.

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

**Decision: a TypeScript AppHost**, with Node pinned through mise and a
committed lockfile, every package at least 7 days old.

Pins, checked on 2026-12-09:

- Node 24.23.0 (LTS, released 2026-11-30). 24.24.0 (2026-12-07) is inside the
  quarantine.
- The hosting packages `Aspire.Hosting.JavaScript` and
  `Aspire.Hosting.PostgreSQL` at 17.0.0, in `apphost/aspire.config.json`.
- The npm packages of the AppHost, each at an exact version in
  `apphost/package.json`. `scripts/test_dev_stack.py` reads
  `apphost/package-ages.json`, which records the publish date of every
  package in the lockfile.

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
`--isolated` also gives separate volume names. So the AppHost names the volume
itself: see [Data volume and secrets](#data-volume-and-secrets).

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

So traces need our own Relic middleware that opens a span for each request.
It is step 2. The first plan used `dartastic_opentelemetry`. Step 2 does not:
see [Traces without a package](#traces-without-a-package).

### Telemetry to Microsoft

The Aspire CLI and, from 17.0, the dashboard send usage data to Microsoft by
default. `ASPIRE_CLI_TELEMETRY_OPTOUT=true` and
`ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true` turn it off. Every dev task goes
through `scripts/dev_stack.py`, which sets both for each Aspire process, and
`mise run dev:check` proves it on the live processes (GH35-AC3).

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

```gherkin
Scenario: GH35-AC1 Pin the development tools
  Given mise.toml, mise.lock and the AppHost lockfile are available
  When I check tool versions and package integrity
  Then the Aspire CLI is pinned to 17.0.0 and Node to a version at least 7 days old
  And both have URLs and checksums for linux-x64 and macos-arm64
  And each AppHost npm package has an exact version and a lockfile integrity hash
  And each package was published at least 7 days before its pin
```

Proof: the GH4-AC1 script test, which already checks every tool, and
`scripts/test_dev_stack.py`.

```gherkin
Scenario: GH35-AC2 Start an isolated development stack
  Given the AppHost is configured
  When I run mise run dev
  Then it runs aspire start --isolated
  And the dashboard shows postgres, atode (the database) and server as Running
  And web-build shows Running or Finished and the server answers on its URL
```

Proof: `mise run dev:check`; its output on #35.

```gherkin
Scenario: GH35-AC3 Keep Aspire traffic on the machine
  Given the development stack uses the CLI, AppHost and dashboard
  When I run mise run dev
  Then all three have ASPIRE_CLI_TELEMETRY_OPTOUT=true and ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true
  And no running Aspire process connects outside the machine
```

Proof: script test that reads the tasks; `mise run dev:check` reads the
environment of each live Aspire process and lists its sockets.

```gherkin
Scenario: GH35-AC4 Reuse the local database image
  Given the AppHost defines the Postgres resource
  When I compare its image with scripts/server-db-up.sh
  Then both pin postgres:17.12-alpine by the same digest
```

Proof: script test that compares the two files.

```gherkin
Scenario: GH35-AC5 Isolate worktrees and retain their data
  Given I have two worktrees
  When I run mise run dev in both and save a link in one stack
  Then both start with different host ports for Postgres, the server and the dashboard
  And each Postgres has its own named volume
  And only the first stack shows the link and keeps it across a stop and restart
```

Proof: `mise run dev:check`, which starts the
second stack from a temporary second worktree.

```gherkin
Scenario: GH35-AC6 Trace endpoint calls without credentials
  Given the server runs under Aspire
  When a client calls link.list
  Then the dashboard shows the server console log in step 1
  And in step 2 the trace names the endpoint and method
  And no attribute contains a token, cookie or URL query
```

Proof: `mise run dev:check` reads the server log, and in step 2
the trace, from the dashboard's data; a dashboard screenshot on #35; for the
trace attributes, a server unit test of the middleware.

```gherkin
Scenario: GH35-AC7 Save through the local extension
  Given the built extension uses the stack's server URL and API token in its options
  When it saves a link
  Then that stack's list call returns the link
```

Proof: `mise run dev:check -- --extension`, which runs
`e2e/acceptance/dev_stack_extension_test.dart` in a headless Chrome.

The first text of this criterion said "shows in the web app". The web app
needs GitHub sign-in, and the stack has no GitHub OAuth App: that is the
owner's to make, and the callback port changes at each start. So the proof
stops at the API. Sign-in for the stack is issue #48.

```gherkin
Scenario: GH35-AC8 Keep other checks independent of Aspire
  Given a checkout has no Aspire CLI, Node or .NET
  When I run mise run verify and mise run e2e
  Then both pass
```

Proof: a script test reads every task and script that `verify`, `e2e`, and
`dart` run, and fails when one names `aspire`, `node`, `npm`, or the dev
script. We did not run `verify` on a machine without the tools: the mise
shims of this machine cannot be hidden for one run.

```gherkin
Scenario: GH35-AC9 Stop services and retain data
  Given the stack runs through mise run dev
  When I stop it with Ctrl-C or aspire stop
  Then the server and Postgres container stop and no Atode process remains
  And the data volume stays
```

Proof: `mise run dev:check`.

```gherkin
Scenario: GH35-AC10 Limit tracing to configured development runs
  Given in step 2 the server lacks OTEL_EXPORTER_OTLP_ENDPOINT or uses a mode other than development
  When the server starts
  Then it starts no exporter and opens no span
  And production and tests stay unchanged
```

Proof: server unit test.

## End outputs

- `apphost/` with `apphost.mts`, `aspire.config.json`, `package.json`, and
  `package-lock.json`.
- `mise.toml` and `mise.lock` entries for the Aspire CLI and the runtime.
- The mise tasks `dev`, `dev:status`, `dev:stop`, `dev:aspire`, and
  `dev:check`. Each one runs a command of `scripts/dev_stack.py`, a Python
  script with unit tests in `scripts/test_dev_stack.py`. It is Python and not
  POSIX shell because it reads the JSON output of the Aspire CLI.
- `docs/development.md`: how to start, stop, and read the dashboard, and how
  the extension dev build connects.
- Evidence on #35: `aspire describe`, dashboard screenshots with the server
  log (and a trace, if accepted), and the GH35-AC7 save.

## Validation plan

1. Fail first: `scripts/test_dev_stack.py` for GH35-AC1, AC3, AC4, and AC8,
   and `mise run dev:check` for AC2, AC3, AC5, AC6, and AC9. They fail: there
   is no AppHost and no `dev` task.
2. Add the AppHost and the tasks. Make both pass. Run `mise run verify`.
3. `mise run dev:check -- --extension` for AC7. By hand: a dashboard
   screenshot (AC6).
4. Step 2: the middleware unit tests (AC6, AC10) fail first, then the
   middleware. `dev:check` then also asks the dashboard for a trace.

`mise run dev:check` is not part of `verify`: it needs Docker, the Aspire
CLI, and several minutes (GH35-AC8). Not verified automatically: the
dashboard page itself. The check reads the same log data that the dashboard
shows, and asks the dashboard for its page, but it does not look at the
page.

## Design notes

- The `dev` task does not touch `atode-postgres` on port 54390. The tests and
  the E2E keep using it.
- No secret goes in the repository. The GitHub OAuth App for local sign-in,
  if needed, comes from the owner's 1Password item through an environment
  variable, never from a file in the repository.
- The dashboard has a login token in its URL. The task prints the URL to the
  terminal only. Do not paste it in issues or evidence.
- If traces land, the middleware never records the `Authorization` header,
  cookies, or a URL query (GH35-AC6). The exporter runs only when
  `OTEL_EXPORTER_OTLP_ENDPOINT` is set and the run mode is `development`.

### Traces without a package

The owner accepted traces "through `dartastic_opentelemetry` 0.12.0", with
the rule that the dependency is at least 7 days old and pinned. Step 2 uses
no package. This is a change from the accepted plan, so the owner can
reverse it.

Reasons:

- `dartastic_opentelemetry` 0.12.0 depends on `grpc`, `protobuf`, `http`,
  and `synchronized`, and `grpc` brings `http2` and `googleapis_auth`. None
  of these is in `pubspec.lock` today except `http`. They would all go into
  the production server image for a feature that only development uses.
- The package is pre-1.0. Its 1.1.0 line is still beta.
- The Aspire dashboard takes OTLP over HTTP with JSON. One span for each
  request in that format is about 320 lines of Dart with `dart:io` and
  `dart:convert` only.

What we give up: child spans, context propagation (`traceparent`), metrics,
and OpenTelemetry logs. If we want them, the middleware and the
`nameCall` hook stay, and the exporter changes to the SDK.

How it works:

- `scripts/dev_stack.py` picks a free port and sets
  `ASPIRE_DASHBOARD_OTLP_HTTP_ENDPOINT_URL` for the AppHost. Without it the
  dashboard takes gRPC only, and Aspire gives the server `grpc` as the
  protocol.
- The AppHost calls `withOtlpExporter({ protocol: OtlpProtocol.HttpJson })`
  on the server. Aspire then sets `OTEL_EXPORTER_OTLP_ENDPOINT`,
  `OTEL_EXPORTER_OTLP_PROTOCOL=http/json`, `OTEL_EXPORTER_OTLP_HEADERS` (the
  API key of the dashboard), `OTEL_SERVICE_NAME`, `OTEL_RESOURCE_ATTRIBUTES`,
  and `SSL_CERT_DIR` (the Aspire development certificate).
- The server reads these in `TraceConfig.fromEnvironment`. It refuses an
  endpoint that is not on localhost, so trace data cannot leave the machine.
- The tracing middleware is the outermost one. Serverpod gives the endpoint
  and method names only to the authentication handler, so that handler
  names the span. A call with no token keeps the name `POST /link`.

### Data volume and secrets

- The stack name is `atode-dev-<slug>-<hash>`, and the volume is
  `<stack name>-postgres`. `<slug>` is the name of the worktree directory in
  lower case, with each run of characters outside `[a-z0-9]` changed to `-`,
  cut at 32 characters. `<hash>` is the first 8 hexadecimal characters of the
  SHA-256 of the absolute worktree path. Two worktrees with the same
  directory name in different places still get different volumes.
  `scripts/dev_stack.py` builds the name and gives it to the AppHost in
  `ATODE_DEV_STACK`. The dashboard shows the stack name as its title.
- The AppHost mounts the volume at `/var/lib/postgresql/data` with
  `withVolume`. Aspire's `withDataVolume` mounts at `/var/lib/postgresql`,
  the data path of Postgres 18. With the 17.12 image the data then goes to a
  volume with no name and is lost at the next start. The first run of
  `dev:check` found this.
- `--isolated` makes new user secrets for each run, so a generated Postgres
  password would not open a volume from an earlier run. The Postgres password
  is therefore the fixed local password of `scripts/server-db-up.sh`. It
  protects nothing: the port listens on the loopback interface only, and the
  data is local test data.
- The local API token is 32 random bytes, made once for each worktree and
  kept in `build/dev/api-token` with mode 600. `build/` is not tracked. The
  token becomes the "Migrated client" of the owner `atode-dev-owner`, as in
  the E2E harness. It stays the same between runs, so the extension options
  stay valid for as long as the port does.
- `aspire stop` keeps the volume. `mise run dev:stop -- --reset` also removes
  the volume of this worktree.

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
[GH-36](gh-36-sentry-local.md).

## Dependencies and order

- #12 (web app) for the `web-build` resource. Before #12 lands, the stack has
  Postgres and the server only.
- #37 is independent.
- #36 waits for this spec's question 2.

## Risks

- The bundle spec is a draft. If a TypeScript AppHost still needs a .NET SDK
  on some path, the TypeScript option loses its main advantage. The first
  implementation step checks this on a machine with no .NET.
- The server trusts the Aspire development certificate from `SSL_CERT_DIR`
  for the trace export only.
- Aspire release cadence is fast (13.4 in June, 17.0 in November). Each update
  is a new pin with a quarantine.
- The NuGet packages that the hosting packages depend on have no lockfile.
  `aspire.config.json` pins the two top packages at 17.0.0, and NuGet takes
  the lowest version that each dependency range allows, so the result does
  not move when a newer version comes out.
- The Aspire CLI looks for a newer CLI version at start. That is a download
  check, not usage data. `features.updateNotificationsEnabled` in
  `apphost/aspire.config.json` and `ASPIRE_VERSION_CHECK_DISABLED=true` turn
  it off.
- The telemetry proof reads the network connections of each Aspire process
  at two moments. It cannot see a connection that opens and closes between
  them.

## Open questions for the owner

None. See [Owner decisions](#owner-decisions).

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
