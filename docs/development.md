# Local development stack

`mise run dev` starts Atode on your machine: Postgres, the web app and admin
app builds, a stub GitHub, and the server. [Aspire](https://aspire.dev) runs the parts and shows them in one
dashboard. The spec is [specs/gh-35-aspire-dev-stack.md](specs/gh-35-aspire-dev-stack.md).

To see the uncaught errors of the server, the web app, and the extension in
a terminal, see [local-debugging.md](local-debugging.md) (`sentry local`,
#36).

The stack is for development only. `mise run verify`, `mise run e2e`, CI, and
production do not use Aspire. Production stays Docker Compose
([deployment.md](deployment.md)).

## Before you start

1. Get the code:

   ```sh
   git clone https://github.com/NakamaDevs/atode
   cd atode
   ```

2. Run `mise install`. It installs the pinned Aspire CLI and Node from
   `mise.lock`.
3. Start Docker (OrbStack or another engine).

You do not need a .NET SDK. The Aspire CLI has its own runtime.

## Commands

| Command | What it does |
| --- | --- |
| `mise run dev` | Starts the stack in the background and prints its URLs |
| `mise run dev:status` | Prints the state of each part and the URLs again |
| `mise run dev:stop` | Stops the stack. The data stays. |
| `mise run dev:stop -- --reset` | Stops the stack and removes its data volume |
| `mise run dev:aspire -- <arguments>` | Runs one Aspire CLI command for this stack, with the telemetry off |
| `mise run dev:check` | Proves the stack on two temporary worktrees, with the admin and passkey sign-in in a headless Chrome (about 4 minutes) |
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
| `admin-build` | `scripts/admin-build.sh`. It compiles the admin app into `build/admin` and ends. |
| `github` | The stub GitHub, `e2e/bin/dev_github_stub.dart`, on `127.0.0.1` |
| `server` | `dart run bin/main.dart --mode development --apply-migrations` in `packages/atode_server` |

The server waits for the database, the stub GitHub, and the two builds. It
serves the API and the web app on one port, as in production, and the admin
site on a second port.

## Ports

The server always uses the same two ports, so the URLs stay the same after a
restart:

| Port | What | Variable |
| --- | --- | --- |
| 8190 | The API and the web app: `http://localhost:8190` | `ATODE_DEV_PORT` |
| 8191 | The admin site: `http://localhost:8191` | `ATODE_DEV_ADMIN_PORT` |

These are the ports of `packages/atode_server/config/development.yaml`.
Aspire picks free ports for Postgres, the stub GitHub, and the dashboard.

When a port is in use, `mise run dev` stops before it starts anything. The
message names the port. Usually the stack of another worktree uses it. Stop
that stack with `mise run dev:stop` in its worktree, or choose other ports:

```sh
ATODE_DEV_PORT=8290 ATODE_DEV_ADMIN_PORT=8291 mise run dev
```

Give the same variables at each start of that worktree, or the stack goes
back to 8190 and 8191. A passkey works on every port of `localhost`.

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
   unpacked extension. Its name is "Atode Dev" and its icon is orange, so you
   can tell it from the Chrome Web Store install (#131).
2. Open the extension options.
3. Set the server URL to the `Server and web app` URL from
   `mise run dev:status`.
4. Set the token to the content of `build/dev/api-token`.

The token belongs to the account `atode-dev-owner` of this stack. The script
makes it once for each worktree. `build/` is not tracked, and the file has
mode 600.

The server URL and the token stay the same after a restart.

You can also select "Sign in" in the extension options with a passkey of the
stack. See [Sign in to the stack](#sign-in-to-the-stack).

## Sign in to the stack

The stack has no real GitHub sign-in and needs no OAuth App and no secret
(#48). The `github` resource is the stub GitHub of the E2E tests. Every
sign-in through it returns the GitHub user `1`, `atode-dev-owner`, with no
page to approve. That user owns the stack and is on the admin list of the
stack.

To use the web app as a new person:

1. Open the admin site, `http://localhost:8191`, and select "Sign in with
   GitHub". The stub signs you in as `atode-dev-owner`.
2. Select "Make an invite link". Copy the link.
3. Open the link in Chrome. Type a name and select "Make a passkey". Chrome
   makes a passkey for `localhost`. The web app shows the recovery code one
   time.
4. Later, select "Sign in with a passkey" on `http://localhost:8190`.

"Sign in with GitHub" in the web app also goes through the stub, so it signs
you in as `atode-dev-owner`.

A passkey belongs to `localhost`, so it works for each stack on this
computer. The account of the passkey exists only in the database of the stack
that made it. After `mise run dev:stop -- --reset`, the account is gone, but
the passkey stays in Chrome or in your password manager. Remove it there.

`mise run dev:check` proves the sign-in: it checks that a request through the
network address of the computer gets 403, signs in to the admin site over
HTTP, and a headless Chrome with a virtual authenticator makes an invite,
makes a passkey, signs out, and signs in with the passkey. No automated check
uses a real authenticator, such as Touch ID.

Limits:

- Anybody on this computer who opens the admin port signs in as the owner
  of the stack. Do not put real data in the stack.
- The server listens on every network interface (Serverpod has no setting
  for this). Because the stack uses a stub GitHub, the server answers 403
  to every request that does not come from `127.0.0.1` or `::1`, on both
  ports. So another computer on your network cannot use the stack.
- The stub client ID and secret are fixed test values from
  `e2e/lib/stub_github.dart`. They are not secrets.
- The server accepts the stub URLs only in the `development` and `test` run
  modes, so a production server cannot use the stub.

## Two worktrees at the same time

Each worktree has its own stack:

- The stack name is `atode-dev-<directory>-<hash>`. The hash comes from the
  path of the worktree.
- The data is in the Docker volume `<stack name>-postgres`. A link that you
  save in one worktree does not show in another one.
- `aspire start --isolated` gives each stack its own ports for Postgres,
  the stub GitHub, and the dashboard.
- The server ports are fixed. The second worktree must set
  `ATODE_DEV_PORT` and `ATODE_DEV_ADMIN_PORT` at each start. See
  [Ports](#ports).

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

## MCP servers for agents

This section is not about the Atode MCP server for users: see
[mcp.md](mcp.md) for that one. The repository gives Claude Code and Codex
two MCP servers for development:

| Server | Command | What it is |
| --- | --- | --- |
| `dart` | `mise exec -- dart mcp-server` | The Dart MCP server of the Dart SDK that `mise.toml` pins |
| `serverpod` | `mise exec -- scripts/serverpod.sh mcp-server --server-dir packages/atode_server` | The MCP server of the pinned Serverpod CLI (#63) |

| File | Agent |
| --- | --- |
| `.mcp.json` | Claude Code |
| `.codex/config.toml` | Codex. It reads the file only in a trusted project. |

Run `mise install` first. Start the agent in the repository root: the
`serverpod` entry has a relative path.

### The `dart` server

The server lets an agent do these things without a shell command:

- analyze the code and get the errors of the Dart analyzer;
- resolve a symbol, and find its documentation and its signature;
- run `dart pub` commands and search pub.dev;
- read the files of a package dependency;
- connect to a running Dart or Flutter app to read its runtime errors and to
  hot reload it.

The server starts no program by itself. A `pub` tool call changes
`pubspec.yaml` or `pubspec.lock` as the same shell command does. The rules
for a new package version stay the same.

### The `serverpod` server

The server is a bridge to one running Serverpod development session of
this worktree. Its tools read the server log and the runner log, hot reload
and hot restart the server, and create and apply migrations. Three tools
are for a Flutter app, and the server project has none.

The tools work only while a session runs. Start and stop one in
`packages/atode_server`:

```sh
mise exec -- ../../scripts/serverpod.sh runner start --no-flutter --no-docker -- --apply-migrations
mise exec -- ../../scripts/serverpod.sh runner status
mise exec -- ../../scripts/serverpod.sh runner stop
```

The session runs `bin/main.dart` in development mode with the database and
the ports of `config/development.yaml`. Start the database first with
`mise run server:db:up`. A session is not the stack of `mise run dev`: it
has no web build, no admin build, and no stub GitHub. To use a different
database or different ports, set `SERVERPOD_DATABASE_NAME`,
`SERVERPOD_API_SERVER_PORT`, and `SERVERPOD_WEB_SERVER_PORT` before the
start. A `create_migration` tool call writes files in
`packages/atode_server/migrations`, and `apply_migrations` changes the
database of the session. Never point a session at a database with real
data.

### Lines added by hand to a migration

A new database gets only the `definition.sql` of the newest migration.
Some SQL is not in a model, such as the `customAttributes` column of
`link` (GH-41 spec, Decision 5). `mise run server:generate
create-migration` leaves it out of each new `definition.sql`, so copy
those lines from the earlier migration into the new one. The list is in
`scripts/test_migration_hand_lines.py`, and `mise run verify` fails when
the newest `definition.sql` does not have them.

`scripts/serverpod.sh` runs the CLI from the lockfile of
`tools/serverpod_cli`, with `--no-analytics`. To change the CLI version,
change `tools/serverpod_cli/pubspec.yaml`, run `dart pub get` there, and
check each changed package against the 7-day rule.

### Turn a server off

To turn a server off for you only (the examples use `dart`):

- Claude Code: decline the server when Claude Code asks, or run `/mcp` and
  disable `dart`. To keep it off, add `"disabledMcpjsonServers": ["dart"]`
  to `.claude/settings.local.json`.
- Codex: start Codex with `codex -c mcp_servers.dart.enabled=false`, or put
  `enabled = false` under `[mcp_servers.dart]` in `~/.codex/config.toml`.

To turn it off for all agents, remove its entry from the two files.

## Problems

| Symptom | Cause and fix |
| --- | --- |
| "`aspire` on PATH is ..., not the pinned ..." | You did not use mise. Run `mise run dev`. |
| "Port 8190 (ATODE_DEV_PORT) is in use" | Another stack or program uses the port. See [Ports](#ports). |
| "Docker is not running" | Start OrbStack or another Docker engine. |
| "The server did not become healthy" | The message shows the end of the `web-build`, `admin-build`, `github`, and `server` logs. Fix the error, then run `mise run dev:stop` and `mise run dev`. |
| The extension cannot reach the server | Check the server URL in the options. It is `http://localhost:8190`, or the port of `ATODE_DEV_PORT`. |
| The AppHost says a variable "is not set or has a bad form" | You used a bare `aspire` command. Use the mise tasks. |
| `dev:check` warns that "the cleanup left" something | A run was killed. Remove each named volume with `docker volume rm`, and each named directory with `git worktree remove --force <directory>`. |
