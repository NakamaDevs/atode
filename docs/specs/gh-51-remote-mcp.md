# GH-51 spec: the remote MCP endpoint with MCP authorization

Issue: [#51](https://github.com/NakamaDevs/atode/issues/51). Status: built and tested on a local server. Not deployed.

This spec is the second half of
[gh-29-mcp-server.md](gh-29-mcp-server.md). It replaces the remote criteria
GH29-AC11 to GH29-AC19 with GH51-AC1 to GH51-AC26. A table at the end
names the GH-29 criterion that each one covers.

## Goal

An MCP client that cannot start a local process adds
`https://<public origin>/mcp` and signs in through the browser. It then
has the five link tools of `packages/atode_mcp` on the account of the
person.

## What exists

- The tools, over `LinkPort`, in `packages/atode_mcp` (GH-29).
- The browser hand-off of GH-53: `/oauth/authorize`, `/oauth/consent`,
  `/oauth/token`, `/oauth/revoke`, and
  `/.well-known/oauth-authorization-server`. It has PKCE with S256, the
  `iss` parameter (RFC 9207), a one-time code of 60 seconds, and a fixed
  list of five clients.
- Device sessions (GH-54): an access token of 1 hour and a refresh token
  that rotates.
- The request guard of M9 and the item limit of #38.

## Decisions

The rules come from the MCP authorization pages of revision 2026-07-28 and
from the Client ID Metadata Document draft, read on 2026-12-14.

### 1. One authorization server, two kinds of client

The authorization server is the hand-off of GH-53. It gets a second kind
of client, the **MCP client**, beside the five fixed clients.

| | Fixed client (GH-53) | MCP client (this spec) |
|---|---|---|
| `client_id` | one of five names | an `https` URL, or an id that the server made |
| Redirect URI | from a fixed pattern | from the client's own registration |
| Consent | a passkey sign-in is the consent | always a consent page |
| Token works on | the link, account, and device endpoints | `/mcp` only |

### 2. Client registration: both types

The owner decided on 2026-12-09: both types, with Client ID Metadata
Documents first and strict fetch limits.

**Client ID Metadata Document.** The `client_id` is an `https` URL with a
path. The server gets the document from that URL.

- The URL has no fragment, no user info, no query, and a path other than
  `/`. Its port is 443.
- The server resolves the host first. It refuses the request when any
  address is not a public address: loopback, private, link-local, unique
  local, carrier-grade NAT, multicast, documentation, or unspecified. It
  then connects to the address that it checked, so a second DNS answer
  cannot change the target.
- The fetch has a time limit of 5 seconds in all, follows no redirect,
  accepts only status 200 and a JSON body, and reads at most 5 KiB.
- The document must have `client_id` equal to the URL, a `client_name`,
  and `redirect_uris`. `token_endpoint_auth_method`, when present, must be
  `none`, and the document must have no `client_secret`.
- A redirect URI that Atode does not support, such as one with an
  application scheme, is left out. A document with no redirect URI that
  Atode supports is refused.
- A good document stays in the database for 1 hour. A failure is not
  stored.
- Only a page load (`Sec-Fetch-Dest: document`, or no such header) starts
  a fetch.
- One client address starts at most 10 fetches in 10 minutes.

**Dynamic Client Registration** (RFC 7591), which the 2026-07-28 revision
marks as deprecated. `POST /oauth/register` takes `redirect_uris`,
`client_name`, and `token_endpoint_auth_method: none`. It answers with a
`client_id` of the form `atode-dcr-<43 characters>` and no secret.

- One client address registers at most 5 clients in 1 hour, and the server
  holds at most 500 registered clients that have no session.
- The cleanup deletes an MCP client that has no session 24 hours after
  its registration or its last fetch.

**Redirect URIs of an MCP client.** Each is one of:

- `https://…`. The authorize request must give it exactly.
- `http://localhost…`, `http://127.0.0.1…`, or `http://[::1]…`. The port
  of the authorize request can be different from the registered one
  (RFC 8252). The host and the path must be the same.

No redirect URI has a query, a fragment, or user info.

A client has at most 10 redirect URIs, each of at most 512 characters.

### 3. The consent page is the security boundary

Any person can make an MCP client, so its name is not trusted. An MCP
sign-in therefore always ends on the consent page, also after a passkey
sign-in. The page shows:

- the name that the client gave, with the words "This name comes from the
  client. Atode did not check it.";
- the host of the `client_id` URL, or "registered by itself" for a
  registered client;
- the host and port of the redirect URI, with a warning for a loopback
  address: "Any program on this computer can receive this sign-in.";
- what the client gets: "Read, save, and change the links of this
  account."

The code goes to the redirect URI only after "Allow".

### 4. The token is bound to `/mcp`

- The MCP resource is `https://<public origin>/mcp`, with no trailing
  slash. An MCP client can send `resource` on the authorize request and on
  the token request. When it is present, it must be that value. If not, the
  answer is `invalid_target`.
- An MCP client always gets MCP tokens, with or without `resource`,
  because it is not a client of any other endpoint. A fixed client that
  sends the MCP resource gets `invalid_target`.
- An MCP access token is `atode_mt_<43 characters>`, and an MCP refresh
  token is `atode_mr_<session id><43 characters>`. The token forms are
  different from `atode_at_` and `atode_rt_`. So the Serverpod endpoints do
  not know an MCP token, and `/mcp` does not know any other token.
- The client row of an MCP session has the kind `mcp`, and the
  `client_id` of its MCP client. Each check reads the token form and the
  kind, so a token of one kind does nothing to a session of the other
  kind.
- The one scope is `links`. A request for any other scope gets
  `invalid_scope`.
- `POST /oauth/token` takes `grant_type=refresh_token` for an MCP session.
  It rotates the refresh token like GH-54: a reused old token ends the
  session. The `device.refresh` endpoint refuses an MCP refresh token.
- An MCP session shows in the device list of the web app with the kind
  `mcp`, and "Sign out" there ends it.

### 5. `/mcp` is one stateless POST route

- The server answers `server/discover`, `tools/list`, and `tools/call`
  with `handleStreamableHttpRequest` of `dart_mcp` 0.6.0-beta.0, as in the
  spike. It keeps no MCP session between requests.
- That function serves a `dart:io` request, and Serverpod gives another
  type. So the route checks the method, the origin, the token, and the
  size. It then sends the request to an HTTP server of its own on a
  loopback port, where the SDK answers. A request reaches a tool there
  only with a one-time ticket of the route, so no other program of the
  computer can use the loopback port. The alternative was a copy of the
  SDK's header and envelope checks, which a later SDK version can change.
- The tools run on a `LinkPort` over the link store of the account. A save
  has the source `manual`. The port has no queue, so the `sync` value of a
  result is null. A state change uses the merge of M11, with a new clock
  only for the field that changed.
- `GET` and `DELETE` on `/mcp` answer 405. The server sends no event
  stream.
- A request with an `Origin` header passes only when the origin is the
  public origin. A request with no `Origin` header passes: a program that
  is not a browser sends none, and the bearer token is the protection.
- A page of another origin cannot call `/mcp`. Serverpod answers each
  preflight request itself, and its answer does not allow the MCP headers.
  So the server has no setting for more origins.
- A body over 1 MiB gets 413.

### 6. Limits

- A request with no token or a bad token counts as a failed
  authentication of M9.
- Each `tools/call` counts as one request of the token limit of M9.
- The link limit of the account (#40) applies to `save_link`. A save in a
  full account is a tool error that names the limit.
- GH29-AC18 names an item limit of #38. #38 became the batch calls, and
  the server has no item limit. The link limit of #40 is the limit of
  saved items.

### 7. Not in this spec

- MCP resources, prompts, sampling, elicitation, and event streams.
- Scopes smaller than `links`, such as read only.
- A page where a person sees and removes registered clients that have no
  session.

## Acceptance criteria

### Discovery

```gherkin
Scenario: GH51-AC1 Publish protected resource metadata
  Given the server has a public origin
  When a client sends GET /.well-known/oauth-protected-resource/mcp or GET /.well-known/oauth-protected-resource
  Then the answer is 200 with resource https://<public origin>/mcp
  And authorization_servers holds only the public origin
  And scopes_supported is ["links"] and bearer_methods_supported is ["header"]
```

```gherkin
Scenario: GH51-AC2 Publish authorization server metadata
  Given the server has a public origin
  When a client sends GET /.well-known/oauth-authorization-server
  Then the metadata keeps the GH-53 values for the issuer, the endpoints, S256, and authorization_response_iss_parameter_supported
  And client_id_metadata_document_supported is true
  And registration_endpoint is https://<public origin>/oauth/register
  And grant_types_supported is ["authorization_code", "refresh_token"]
  And scopes_supported is ["links"]
```

```gherkin
Scenario: GH51-AC3 Challenge a request with no good token
  Given a request to POST /mcp has no token, a token of another form, an ended token, or a token of a revoked client
  When the server reads the request
  Then the answer is 401 with WWW-Authenticate: Bearer resource_metadata="https://<public origin>/.well-known/oauth-protected-resource/mcp", scope="links"
  And the failure counts toward the failed-authentication limit of M9
```

### Client ID Metadata Documents

```gherkin
Scenario: GH51-AC4 Accept a client from its metadata document
  Given a document at an https URL has client_id equal to that URL, a client_name, and redirect_uris
  When an authorize request names that URL as client_id with one of its redirect URIs
  Then the server stores the client and shows the sign-in page
  And a second request inside 1 hour makes no second fetch
```

```gherkin
Scenario: GH51-AC5 Refuse a client_id URL that is not allowed
  Given a client_id is a URL
  When it uses http, has a fragment, a query, user info, a port other than 443, or no path other than /
  Then the server makes no fetch
  And the browser gets an error page, not a redirect
```

```gherkin
Scenario: GH51-AC6 Never fetch from a private address
  Given the host of a client_id URL resolves to an address that is not public
    | Address          |
    | 127.0.0.1        |
    | ::1              |
    | 10.0.0.5         |
    | 172.16.0.1       |
    | 192.168.1.1      |
    | 169.254.169.254  |
    | 100.64.0.1       |
    | fc00::1          |
    | fe80::1          |
    | ::ffff:127.0.0.1 |
    | 0.0.0.0          |
  When an authorize request names that URL
  Then the server opens no connection
  And the browser gets an error page

Scenario: GH51-AC6 Connect only to the address that was checked
  Given the host resolves to one public address and one private address
  When an authorize request names that URL
  Then the server opens no connection
```

```gherkin
Scenario: GH51-AC7 Refuse a bad metadata answer
  Given the server fetches a metadata document
  When the answer is a redirect, a status other than 200, a body over 5 KiB, a body that is not a JSON object, or it takes more than 5 seconds
  Then the browser gets an error page
  And the server stores no client

Scenario: GH51-AC7 Refuse a bad metadata document
  Given the server fetched a JSON object
  When client_id is not the URL, client_name is missing or has a control character, redirect_uris is missing or has no URI that Atode supports, or token_endpoint_auth_method is not none
  Then the browser gets an error page
  And the server stores no client
```

```gherkin
Scenario: GH51-AC8 Limit the fetches of one address
  Given one client address started 10 metadata fetches in 10 minutes
  When it sends an authorize request that needs a fetch
  Then the answer is 429 and the server makes no fetch
```

### Dynamic Client Registration

```gherkin
Scenario: GH51-AC9 Register a client
  Given a JSON body has redirect_uris that follow the rules and a client_name
  When a client sends POST /oauth/register
  Then the answer is 201 with a client_id of the form atode-dcr-<43 characters>, the redirect_uris, the client_name, and token_endpoint_auth_method none
  And the answer has no client_secret

Scenario: GH51-AC9 Refuse a bad registration
  Given a registration has no redirect_uris, a redirect URI that breaks the rules, more than 10 of them, a client_name over 80 characters or with a control character, or an authentication method other than none
  When a client sends POST /oauth/register
  Then the answer is 400 with invalid_redirect_uri or invalid_client_metadata
```

```gherkin
Scenario: GH51-AC10 Limit registrations
  Given one client address registered 5 clients in 1 hour, or the server holds 500 registered clients with no session
  When a client sends POST /oauth/register
  Then the answer is 429 and the server stores no client

Scenario: GH51-AC10 Delete a registration that nobody used
  Given an MCP client has no session, and its registration or last fetch is 24 hours old
  When the cleanup runs
  Then the client is deleted
  And an MCP client with a session stays
```

### Authorize and consent

```gherkin
Scenario: GH51-AC11 Match the redirect URI of an MCP client
  Given an MCP client has the redirect URI http://localhost:53000/callback
  When the authorize request gives http://localhost:61234/callback
  Then the request passes

Scenario: GH51-AC11 Refuse a redirect URI that is not registered
  Given an MCP client has the redirect URIs http://localhost/callback and https://app.example/cb
  When the authorize request gives a loopback URI with another path, another loopback host, an https URI with another port, path, or query, or any other URI
  Then the browser gets an error page, not a redirect
```

```gherkin
Scenario: GH51-AC12 Always ask for consent
  Given an authorize request of an MCP client waits
  When a person signs in with a passkey or with GitHub
  Then the browser shows the consent page and the client gets no code
  And the page shows the client name as not checked, the host of the client_id or "registered by itself", the redirect host and port, and what the client gets
  And a loopback redirect has the warning for programs on this computer

Scenario: GH51-AC12 Give the code only after Allow
  Given the consent page of an MCP client shows
  When the person selects Allow
  Then the browser goes to the redirect URI with code, state, and iss
  And Deny sends error=access_denied with state and iss
```

```gherkin
Scenario: GH51-AC13 Keep the rules of the fixed clients
  Given a fixed client of GH-53 starts a sign-in
  When the person signs in with a passkey
  Then the client gets its code with no consent page, as before
  And every GH-53 test passes without a change
```

```gherkin
Scenario: GH51-AC14 Enforce the invitation policy
  Given a GitHub user is not in the allowlist and has no account
  When that user signs in for an MCP client
  Then the sign-in fails as for every other client under M8
  And the client gets no code
```

### Tokens

```gherkin
Scenario: GH51-AC15 Bind the token to the MCP resource
  Given an MCP client finished the consent
  When it trades the code at POST /oauth/token with its verifier, redirect URI, and client_id
  Then it gets an access token atode_mt_…, a refresh token atode_mr_…, token_type Bearer, expires_in, and scope links
  And POST /mcp accepts the access token
  And the link, account, and device endpoints answer 401 for it
  And POST /mcp answers 401 for an atode_at_ token and for an API token

Scenario: GH51-AC15 Refuse a wrong resource or scope
  Given an authorize or token request of an MCP client
  When resource is present and is not https://<public origin>/mcp, or scope names something other than links
  Then the answer is invalid_target or invalid_scope
  And a fixed client that sends the MCP resource gets invalid_target
```

```gherkin
Scenario: GH51-AC16 Keep the code exchange strict
  Given an MCP client has a code
  When the token request has no verifier, a wrong verifier, another redirect URI, another client_id, a used code, or a code older than 60 seconds
  Then the answer is invalid_grant
  And a second use of a traded code ends the session that the first use made
```

```gherkin
Scenario: GH51-AC17 Rotate the refresh token
  Given an MCP client has a refresh token
  When it sends grant_type=refresh_token with its client_id
  Then it gets a new access token and a new refresh token, and the old access token stops
  And a refresh token of another client_id, of an ended session, or of a device session gets invalid_grant

Scenario: GH51-AC17 End the session on reuse
  Given an MCP refresh token was rotated and the grace time of GH-54 passed
  When a client sends the old token
  Then the session ends and both clients must sign in again

Scenario: GH51-AC17 Keep MCP tokens out of the device endpoint
  Given an MCP refresh token
  When a client sends it to device.refresh
  Then the answer is 401 and the session stays
```

```gherkin
Scenario: GH51-AC18 Show and end the session in the web app
  Given an MCP client signed in
  When the person opens the device list of the web app
  Then the list has the client with the kind mcp and its name
  And "Sign out" for it makes POST /mcp answer 401 for its token
  And POST /oauth/revoke with its access or refresh token does the same
```

### The MCP endpoint

```gherkin
Scenario: GH51-AC19 List the five tools
  Given a client has an MCP access token
  When it sends server/discover and tools/list to POST /mcp with revision 2026-07-28
  Then it gets exactly save_link, search_links, list_links, get_link, and set_link_state
  And each has the input and output schema of the local server
```

```gherkin
Scenario: GH51-AC20 Work on the links of the account
  Given two accounts each have an MCP token
  When one calls save_link and then search_links, list_links, get_link, and set_link_state
  Then each result holds only links of that account
  And the link.changes feed of that account has the save and the state change
  And the other account sees none of them
```

```gherkin
Scenario: GH51-AC21 Check the origin, the method, and the size
  Given the server takes POST /mcp
  When a request has an Origin that is not the public origin
  Then the answer is 403 and no tool runs

Scenario: GH51-AC21 Pass a request with no Origin
  Given a request has a good token and no Origin header
  When it reaches POST /mcp
  Then the tool runs

Scenario: GH51-AC21 Refuse other methods and large bodies
  Given the server takes POST /mcp
  When a client sends GET or DELETE, or a POST body over 1 MiB
  Then the answer is 405 for the method and 413 for the body
```

```gherkin
Scenario: GH51-AC22 Count tool calls against the limits
  Given the token limit of M9 and the link limit of #40 are small
  When a client calls tools up to a limit
  Then each tools/call counts as one request of the token limit
  And the call over the limit gets 429
  And save_link in a full account is a tool error that names the limit
```

```gherkin
Scenario: GH51-AC23 Keep secrets out of logs and errors
  Given the server serves MCP and OAuth requests
  When a request fails or passes
  Then no log line, error page, or tool error holds a token, a code, a verifier, or a state value
  And an error page never shows text of a metadata document other than the checked client name
```

### End to end

```gherkin
Scenario: GH51-AC24 Sign in with a real MCP client on a local server
  Given a local server with a synthetic account
  When Claude Code adds the /mcp URL, signs in through the browser, and calls save_link
  Then the tool answers and the link is in the account
  And the note records which registration type and redirect URI Claude Code used

Scenario: GH51-AC24 Confirm production access
  Given the owner adds https://atode.nakamadevs.com/mcp to Claude Code
  When the owner signs in and saves a link
  Then another client of the account shows the link
  And the evidence holds no token, code, or account data
```

```gherkin
Scenario: GH51-AC25 The deploy check reads the MCP routes
  Given a deployed server
  When mise run smoke runs
  Then the protected resource metadata names the /mcp URL and the public origin
  And a call to /mcp with no token gets 401 with the URL of that metadata
  And a rate limited answer does not fail the check
```

```gherkin
Scenario: GH51-AC26 The migration keeps the parts of the migrations before it
  Given a database with every earlier migration, a client, and a link with customAttributes
  When the GH-51 migration runs
  Then the table backup_report and the columns of link do not change
  And the customAttributes value and its GIN index stay
  And the client row has no oauthClientId and the table oauth_client is empty

Scenario: GH51-AC26 Check the schema of production after the deploy
  Given a deploy that applied more than one migration
  When mise run schema:deployed runs
  Then it passes only when the database is at the newest migration
  And the tables backup_report and oauth_client and the column client.oauthClientId exist
  And the column link.customAttributes is jsonb with its GIN index
  And the SQL runs in a read-only transaction and reads no row of a person
```

Proof: unit tests for the URL, address, document, and redirect rules
(`test/mcp_clients_test.dart`) and for the fetcher
(`test/metadata_fetcher_test.dart`). Integration tests on a database for
the routes, with the real fetcher behind a fake name lookup, a software
passkey, the stub GitHub, and the `dart_mcp` client over HTTP
(`test/integration/mcp_authorization_test.dart`, `mcp_limits_test.dart`,
and `mcp_off_test.dart`). The run with Claude Code on a local server is
manual evidence in
[the research note](../research/2026-12-14-claude-code-remote-mcp.md). It
signed in with the stub GitHub, not with a passkey. `scripts/test_smoke.py`
covers GH51-AC25. `test/integration/mcp_migration_test.dart` and
`scripts/test_schema_deployed.py` cover GH51-AC26. The production scenario
is an owner step.

## Mapping to GH-29

| GH-29 | This spec |
|---|---|
| GH29-AC11 | GH51-AC1 |
| GH29-AC12 | GH51-AC2, AC4 to AC10 |
| GH29-AC13 | GH51-AC3 |
| GH29-AC14 | GH51-AC15, AC17 |
| GH29-AC15 | GH51-AC12, AC16 |
| GH29-AC16 | GH51-AC14 |
| GH29-AC17 | GH51-AC21 |
| GH29-AC18 | GH51-AC22 |
| GH29-AC19 | GH51-AC24 |

## Data

- `oauth_client`: one row for each MCP client. `clientId` (unique),
  `source` (`cimd` or `dcr`), `name`, `redirectUris`, `fetchedAt` for a
  metadata document, `addressHash` of the registering address,
  `createdAt`.
- `client`: adds `oauthClientId`. An MCP session has the kind `mcp`, the
  method of the sign-in, and the `client_id` of its MCP client.
- `authorization_request`: no change. `clientKind` holds the `client_id`
  of the MCP client.

One migration adds the table and the column. It changes no row.

## Settings

- `ATODE_MCP`: `off` removes `/mcp`, the registration route, and the MCP
  values of the metadata. The default is on.
