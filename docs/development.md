# Local development stack

`mise run dev` starts Atode on your machine: Postgres, the web app build, and
the server. [Aspire](https://aspire.dev) runs the parts and shows them in one
dashboard. The spec is [specs/gh-35-aspire-dev-stack.md](specs/gh-35-aspire-dev-stack.md).

To see the uncaught errors of the server, the web app, and the extension in
a terminal, see [local-debugging.md](local-debugging.md) (`sentry local`,
#36).

The stack is for development only. `mise run verify`, `mise run e2e`, CI, and
production do not use Aspire. Production stays Docker Compose
([deployment.md](deployment.md)).

## Before you start

1. Run `mise install`. It installs the pinned Aspire CLI and Node from
   `mise.lock`.
2. Start Docker (OrbStack or another engine).

You do not need a .NET SDK. The Aspire CLI has its own runtime.

## Commands

| Command | What it does |
| --- | --- |
| `mise run dev` | Starts the stack in the background and prints its URLs |
| `mise run dev:status` | Prints the state of each part and the URLs again |
| `mise run dev:stop` | Stops the stack. The data stays. |
| `mise run dev:stop -- --reset` | Stops the stack and removes its data volume |
| `mise run dev:aspire -- <arguments>` | Runs one Aspire CLI command for this stack, with the telemetry off |
| `mise run dev:check` | Proves the stack on two temporary worktrees (about 3 minutes) |
| `mise run dev:check -- --extension` | The same, and saves a link through the extension in a headless Chrome |

The first start takes longer: Aspire downloads its hosting packages, npm
installs the AppHost packages, and Docker pulls the Postgres image.

Always use these tasks. A bare `aspire run` does not turn off the Aspire
telemetry, and the AppHost refuses to start without the task's settings.

## What starts

| Resource | What it is |
| --- | --- |
| `postgres` | Postgres 17.12 in Docker, the same image as `mise run server:db:up` |
| `atode` | The development database |
| `web-build` | `scripts/web-build.sh`. It compiles the web app into `build/web` and ends. |
| `server` | `dart run bin/main.dart --mode development --apply-migrations` in `packages/atode_server` |

The server waits for the database and the web build. It serves the API and
the web app on one port, as in production.

Aspire picks a free port for each part at every start. `mise run dev:status`
prints the server URL.

## The dashboard

`mise run dev` prints the dashboard URL. The URL holds a login token. Do not
paste it into an issue or a chat.

- **Resources** shows the state and the health of each part.
- **Console** shows the output of a resource. Select `server` to read the
  server log. Select `web-build` to read a compile error.
- **Traces** shows one trace for each request to the server. An
  authenticated endpoint call has the name of the endpoint and the method,
  for example `link.list`. Each other request has the HTTP method and the
  path, for example `GET /` or `POST /link`.

The same log is in the terminal: `mise run dev:aspire -- logs server`. Add
`--follow` to keep it open. `mise run dev:aspire -- describe` prints the
environment of each resource, with the API token. Do not paste its output.

`mise run dev:aspire -- otel traces server` lists the traces in the terminal.

### What a trace holds

The server makes the spans itself, in
`packages/atode_server/lib/src/telemetry/tracing.dart`. It sends them to the
dashboard as OTLP over HTTP with JSON. It uses no OpenTelemetry package.

- A span holds the HTTP method, the path, the status, and the endpoint and
  method names. It never holds a header, a cookie, a query, or a body.
- The server traces only in the `development` run mode, and only to an
  endpoint on localhost. `mise run dev` gives it the endpoint of the
  dashboard. Production, staging, and the tests do not trace.
- The server log says `Traces: OTLP http/json to https://localhost:<port>.`
  when traces are on.
- Each request is one span. The server does not make child spans for
  database queries, and it does not read a `traceparent` header.

The dashboard keeps the traces in memory. They are gone after
`mise run dev:stop`.

## Use the extension with the stack

1. Run `mise run extension:build`. Load `apps/chrome_extension/build` as an
   unpacked extension.
2. Open the extension options.
3. Set the server URL to the `Server and web app` URL from
   `mise run dev:status`.
4. Set the token to the content of `build/dev/api-token`.

The token belongs to the account `atode-dev-owner` of this stack. The script
makes it once for each worktree. `build/` is not tracked, and the file has
mode 600.

The port changes at each start, so set the server URL again after a restart.
The token stays the same.

GitHub sign-in is not set up in the stack, and the stack has no admin site
to make an invite. So the web app loads, but you cannot sign in to it, and
"Sign in" in the extension options has no account to use. Use the token.
Issue #48 tracks sign-in in the stack. The E2E scenario
`e2e/scenarios/gh53_sign_in_test.dart` runs the passkey sign-in against a
local server with a stub GitHub and the admin site.

## Two worktrees at the same time

Each worktree has its own stack:

- The stack name is `atode-dev-<directory>-<hash>`. The hash comes from the
  path of the worktree.
- The data is in the Docker volume `<stack name>-postgres`. A link that you
  save in one worktree does not show in another one.
- `aspire start --isolated` gives each stack its own ports.

`mise run dev:stop -- --reset` removes the volume of the current worktree
only. When you delete a worktree, run it first. If you forgot, find the
volume with `docker volume ls --filter name=atode-dev-` and remove it with
`docker volume rm`.

The stack does not use the `atode-postgres` container on port 54390. The
tests and the E2E checks keep that container.

## Telemetry

By default, the Aspire CLI and the Aspire dashboard send usage data to
Microsoft. The stack turns that off. `scripts/dev_stack.py` gives these
variables to every Aspire process:

| Variable | Effect |
| --- | --- |
| `ASPIRE_CLI_TELEMETRY_OPTOUT=true` | No usage data from the CLI |
| `ASPIRE_DASHBOARD_TELEMETRY_OPTOUT=true` | No usage data from the dashboard |
| `DOTNET_CLI_TELEMETRY_OPTOUT=1` | No usage data from the .NET tools in the Aspire bundle |
| `ASPIRE_VERSION_CHECK_DISABLED=true` | The AppHost does not look for a newer Aspire |

`apphost/aspire.config.json` also turns off the update notice of the CLI.
`apphost/.npmrc` turns off the npm audit, funding, and update requests.

`mise run dev:check` proves this on the live processes. It reads the
environment of the Aspire processes and fails if one of the four variables is
missing. It fails too if it cannot read the environment of at least one CLI,
AppHost server, DCP, and dashboard process. It lists the network connections
of each process and fails if one goes to an address outside the machine. It
does this two times in a run.

Limits of the proof:

- It reads the connections at two moments, so it cannot see a connection
  that opens and closes between them.
- `npm` hides its environment from `ps`. The Node processes that it starts
  show it.
- The check has run on macOS only. It uses `ps` and `lsof`, which can behave
  differently on Linux. The first start
downloads packages from nuget.org and registry.npmjs.org, and Docker pulls
the image. These are downloads, not usage data.

## Pins

Every tool and package is pinned and was at least 7 days old on the day of
the pin.

| What | Where |
| --- | --- |
| Aspire CLI, Node | `mise.toml`, with URLs and checksums in `mise.lock` |
| Aspire hosting packages | `apphost/aspire.config.json` (the version of the CLI) |
| npm packages | Exact versions in `apphost/package.json`, hashes in `apphost/package-lock.json` |
| Publish dates of the npm packages | `apphost/package-ages.json` |
| Postgres image | `apphost/apphost.mts`, the digest of `scripts/server-db-up.sh` |

`scripts/test_dev_stack.py` checks these files in `mise run verify`. It also
holds the Aspire version, so change it there too.

To change an npm package:

1. Set the exact version in `apphost/package.json`.
2. Run `npm install --before=<the date 7 days ago>` in `apphost/`.
3. Run `python scripts/dev_stack.py package-ages`. It fails if a package is
   younger than 7 days.

To change the Aspire version, change `aspire` in `mise.toml`, run
`mise run tools:lock`, and set the same version three times in
`apphost/aspire.config.json`.

One limit: the NuGet packages that the two hosting packages depend on have no
lockfile. NuGet takes the lowest version that each range allows, so a new
release does not change the result.

## Problems

| Symptom | Cause and fix |
| --- | --- |
| "`aspire` on PATH is ..., not the pinned ..." | You did not use mise. Run `mise run dev`. |
| "Docker is not running" | Start OrbStack or another Docker engine. |
| "The server did not become healthy" | The message shows the end of the `web-build` and `server` logs. Fix the error, then run `mise run dev:stop` and `mise run dev`. |
| The extension cannot reach the server after a restart | The port changed. Set the new server URL in the options. |
| The AppHost says a variable "is not set or has a bad form" | You used a bare `aspire` command. Use the mise tasks. |
| `dev:check` warns that "the cleanup left" something | A run was killed. Remove each named volume with `docker volume rm`, and each named directory with `git worktree remove --force <directory>`. |
