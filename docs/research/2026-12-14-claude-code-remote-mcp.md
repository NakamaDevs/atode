# Claude Code with the remote Atode MCP endpoint

Date: 2026-12-14. Issue: [#51](https://github.com/NakamaDevs/atode/issues/51),
criterion GH51-AC24. Spec: [gh-51-remote-mcp.md](../specs/gh-51-remote-mcp.md).
This note answers the open point of the
[2026-12-09 spike](2026-12-09-mcp-client-spike.md): the client registration
that Claude Code uses.

## Result

Claude Code 2.1.347 signs in to the remote endpoint of a local Atode server
and calls its tools.

| Question | Answer |
|---|---|
| Client registration | A Client ID Metadata Document. Claude Code did not call `/oauth/register`. |
| `client_id` | `https://claude.ai/oauth/claude-code-client-metadata` |
| Redirect URI of the request | `http://localhost:<free port>/callback` |
| Redirect URIs of the document | `http://localhost/callback` and `http://127.0.0.1/callback` |
| `resource` | Sent on the authorize request: the `/mcp` URL of the server |
| `scope` | `links`, from the `WWW-Authenticate` header and the metadata |
| PKCE | S256 |
| `state` and `iss` | Claude Code sends `state`, and accepts the answer with `iss` |

So the loopback rule of the spec is necessary: the port of the request is
not the port of the registered URI.

## What ran

- Claude Code 2.1.347 on macOS.
- The server of this branch on `http://localhost:8351`, from `mise run dev`
  with `ATODE_DEV_PORT=8351`. Its GitHub is the stub of the development
  stack, which signs in the account `atode-dev-owner`. No real account and
  no real link.
- `claude mcp add --transport http --scope local atode-gh51 http://localhost:8351/mcp`
  in an empty folder, then `claude mcp login --no-browser atode-gh51`.
- A script walked the pages as a browser does: the authorize page, the
  stub GitHub, the consent page, Allow, and the redirect to the callback
  port of Claude Code. It printed no code, state, token, or cookie.
- The server got the metadata document from `claude.ai` over the internet.
  That is the only call to a system outside this computer, other than the
  model calls of Claude Code.

## The sign-in

The authorize request, with the two one-time values replaced:

```text
response_type=code
client_id=https://claude.ai/oauth/claude-code-client-metadata
code_challenge=<43 characters>
code_challenge_method=S256
redirect_uri=http://localhost:61722/callback
state=<43 characters>
scope=links
resource=http://localhost:8351/mcp
```

The steps and their answers:

```text
authorize page: 200
 client: Claude Code | from: claude.ai | returns to: localhost port 61722
 says the name is not checked: True | loopback warning: True
github start: 302
stub github: 302
github callback: 302 -> /oauth/consent
consent page: 200
 client: Claude Code | from: claude.ai | returns to: localhost port 61722 | account: atode-dev-owner
 gets: Read, save, and change the links of this account.
allow: 200 -> redirect to http://localhost:61722/callback with ['code', 'iss', 'state'] | iss: ['http://localhost:8351']
claude code callback: 200
claude mcp login says: ['Authenticated with "atode-gh51". Its tools are now available in Claude Code.']
```

`claude mcp get atode-gh51` then showed `Status: ✔ Connected`.

## The tool calls

```sh
claude -p 'Call the tool mcp__atode-gh51__save_link with url "https://atode-test.example/gh51-claude-code" and title "GH-51 E2E". Then call mcp__atode-gh51__search_links with query "gh51". Then call mcp__atode-gh51__set_link_state with that ref and state "read". Reply with only: the ref, the value of created, and the final state.' \
  --allowedTools mcp__atode-gh51__save_link,mcp__atode-gh51__search_links,mcp__atode-gh51__set_link_state
```

Claude Code answered `ref: 1a8b3806, created: true, state: read`.

Another client of the same account then got the link from `link.list`,
with the API token of the development stack: the URL, the title
`GH-51 E2E`, and a read time.

The database rows after the run:

```text
client:       kind mcp | label Claude Code | method github | oauthClientId https://claude.ai/oauth/claude-code-client-metadata
link:         source manual
oauth_client: source cimd | name Claude Code | redirectUris ["http://localhost/callback","http://127.0.0.1/callback"]
```

## Not measured

- A sign-in with a passkey. The integration tests cover it with a software
  authenticator.
- Dynamic Client Registration with a real client. Claude Code did not use
  it. The integration tests cover the route.
- A refresh of the token by Claude Code. The access token works for 1 hour,
  and the run was shorter.
- Production. GH51-AC24 has that as an owner step.

## After the run

`claude mcp logout atode-gh51`, `claude mcp remove atode-gh51 -s local`,
and `mise run dev:stop -- --reset`, which removes the data volume.
