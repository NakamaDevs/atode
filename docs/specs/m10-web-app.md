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

**M10-AC1.** Given a web directory with `index.html`, when a browser sends
`GET /` or `GET /index.html`, then the server answers 200 with `index.html`,
`Content-Type: text/html; charset=utf-8`, and `Cache-Control: no-cache`.
Proof: server test.

**M10-AC2.** Given the web directory, when a browser sends `GET` for a file in
it, such as `/main.dart.js` or `/styles.css`, then the server answers 200
with the file and the content type of its extension. A `HEAD` request gets
the same headers and no body. Proof: server test.

**M10-AC3.** Given the web directory, when a request names a path that is not
one of its files at start, such as `/../config/production.yaml`,
`/%2e%2e/x`, or `/missing.js`, or uses a method other than `GET` or `HEAD`,
then the static handler does not answer it. The request goes on to the
Serverpod endpoints. The set of files is read once at start, so a request can
never open a path outside the directory. Proof: server test.

**M10-AC4.** Given any static answer, then it has these headers:
`Content-Security-Policy: default-src 'none'; script-src 'self';
style-src 'self'; img-src 'self'; connect-src 'self'; form-action 'self';
base-uri 'none'; frame-ancestors 'none'`, `X-Content-Type-Options: nosniff`,
and `Referrer-Policy: same-origin`. Proof: server test.

`no-referrer` would be stricter, but under it the browser sends
`Origin: null` with a form POST, even to the same origin
([Fetch, "append a request Origin header"](https://fetch.spec.whatwg.org/#append-a-request-origin-header)).
The sign-out form of M10-AC7 needs the real origin. `same-origin` still
sends no referrer to another site, and each link also has
`rel="noopener noreferrer"`.

**M10-AC5.** Given no web directory, when the server starts, then it starts,
and `GET /` goes on to Serverpod as before. Proof: server test.

## Account endpoint additions

**M10-AC6.** Given a signed-in session, when the app calls
`account.recentLinks(limit)`, then it gets up to `limit` links of the
session's account, archived ones included, newest `savedAt` first. A `limit`
outside 1 to 500 is refused with `InvalidListRequest`. Links of another
account never show. Without the cookie or the right `Origin`, the call gets
401. Proof: server test.

**M10-AC7.** Given a signed-in session, when the browser sends
`POST /auth/sign-out` with the right `Origin`, then the server deletes the
session, clears the cookie (`Max-Age=0`), and answers 303 to `/`. With a
wrong or missing `Origin`, it answers 403 and keeps the session. Proof:
server test.

## The web app

**M10-AC8.** Given no session, when the app loads, then it shows a "Sign in
with GitHub" link to `/auth/github/start`. With `?signin=not-invited` in the
address it also says the account is not invited. With `?signin=failed` it
says that sign-in failed and asks to try again. Proof: controller test.
Then the page removes the `signin` query from the address
([#43](https://github.com/NakamaDevs/atode/issues/43)).

**M10-AC9.** Given a session, when the app loads, then it shows the GitHub
login, a sign-out button, the links, and the clients. Each link shows its
title as a link to its URL (`rel="noopener noreferrer"`, new tab), its site
(the host), its saved date, and its state: unread, read, or archived. With no
links, it says so. Proof: controller test.

**M10-AC10.** Given a session, then each client shows its label, created
date, last used date ("never" when none), and "revoked" for a revoked client.
A revoked client has no buttons. Proof: controller test.

**M10-AC11.** Given a session, when the user adds a client with a label, then
the app shows the new token once, in a panel with a copy button and the text
"You will not see this token again." When the user closes the panel, the
token leaves the page and the app state. An empty label is refused before
the call. A server refusal shows its message. Proof: controller test.

**M10-AC12.** Given an active client, when the user clicks "Rotate token" and
then confirms on the page, then the app calls `rotateToken` and shows the new
token once, as in M10-AC11. "Revoke" also asks for a confirmation on the page,
then calls `revokeClient` and shows the client as revoked. Neither uses a
browser dialog. Proof: controller test.

**M10-AC13.** Given a session that ends while the app is open, when a call
gets 401, then the app shows the sign-in view. Any other failure shows a
message and keeps the page. Proof: controller test.

**M10-AC14.** Given the app, then it stores nothing in `localStorage`,
`sessionStorage`, or `document.cookie`. Proof: the M10 E2E reads all three
after a token is shown.

## Build and deploy

**M10-AC15.** Given `mise run web:build`, then `scripts/web-build.sh`
compiles the app with `dart compile js -O2` into `build/web/`, with
`index.html`, `main.dart.js`, and `styles.css`, and no `.dart` file or source
map. Proof: script test.

**M10-AC16.** Given `scripts/server-image.sh`, then it builds the web app and
copies it to `/app/web` in the image, and refuses an image without
`app/web/index.html`. The server reads the web directory from
`ATODE_WEB_DIR`, by default `web` in its working directory. Proof: script
test.

**M10-AC17.** Given the deployed server, when `mise run smoke` runs, then
`GET /` answers 200 with the CSP header and the app's title. Proof: smoke
output.

## E2E

**M10-AC18.** Given the local stack with the web build and a stub GitHub, when
the M10 E2E runs in Chrome, then it signs in, sees a link that a token saved,
adds a client and reads its token once, rotates it and checks that the old
token gets 401, revokes it and checks that the new token gets 401, signs out,
and checks M10-AC14. It saves screenshots of the sign-in view, the signed-in
view, and the token panel to `build/evidence/`, with every token blurred out.
Proof: E2E output and screenshots.

**M10-AC19.** Given the deployed server, then the M5 deployed E2E still passes,
and the owner signs in once at `https://atode-hdd.exe.xyz/` and sees the
app. Real GitHub sign-in cannot be automated, so this check is manual. Proof:
E2E output, and the owner's note.

## Out of scope

Paging past the newest 500 links. Editing, deleting, or marking links from
the web app ([#7](https://github.com/NakamaDevs/atode/issues/7)). The admin
site ([#13](https://github.com/NakamaDevs/atode/issues/13)). Account
deletion. Rate limiting ([#10](https://github.com/NakamaDevs/atode/issues/10)).
