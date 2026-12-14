# M10 spec: the Atode web app

Issue: [#12](https://github.com/NakamaDevs/atode/issues/12).
Releases: `web-v0.1.0` for `apps/web`, and `server-v0.5.0` for the server
that serves it.

M8 ([#11](https://github.com/NakamaDevs/atode/issues/11)) added accounts,
GitHub sign-in, per-client tokens, and the account endpoint. M10 adds the web
app at `https://atode-hdd.exe.xyz/`. A signed-in user sees their saved links
and manages their clients and tokens there.

The owner decisions of M8 stay in force. The issue adds these:

- The app is Jaspr, in `apps/web`, and uses `atode_client` and the shared
  packages. It copies no logic from the extension.
- The session is the HttpOnly, Secure, SameSite cookie of M8. The app never
  puts a token in `localStorage`, `sessionStorage`, or a cookie.
- A new or rotated token is shown once, with a copy button and the text
  "You will not see this token again."

The number M9 went to rate limiting
([#10](https://github.com/NakamaDevs/atode/issues/10)) and M11 to link
updates ([#7](https://github.com/NakamaDevs/atode/issues/7)), so the web app
is M10. The admin site ([#13](https://github.com/NakamaDevs/atode/issues/13))
has its own spec, [gh-13-admin-site.md](gh-13-admin-site.md). The static files and the sign-out route sit behind the M9 rate limits,
like every other request.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID.

## Decisions

**Served by the Atode server, on the public port.** The server serves the
compiled app as static files on port 8080, next to the API. We chose this
over a second service because:

- The app and the API then have one origin. The M8 session cookie is
  `SameSite=Strict` and the account endpoint checks the `Origin` header, so
  both work with no CORS and no second cookie.
- The exe.dev proxy already sends `https://atode-hdd.exe.xyz/` to port 8080.
  A second public port would need a second share, which is a change to the
  exe.dev settings.
- The app has no server-side logic of its own, so a second process adds a
  service to run and nothing else.

**Client-side Jaspr, compiled with `dart compile js`.** The app is a Jaspr
client app. `scripts/web-build.sh` compiles `web/main.dart` with
`dart compile js -O2`, as the extension build does. Jaspr server rendering
and `jaspr_cli` are not used. The app uses `jaspr` 0.23.5, already pinned
for the extension, so M10 adds no new dependency. Jaspr 0.24 is still a beta.

As in the extension, a plain Dart controller holds the app's state and
logic, and a thin Jaspr view renders it. The controller talks to the server
through an `AccountApi` interface, so tests run it with a fake on the Dart
VM. The M10 E2E checks the rendered page in Chrome.

**Two releases.** `apps/web` is its own component, with its own version and
changelog, so it gets `web-v0.1.0`. The server changes too: it serves the
files, adds `recentLinks`, and adds sign-out. So it gets `server-v0.5.0`,
because #7 released `server-v0.3.0` and `server-v0.4.0`.
Both tags point at the same commit, because the web files ship inside the
server image and deploy with it. `releases.toml` gets a `web` component with
the tag prefix `web-v`, and both releases are cut with the release workflow
of #15. The server component also watches `apps/web`, because the image
holds the built app.

## Static files

```gherkin
Scenario: M10-AC1 Serve the web app entry page
  Given the web directory contains index.html
  When a browser sends GET / or GET /index.html
  Then the server returns 200 with index.html
  And the response includes Content-Type: text/html; charset=utf-8 and Cache-Control: no-cache
```

Proof: server test.

```gherkin
Scenario: M10-AC2 Serve static assets
  Given the web directory contains a file such as /main.dart.js or /styles.css
  When a browser requests it with GET
  Then the server returns 200 with the file and the content type for its extension
  And HEAD returns the same headers with no body
```

Proof: server test.

```gherkin
Scenario: M10-AC3 Serve only the startup file list
  Given the server read the web directory once at startup
  When a request names an unlisted path such as /../config/production.yaml, /%2e%2e/x or /missing.js
  Then the static handler passes the request to Serverpod endpoints
  And it never opens a path outside the web directory

Scenario: M10-AC3 Pass other methods to Serverpod
  Given a file appears in the startup file list
  When a client requests it with a method other than GET or HEAD
  Then the static handler passes the request to Serverpod endpoints
```

Proof: server test.

```gherkin
Scenario: M10-AC4 Set static response headers
  Given a browser requests a static file
  When the server sends the response
  Then Content-Security-Policy has these directives
    | Directive       | Value  |
    | default-src     | 'none' |
    | script-src      | 'self' |
    | style-src       | 'self' |
    | img-src         | 'self' |
    | connect-src     | 'self' |
    | form-action     | 'self' |
    | base-uri        | 'none' |
    | frame-ancestors | 'none' |
  And it includes X-Content-Type-Options: nosniff and Referrer-Policy: same-origin
```

`Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'`

Proof: server test.

`no-referrer` would be stricter, but under it the browser sends
`Origin: null` with a form POST, even to the same origin
([Fetch, "append a request Origin header"](https://fetch.spec.whatwg.org/#append-a-request-origin-header)).
The sign-out form of M10-AC7 needs the real origin. `same-origin` still
sends no referrer to another site, and each link also has
`rel="noopener noreferrer"`.

```gherkin
Scenario: M10-AC5 Start without a web build
  Given the web directory is absent
  When the server starts
  Then startup succeeds and GET / passes through to Serverpod
```

Proof: server test.

## Account endpoint additions

```gherkin
Scenario: M10-AC6 List recent links for one session
  Given the web app has a signed-in session
  When it calls account.recentLinks(limit)
  Then it receives up to limit links from that account only, including archived links
  And the newest savedAt comes first

Scenario: M10-AC6 Refuse invalid recent link requests
  Given the app requests recent links
  When it supplies a limit outside 1 to 500
  Then the server refuses the call with InvalidListRequest

Scenario: M10-AC6 Authenticate recent link requests
  Given the browser lacks the cookie or the correct Origin
  When the app calls account.recentLinks(limit)
  Then the server returns 401
```

Proof: server test.

```gherkin
Scenario: M10-AC7 Sign out from the web app
  Given a browser has a valid session
  When it sends POST /auth/sign-out with the correct Origin
  Then the server deletes the session, clears the cookie with Max-Age=0 and returns 303 to /

Scenario: M10-AC7 Keep the session on an invalid sign-out request
  Given a browser has a valid session
  When it sends POST /auth/sign-out with a wrong or missing Origin
  Then the server returns 403 and keeps the session
```

Proof: server test.

## The web app

```gherkin
Scenario: M10-AC8 Explain sign-in results
  Given the browser has no session
  When the app loads
  Then it shows "Sign in with GitHub" linking to /auth/github/start
  And ?signin=not-invited adds a message that the account has no invitation
  And ?signin=failed adds a failure message and asks the user to try again
```

Proof: controller test. Then the page removes the `signin` query from the
address ([#43](https://github.com/NakamaDevs/atode/issues/43)).
See the [callback scenarios](gh-43-github-callback.md#browser-address-and-notice)
for signed-in and signed-out browsers.

```gherkin
Scenario: M10-AC9 Show the signed-in library
  Given I have a session
  When the app loads
  Then I see my GitHub login, a sign-out button, links and clients
  And each title links to its URL in a new tab with rel="noopener noreferrer"
  And each link shows its host, saved date and state of unread, read or archived
  And an empty library shows a message
```

Proof: controller test.

```gherkin
Scenario: M10-AC10 Show client activity
  Given I have a session
  When I view the client list
  Then each client shows its label, creation date and last use date or "never"
  And a revoked client shows "revoked" and has no buttons
```

Proof: controller test.

```gherkin
Scenario: M10-AC11 Show a new token once
  Given I have a session
  When I add a client with a label
  Then the app shows the token once in a panel with a copy button
  And the panel says "You will not see this token again."
  And closing the panel removes the token from the page and app state

Scenario: M10-AC11 Report problems adding a client
  Given I have a session
  When I try to add a client
  Then the app rejects an empty label before the call
  And a server refusal displays the server's message
```

Proof: controller test.

```gherkin
Scenario: M10-AC12 Rotate with confirmation
  Given I have an active client
  When I choose "Rotate token" and confirm on the page without a browser dialog
  Then the app calls rotateToken and shows the new token once as in M10-AC11

Scenario: M10-AC12 Revoke with confirmation
  Given I have an active client
  When I choose "Revoke" and confirm on the page without a browser dialog
  Then the app calls revokeClient and shows the client as revoked
```

Proof: controller test.

```gherkin
Scenario: M10-AC13 Handle a failed call
  Given the app is open
  When a call fails
  Then a 401 after session expiry shows the sign-in view
  And any other error leaves the page in place with a message
```

Proof: controller test.

```gherkin
Scenario: M10-AC14 Leave browser storage alone
  Given the web app is open
  When I use the app
  Then it writes nothing to localStorage, sessionStorage or document.cookie
```

Proof: the M10 E2E reads all three after a token is shown.

## Build and deploy

```gherkin
Scenario: M10-AC15 Compile only release assets
  Given the web app sources are available
  When I run mise run web:build
  Then scripts/web-build.sh uses dart compile js -O2
  And build/web/ holds index.html, main.dart.js and styles.css
  And the build contains no .dart file or source map
```

Proof: script test.

```gherkin
Scenario: M10-AC16 Include the web build in the server image
  Given the web app sources are available
  When scripts/server-image.sh builds the image
  Then it builds the web app and copies it to /app/web
  And it refuses an image without app/web/index.html
  And the server uses ATODE_WEB_DIR or defaults to web in its working directory
```

Proof: script test.

```gherkin
Scenario: M10-AC17 Smoke test the deployed home page
  Given the server is deployed
  When I run mise run smoke
  Then GET / returns 200 with the CSP header and the app's title
```

Proof: smoke output.

## E2E

```gherkin
Scenario: M10-AC18 Manage clients in Chrome
  Given the local stack has the web build and a stub GitHub
  When the M10 E2E signs in through Chrome
  Then it sees a link saved with a token and reads a new client's token once
  And after rotation the old token gets 401
  And after revocation the new token gets 401
  And the test signs out and checks M10-AC14
  And build/evidence/ holds screenshots of sign-in, the signed-in view and the token panel
  And every token is blurred
```

Proof: E2E output and screenshots.

```gherkin
Scenario: M10-AC19 Confirm the deployed app
  Given the web app is deployed
  When the owner signs in once at https://atode-hdd.exe.xyz/ with real GitHub
  Then the owner sees the app
  And the M5 deployed E2E still passes
```

The owner checks the real GitHub flow manually.

Proof: E2E output, and the owner's note.

## Out of scope

Paging past the newest 500 links. Editing, deleting, or marking links from
the web app ([#7](https://github.com/NakamaDevs/atode/issues/7)). The admin
site ([#13](https://github.com/NakamaDevs/atode/issues/13)). Account
deletion. Rate limiting ([#10](https://github.com/NakamaDevs/atode/issues/10)).
