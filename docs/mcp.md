# The Atode MCP server

An AI assistant saves, finds, and changes your Atode links through the
Model Context Protocol (MCP). Atode has two MCP servers with the same five
tools:

- The local server runs on your computer. It is the command
  `atode mcp serve` of the [Atode CLI](cli.md). See [Set up](#set-up).
- The remote server is the path `/mcp` of the Atode server, for an
  assistant that cannot start a program on your computer. See
  [The remote server](#the-remote-server).

Specs: [GH-29](specs/gh-29-mcp-server.md) and
[GH-51](specs/gh-51-remote-mcp.md). Code: `packages/atode_mcp` (the tools),
`packages/atode_cli/lib/src/mcp` (the local server), and
`packages/atode_server/lib/src/mcp` (the remote server).

## Set up

1. Install `atode` 0.3.0 or later. See [Install](cli.md#install).
2. Sign in the profile `mcp`. The command opens the sign-in page of the
   server in your browser:

   ```sh
   atode login --profile mcp
   ```

   On a computer with no browser, make a device in the Atode web app and
   paste its token: `atode login --token --profile mcp`.

3. Add the server to your assistant. For Claude Code:

   ```sh
   claude mcp add atode -- atode mcp serve
   ```

   For another MCP client, give it the command `atode` with the arguments
   `mcp serve`. The transport is stdio.

The MCP server has its own profile, so it has its own token and its own
local copy of your links. You can revoke it in the web app and keep the
token of your terminal. `atode mcp serve --profile <name>` uses another
profile. `ATODE_PROFILE` does not change the profile of the MCP server.

The Atode desktop app (#30) has a switch for the MCP server. The switch is
the field `mcp_enabled` in the settings of the profile. When it is `false`,
`atode mcp serve` stops at once with exit code 1 and a message on standard
error. A missing field means on.

## The remote server

Add the URL of the Atode server with the path `/mcp`. For Claude Code:

```sh
claude mcp add --transport http atode https://atode.nakamadevs.com/mcp
claude mcp login atode
```

Your browser opens the sign-in page of Atode. Sign in with a passkey or
with GitHub. Atode then shows the consent page. Select Allow only when you
started the sign-in yourself.

Read the consent page before you select Allow:

- **Client** is the name that the client gave. Atode did not check it, so
  any program can use any name.
- **From** is the host of the client's metadata document, such as
  `claude.ai`, or "registered by itself".
- **Returns to** is where the sign-in goes. For a program on your computer
  it is `localhost` with a port, and any program on your computer can
  receive that sign-in.

The client then has the five tools for the links of your account. It has
no other access: its token works only on `/mcp`.

To end the access, open Devices in the Atode web app and sign the client
out. Its kind is `mcp` and its name is the name that the client gave.
`claude mcp logout atode` also ends it.

The remote server differs from the local server in these points:

- It has no local copy. Each tool reads or writes the server, so a result
  has `sync: null`, and a tool needs the network.
- When the account is full, `save_link` returns an error that names the
  limit.
- The server answers only `POST /mcp`, one request for each message, with
  the MCP revision 2026-07-28. It sends no event stream.

An MCP client that is not Claude Code needs MCP authorization of revision
2026-07-28 or 2025-11-25: a Client ID Metadata Document or Dynamic Client
Registration, PKCE with S256, and a redirect URI that is `https` or a
loopback address. See [the spec](specs/gh-51-remote-mcp.md) for the limits.

## Tools

| Tool | Input | What it does |
|---|---|---|
| `save_link` | `url`, `title` (optional) | Saves a URL. A URL that is saved already is not saved again; the result has `created: false`. |
| `search_links` | `query`, `limit` (1 to 100, default 20), `include_archived` (default false) | Finds links with every word of the query in the title or the URL, newest first. |
| `list_links` | `state` (`saved`, `unread`, `read`, or `archived`; default `saved`), `limit` | Lists the newest links in one state. `saved` is every link that is not archived. |
| `get_link` | `ref_or_url` | Returns one link. |
| `set_link_state` | `ref_or_url`, `state` (`read`, `unread`, or `archived`) | Changes one link. `unread` does not take a link out of the archive. |

No tool deletes a link (#69). A delete cannot be undone, and a tool call
comes from a model with no confirmation that a person sees. Archive a link
with `set_link_state`, then delete it in an Atode app or with
`atode delete`.

A link in a result has `ref`, `url`, `normalizedUrl`, `title`, `state`,
`savedAt`, `readAt`, `archivedAt`, `favorite`, `tags`, and `source`. The
`ref` is the same 8 characters that `atode list` shows. A tool takes 4 or
more characters from the start of a ref, or the URL.

Each result is a JSON object (`structuredContent`), and the same object as
JSON text. A failure is a tool error with one short text.

## How it syncs

The server works on the local copy of the profile, as the CLI does.

- `save_link` and `set_link_state` write to the local copy, then sync with
  one try. The result has `sync`: `synced`, `waits` (the server answered
  "too many requests"), `refused` (the server refused the token), or
  `failed` (no network, a server error, or an account that is full). In
  each case the change is in the local copy, and the next sync sends it.
  `save_link` of a URL that is saved already also syncs.
- `search_links`, `list_links`, and `get_link` read the local copy. First
  they get the changes of your other devices, when the last sync is more
  than 30 seconds old. Calls that come together share one sync. With no
  network they answer from the local copy, and try again after 30 seconds.
  When the server refuses the token, they return an error that says to
  sign in again.

## Security rules

- The token is in the macOS Keychain or the Secret Service, as for the
  CLI. Atode never writes it to a file, an argument, a log line, a tool
  result, or an error. The MCP client never gets it.
- `ATODE_TOKEN` works as for the CLI: when the MCP client starts the server
  with that variable set, the server uses it and not the stored token. Do
  not put a token in the configuration file of an MCP client.
- Standard output carries only the protocol. The server writes one line to
  standard error when it starts.
- With no sign-in, each tool returns an error that says to run
  `atode login --profile mcp`. The server never opens a browser.
- A tool error never holds a stack trace or the text of an error that the
  code does not know. It holds only the name of its type. A call that is
  not well formed gets "The tool call is not valid.".
- Titles and URLs come from web pages. The server replaces their control
  and invisible characters with spaces, and its instructions tell the assistant that
  they are data. An assistant can still read a title as an instruction, so
  give the assistant only the permissions that you accept for that risk.
- An assistant can change many links. Each change syncs as a normal change,
  the limits of the server apply, and you can change a link back on any
  device. No tool deletes a link.

## Check it

`mise run e2e` runs `e2e/scenarios/gh29_mcp_test.dart`: the compiled binary,
a `dart_mcp` client, a local server, and the built extension, with
synthetic links.

`cd e2e && dart run tool/claude_code_mcp_check.dart` does the same with the
real Claude Code on a Mac. It is not part of `verify`, because it uses your
Claude account. It uses a local server and synthetic links only.

## Protocol

The server uses the Dart team's [`dart_mcp`](https://pub.dev/packages/dart_mcp)
0.6.0-beta.0. Over stdio, Claude Code 2.1.341 and the server agree on the
MCP revision 2025-11-25. See the
[spike note](research/2026-12-09-mcp-client-spike.md).

Over HTTP, Claude Code 2.1.347 uses revision 2026-07-28 and signs in with
a Client ID Metadata Document. See the
[remote note](research/2026-12-14-claude-code-remote-mcp.md).
