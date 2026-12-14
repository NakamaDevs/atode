# GH-29 spec: the Atode MCP server in Dart

Issue: [#29](https://github.com/NakamaDevs/atode/issues/29).
Milestone: `MCP server v1`. Releases: `mcp-v0.1.0` (local), and a `server`
release for the remote endpoint.

All facts were read on 2026-12-08.

## Goal

An AI assistant saves, searches, and reads a person's Atode links through
the Model Context Protocol (MCP). The person adds the local server to an MCP
client such as Claude Code, signs in with GitHub once, and the assistant's
saves sync to the extension like any other client. A remote server at
`https://atode-hdd.exe.xyz/mcp` gives the same tools to clients that cannot
run a local process.

## Scope and non-goals

In scope:

- A workspace package `packages/atode_mcp` with the tool definitions. It
  calls `AtodeService` from `atode_cli` (#34) for the local server, and the
  server's link code for the remote server.
- Local: `atode mcp serve` in the CLI binary, over stdio. The desktop app
  (#30) ships the same binary.
- Remote: a Streamable HTTP route `/mcp` in the Serverpod server, with
  authorization that follows the MCP authorization spec.
- Tools: `save_link`, `search_links`, `list_links`, `get_link`,
  `set_link_state`.

Non-goals:

- MCP resources, prompts, sampling, and elicitation.
- Dynamic Client Registration (deprecated by the spec, see below).
- Article text. Atode stores no article text yet.

## Research

### The MCP spec version

The latest revision is **2026-07-28**
([changelog](https://modelcontextprotocol.io/specification/2026-07-28/changelog)).
Its main changes for us:

- Streamable HTTP is stateless: no `initialize` handshake, no
  `Mcp-Session-Id`, and no SSE resumability. Each request carries the
  protocol version in `_meta`. A new `server/discover` call replaces the
  handshake.
- HTTP+SSE is deprecated. Streamable HTTP is the remote transport.
- Dynamic Client Registration is deprecated in favor of Client ID Metadata
  Documents.

The authorization page
([2026-07-28 authorization](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization))
says:

- "MCP servers **MUST** implement OAuth 2.0 Protected Resource Metadata
  ([RFC 9728](https://www.rfc-editor.org/rfc/rfc9728))." The `401`
  answer points to it with a `resource_metadata` value in
  `WWW-Authenticate`.
- The authorization server "**MUST** provide at least one of" RFC 8414
  metadata or OpenID Connect Discovery. OIDC is not required.
- Clients "**MUST** implement Resource Indicators"
  ([RFC 8707](https://www.rfc-editor.org/rfc/rfc8707)), and servers
  "**MUST** validate that access tokens were issued specifically for them".
- "MCP servers **MUST NOT** accept or transit any other tokens."
- The [client registration page](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/client-registration)
  gives this order for clients: pre-registered client, then Client ID
  Metadata Documents (when the server advertises
  `client_id_metadata_document_supported`), then Dynamic Client Registration,
  which is "Deprecated".
- The changelog adds the `iss` check of
  [RFC 9207](https://www.rfc-editor.org/rfc/rfc9207) on the authorization
  response.

Not verified: which revision Claude Code speaks for local and remote
servers, and which registration methods it supports. The
[Claude announcement](https://claude.com/blog/bringing-mcp-2026-07-28-to-claude)
says support is "rolling out" and does not name Claude Code. Criterion
GH29-AC1 is a spike that answers this before other work.

### The Dart MCP SDK

[`dart_mcp`](https://pub.dev/packages/dart_mcp) is the Dart team's SDK
(repository `dart-lang/ai`, `pkgs/dart_mcp`). Its versions:

| Version | Published | stdio | Streamable HTTP | Newest revision |
|---|---|---|---|---|
| 0.5.2 | 2026-06-29 | yes | no | 2025-11-25 |
| 0.6.0-beta.0 | 2026-11-18 | yes | server and client | 2026-07-28 |

Both are older than 7 days. Facts from the 0.6.0-beta.0 archive:

- `handleStreamableHttpRequest(HttpRequest, MCPServerFactory, ...)` serves
  one POST with a fresh server for each request. It accepts only the
  2026-07-28 revision (`_supportedVersions = {ProtocolVersion.v2026_07_28}`).
- It checks `Origin` against `allowedOrigins` and caps the body at 4 MiB.
  It leaves authentication "with the embedding HTTP server".
- It sends a Dart stack trace to the client for any error that is not an
  `RpcException`, so handlers must throw `RpcException` only.
- On stdio it still offers the legacy `initialize` handshake for older
  clients.

So the SDK fits both transports, but only as a beta. Writing our own
protocol layer is more work and more risk than a pinned beta with a spike.

## Owner decisions and the spike (2026-12-09)

The owner answered the three open questions on 2026-12-09 with "all
recommended":

1. Client registration: both, with Client ID Metadata Documents on by
   default and strict fetch limits.
2. SDK: pin `dart_mcp` 0.6.0-beta.0 if the spike passes.
3. Scope: the local server first (`mcp-v0.1.0`), the remote server in a
   later issue. That issue is
   [#51](https://github.com/NakamaDevs/atode/issues/51).

The spike (GH29-AC1) passed. The note is
[2026-12-09-mcp-client-spike.md](../research/2026-12-09-mcp-client-spike.md).
Claude Code 2.1.341 calls a tool on a `dart_mcp` 0.6.0-beta.0 server over
stdio (revision 2025-11-25, after a `server/discover` probe) and over
Streamable HTTP (revision 2026-07-28). The client registration of Claude
Code is not measured, because the spike server had no authorization. #51
measures it.

So #29 ships GH29-AC1 to GH29-AC8 and GH29-AC10. These parts changed after
the first version of this spec:

- **Package direction.** `atode_cli` depends on `atode_mcp`, not the
  reverse, because the `atode` binary holds `atode mcp serve`.
  `packages/atode_mcp` has the tools over `LinkPort` and needs only
  `atode_core` and `dart_mcp`, so the server can use it in #51 without the
  CLI. The `LinkPort` over `AtodeService` is in `atode_cli`.
- **Sign-in.** #27 is open, so the `mcp` profile signs in as the CLI does
  today: `atode login --token --profile mcp`, with a token from the web
  app. When #27 ships, the same command opens the browser.
- GH29-AC9 (the on and off switch of the desktop app) moves to #30. No
  desktop app and no setting file exist yet.
- GH29-AC11 to GH29-AC19 (the remote server) move to #51.

## Acceptance criteria

### Spike

```gherkin
Scenario: GH29-AC1 Check MCP compatibility
  Given dart_mcp is pinned to 0.6.0-beta.0
  When the spike connects Claude Code to local stdio and Streamable HTTP servers
  Then docs/research/ records each negotiated revision and the tool call results
  And the note identifies the client registration Claude Code uses
  And if Claude Code cannot use 2026-07-28 over HTTP, remote work stops for the owner's decision
```

Proof: the research note with command output.

### Tools

```gherkin
Scenario: GH29-AC2 List only the five link tools
  Given an MCP client is connected
  When the client lists tools
  Then it gets exactly save_link, search_links, list_links, get_link and set_link_state
  And each has JSON input and output schemas
```

Proof: unit test with the `dart_mcp` client over an in-memory channel.

```gherkin
Scenario: GH29-AC3 Save a link locally or remotely
  Given I supply an http or https URL and an optional title
  When I call save_link
  Then the local tool uses AtodeService and the remote tool uses the server link code
  And the result includes the ref, normalized URL and whether the link is new
  And the local server tries sync once and reports sync as synced, waits, refused or failed
  And a failed sync leaves the link in the local copy and queue and the tool still succeeds

Scenario: GH29-AC3 Reject a link with an unsupported scheme
  Given the URL uses neither http nor https
  When I call save_link
  Then the tool returns a tool error without a protocol error
```

Proof: unit test.

```gherkin
Scenario: GH29-AC4 Search links
  Given I have a query
  When I call search_links
  Then the results match GH34-AC14 with a default limit of 20 and a maximum of 100

Scenario: GH29-AC4 List and find stored links
  Given the server has links
  When I call list_links with a state filter
  Then it returns the newest links in that state
  And the default state saved excludes archived links
  And the other filters are unread, read and archived
  And get_link returns one link by ref or URL

Scenario: GH29-AC4 Refresh the local copy before reading
  Given the local server's last sync is more than 30 s old
  When a client requests a read
  Then the server tries sync once to include other devices' links and reads its local copy
```

Proof: unit test.

```gherkin
Scenario: GH29-AC5 Change a link state
  Given a client supplies a ref or URL and a state of read, unread or archived
  When it calls set_link_state
  Then the change syncs as in M11
  And an ambiguous ref produces a tool error listing the matches
```

Proof: unit test.

```gherkin
Scenario: GH29-AC6 Return safe tool errors and results
  Given a tool call fails or returns a result
  When the server builds the response
  Then a failure returns RpcException or a tool error with a short message
  And an unknown error gives only its type name
  And no error includes a stack trace, token or SQL message
  And result titles and URLs contain no control characters
```

Proof: unit test that throws inside a handler.

### Local server

```gherkin
Scenario: GH29-AC7 Serve over standard input and output
  Given the mcp profile is signed in
  When an MCP client starts atode mcp serve
  Then the server uses stdio for the protocol and only standard error for logs
  And it uses mcp or the profile named by --profile
  And closing standard input ends the server with exit code 0
  And no output or file contains the token
```

Proof: local E2E that runs the compiled
binary.

```gherkin
Scenario: GH29-AC8 Explain a missing token
  Given the mcp profile has no token
  When the client calls a tool
  Then the tool error suggests atode login --token --profile mcp using the active profile name
  And the server never opens a browser by itself
```

Proof: unit test.

```gherkin
Scenario: GH29-AC9 Respect the desktop switch
  Given the desktop MCP switch is off (#30)
  When atode mcp serve starts
  Then it exits with code 1 and writes a message to standard error
```

Proof: unit test with the setting file.

```gherkin
Scenario: GH29-AC10 Sync through the compiled server
  Given the local stack has a profile signed in with a local token
  When the E2E starts atode mcp serve from the compiled binary and calls save_link through dart_mcp
  Then the server and extension show the link
  And search_links returns a link saved by another client
```

Proof: local E2E. A run with the real Claude Code against the same local
stack is manual evidence.

### Remote server (moved to #51)

```gherkin
Scenario: GH29-AC11 Publish protected resource metadata
  Given the remote MCP server has a public origin
  When a client sends GET /.well-known/oauth-protected-resource/mcp
  Then the RFC 9728 metadata sets resource to https://<public origin>/mcp
  And authorization_servers includes the public origin
```

Proof: integration test.

```gherkin
Scenario: GH29-AC12 Publish authorization server metadata
  Given the remote MCP server has an authorization server
  When a client sends GET /.well-known/oauth-authorization-server
  Then the RFC 8414 metadata contains the #27 authorization_endpoint and token_endpoint
  And it sets code_challenge_methods_supported: ["S256"] and response_types_supported: ["code"]
  And it sets authorization_response_iss_parameter_supported: true
  And it uses the client registration choice from open question 1
```

Proof: integration test.

```gherkin
Scenario: GH29-AC13 Challenge an unauthorized MCP request
  Given the client lacks a token or has an invalid one
  When it sends POST /mcp
  Then the server returns 401 with WWW-Authenticate: Bearer resource_metadata="<metadata URL>"
  And the failure counts toward the M9 failed-authentication limit
```

Proof: integration test.

```gherkin
Scenario: GH29-AC14 Separate MCP tokens from normal client tokens
  Given an authorization request specifies resource=https://<origin>/mcp
  When the server issues a token
  Then the token is bound to that audience and /mcp accepts only that audience
  And link and account endpoints reject the MCP token
  And /mcp rejects a normal client token
```

Proof: integration test with both token kinds.

```gherkin
Scenario: GH29-AC15 Verify the issuer and code exchange
  Given an authorization response carries iss under RFC 9207
  When a token request lacks the PKCE verifier, reuses a code or arrives after 60 s
  Then the request fails
```

Proof: integration test.

```gherkin
Scenario: GH29-AC16 Enforce the existing invitation policy
  Given the account is outside the allowlist
  When it tries to sign in through /mcp
  Then sign-in fails as for other clients under M8
```

Proof: integration test.

```gherkin
Scenario: GH29-AC17 Check request origin and size
  Given the remote endpoint accepts POST requests
  When a request includes an Origin outside the allowlist
  Then the server returns 403

Scenario: GH29-AC17 Limit the request body
  Given the origin is allowed
  When a client posts a body over 1 MiB
  Then the server returns 413
```

Proof: integration test.

```gherkin
Scenario: GH29-AC18 Count tool calls against limits
  Given a client uses the MCP tools
  When it calls a tool
  Then the call counts as one request toward the M9 token limit
  And save_link also counts as one item toward the #38 item limit
```

Proof: integration test with small limits.

```gherkin
Scenario: GH29-AC19 Confirm production access
  Given the owner adds https://atode-hdd.exe.xyz/mcp to Claude Code
  When the owner signs in with real GitHub and saves a link
  Then the extension shows the link
```

Proof: manual, with redacted output in `evidence/`.

## End outputs

- `packages/atode_mcp/` with `CHANGELOG.md`, and an `mcp` entry in
  `releases.toml` (tag prefix `mcp-v`).
- `mcp-v0.1.0`: the local server ships inside the CLI binaries of the same
  commit (`atode mcp serve`). The release notes link the `cli-v` release
  and give the client set-up lines.
- A `server` minor release with `/mcp` and the metadata routes, deployed to
  exe.dev with `mise run deploy && mise run smoke && mise run e2e:deployed`.
- `docs/mcp.md`: add the local server to Claude Code
  (`claude mcp add atode -- atode mcp serve`), add the remote server, the
  tools, and the security rules.
- `docs/research/2026-12-<day>-mcp-client-spike.md` (AC1).
- Evidence: E2E output, the deployed check, and the redacted manual runs.

## Validation plan

1. The spike (AC1) runs first. It decides whether the remote part goes on.
2. Unit tests fail first for each tool (AC2 to AC6), over an in-memory
   channel with a fake `AtodeService`.
3. Integration tests fail first for the metadata, the `401`, the audience,
   and the limits (AC11 to AC18), against the local server.
4. Local E2E: AC10, and the same flow over HTTP with the stub GitHub.
5. Deployed E2E: `e2e:deployed` checks the metadata routes and the `401`.
   It cannot sign in, because that needs a person at GitHub.

Not automatic: the real GitHub sign-in and the real Claude Code runs (AC19,
part of AC1).

## Design notes

### One tool set, two hosts

```text
packages/atode_mcp/
  lib/src/tools.dart         tool schemas and handlers over a LinkPort
  lib/src/local_port.dart    LinkPort over AtodeService (atode_cli)
  lib/src/stdio_main.dart    used by `atode mcp serve`
packages/atode_server/
  lib/src/mcp/               LinkPort over the server's link code, /mcp route
```

The tree above is the first plan. The section "Owner decisions and the
spike" gives the direction that shipped: the local port and the stdio
entry are in `packages/atode_cli/lib/src/mcp/`.

`LinkPort` is the small interface the tools need: save, search, list, get,
and set state. The local port works on the CLI's local copy and syncs. The
remote port calls the server's link code for the account of the token. The
server's search is a simple `ILIKE` over title and URL for the account,
capped at 100 rows.

### Authorization for the remote server

The Atode server is both the authorization server and the resource server.
#27 gives `/authorize` and `/token` with PKCE S256 and RFC 8414 metadata.
#29 adds on top:

- RFC 9728 metadata and the `401` challenge (AC11, AC13).
- The `resource` parameter and audience-bound tokens (AC14). The client row
  gets an `audience` column. `null` means a normal client token.
- `iss` in the authorization response (AC15).
- The client registration path of open question 1.

Each sign-in creates a named client, such as `MCP: Claude Code`, that the
person sees and revokes in the web app. Tokens are stored hashed (M8) and
never logged. The GitHub token never reaches an MCP client.

### Serverpod route

Serverpod endpoints are POST calls with their own protocol, so `/mcp` is a
raw route that passes the `HttpRequest` to `handleStreamableHttpRequest`
after the guard middleware (M9) and the bearer check. If Serverpod 3.4 does
not give a raw `HttpRequest` to a route, the route runs on a separate
`HttpServer` port in the same container behind the exe.dev proxy, and
the spike says so.

## Dependencies and order

1. #34 (CLI library and binary) for the local server.
2. #27 (sign-in flow and RFC 8414 metadata) for both.
3. #10 (rate limits, done in M9) and #38 (item counting) for the remote
   server.
4. #30 bundles the binary and owns the on and off switch.

## Risks

- `dart_mcp` 0.6.0-beta.0 is a beta, and its HTTP server speaks only
  2026-07-28. A client that speaks only 2025-11-25 cannot use the remote
  server. AC1 measures this.
- Claude Code support for 2026-07-28 and for Client ID Metadata Documents is
  not verified.
- Client ID Metadata Documents make the server fetch a URL that the client
  chooses. That is a server-side request risk: allow only `https`, block
  private and loopback addresses, cap the size at 5 KiB and the time at
  3 s, and cache the document.
- An assistant can call `set_link_state` on many links. The M9 limits cap
  it, and every change syncs and can be undone.

## Open questions for the owner (answered 2026-12-09, see above)

1. **Client registration for the remote server.**
   (a) Client ID Metadata Documents, with the fetch limits above.
   (b) Pre-registered clients only: the owner adds each MCP client ID to a
   server setting. (c) Both.
   **Recommendation: (c),** with (a) on by default. The account allowlist
   still gates who can sign in. We skip Dynamic Client Registration because
   the spec deprecates it.
2. **SDK version.**
   (a) Pin `dart_mcp` 0.6.0-beta.0 for both transports.
   (b) Pin 0.5.2 (stable) for stdio now, and add the remote server when a
   stable 0.6.0 is out.
   **Recommendation: (a)** if the spike passes with Claude Code, else (b).
3. **Remote server scope for v1.**
   (a) Local and remote in `MCP server v1`.
   (b) Local first in `mcp-v0.1.0`, remote in a later issue.
   **Recommendation: (b).** The local server needs no new authorization
   code, and the remote server waits on the spike and #27.
