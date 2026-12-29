# Changelog

All notable changes to the Atode server, and to its deploy files in `deploy/`,
are recorded here. The format follows
[Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and the
versions follow [Semantic Versioning](https://semver.org/). Each change adds a
`- ` line under `[Unreleased]`, in a `### Added`, `### Changed`, `### Fixed`,
or other Keep a Changelog subsection. The release workflow moves those lines
under the new version. See `docs/releasing.md`.

## [Unreleased]

### Changed

- `deploy/selfhost/compose.yaml` uses the image of server 0.18.0 (#113).

## [0.18.0] - 2026-12-29

### Added

- The Android app can sign in with a passkey and through the hand-off, as
  the client `atode-android` (#22). Its redirect is
  `https://<public host>/app/oauth/android` only.
- `ATODE_ANDROID_APPS` also gives the passkey origins of the Android app.
  They work only for a challenge of that app. When a passkey signed another
  origin, the log has that origin (#22).
- `deploy/compose.yaml` sets `ATODE_ANDROID_APPS` to the three Play app
  signing certificates, so `/.well-known/assetlinks.json` answers (#22).

### Changed

- `deploy/selfhost/compose.yaml` uses the image of server 0.17.1 (#113).
- The self-hosting guide says that you make a token in "Settings", as in the
  web app since server 0.17.0 (#113, #133).
- The privacy policy says that the Android app keeps the shared text and its
  subject in a private folder until it has processed the share, and that
  Android backup and device transfer leave out this folder (#169).

## [0.17.1] - 2026-12-28

### Changed

- The privacy policy has the effective date December 28, 2026 (#132).
- The privacy policy names more of what the Chrome extension does (#132): the
  popup asks for the active tab when it opens, each read sends the version of
  the extension, and a sign-in that is not finished stays in the browser for
  a short time.
- The privacy policy names the Android app (#132): the copy of the links on
  the device, the encrypted store of the device token, and the backup of the
  device, which can hold the links and not the token.
- The privacy policy says that the backup of an iPhone or iPad can hold the
  copy of the links (#132).

### Fixed

- `deploy/selfhost/compose.yaml` also allows the ID of the Chrome Web Store
  version, so its "Sign in" works on a self-hosted server (#168). On an
  existing server, download the new file and start again.

## [0.17.0] - 2026-12-28

### Changed

- The source of the bundled web app has an optional part for the offline
  demo (#147). The server image does not contain the demo, so nothing changes
  for the user.
- The bundled web app opens Saved links first and moves account controls
  to Settings. Its navigation uses the shared shadcn design tokens (#133).
- The shared packages can list the sessions of a local copy (#126).
  Nothing changes for the user.
- `deploy/selfhost/compose.yaml` uses the image of server 0.16.1 (#113).
- The shared backup package can write a backup in parts (#94). The server
  does not use it, so nothing changes for the user.

### Fixed

- A YouTube page is one link when only `si`, `pp`, `feature`, or
  `ab_channel` differs, or `ybp` on a plan page such as `/premium/student`
  (#102). `ybp` stays on `/premium`, where it can select the plan.

## [0.16.1] - 2026-12-22

### Added

- `deploy/selfhost/compose.yaml` and `docs/self-hosting.md` start your own
  server with Docker (#113). A command prints the invite for the first
  account, so you need no GitHub OAuth App. It uses the image of server
  0.16.0.
- A save that a client made with no connection clears nothing on a link
  that the server already has (#111). Before, the link lost its tags, read
  time, archive time, favorite, and `customAttributes` when the client sent
  the save later. This corrects each client that is installed now: the
  Chrome extension, the mobile app, the desktop app, and the CLI.
- `GET /privacy` shows the Atode privacy policy as HTML, with no sign-in,
  no script, and no web app build (#84, GH84-AC8). The text is
  `docs/privacy-policy.md`; `tool/write_privacy_policy.dart` copies it into
  the server, and a test keeps the copy equal to the file.

## [0.16.0] - 2026-12-19

### Changed

- The build refuses a worktree with no `.dart_tool/package_config.json`. Dart
  would silently use the packages of another checkout. Nothing changes for
  the user.

### Added

- `account.deleteAccount` deletes the account of the web session and all
  its data in one transaction (#105). It needs a session that began at most
  10 minutes ago and the typed account name. A device token cannot delete,
  and the account of the server token is refused. A write that waits during
  the deletion gets 401 and stores nothing.
- `account.startExport`, `account.exportStatus`, and `POST /account/export`
  give a signed-in person one zip with all their data (#106). `atode
  restore` reads the unpacked folder. The server keeps the file for 24
  hours, and deletes it with the account or at a new start.
- The nightly backup deletes each `before-<release>` dump after 28 days and
  each nightly dump after 7 days (#105). It does so only after a good new
  dump.
- `/auth/github/start?return=/delete-account` goes back to that page after
  the sign-in (#105). Any other `return` value goes to `/`.
- `account.listSessions`, `account.renameSession`, and
  `account.removeSession` give the web app its Sessions page (#109). A
  session is the links with one tag `session:<name>`. A rename and a
  removal change only this tag, and go to the other clients.
- The sign-in window of the clients takes an invite (#110). A person with no
  account opens "Have an invite? Make an account", pastes the invite link or
  its code, makes a passkey, saves the recovery code, and selects Allow. The
  client then gets its one-time code as after any sign-in. The invite rules
  and the failure limit are those of the web app. The registration belongs
  to the pending request of that browser, makes no web session, and does not
  use up the invite when the request ended. GitHub still makes an account
  only for an ID in `ATODE_ALLOWED_GITHUB_IDS`.
- `account.findLinks` gives the web app the search and the filters of
  `link.find`, through the session cookie (#99). It runs the same checks
  and the same query, so the pages, the cursors, and the refusals are the
  same. The web app has no API token, so it cannot call `link.find`.
- `link.find` searches and filters all links of the account, one page
  at a time (#97). It takes a `LinkQuery`: text words, read and
  archived, tags, highlights, article text, source, a saved date range,
  and a `customAttributes` object that the link must contain. A text
  word matches the start of a word in the title, the URL, the tags, the
  summary, the note, the highlights, or the first 100,000 characters of
  the article text. The migration `20261215183000000-link-search` adds
  the function `atode_link_search` and the GIN indexes `link_search_idx`
  and `article_search_idx`. Serverpod logs a "Missing Index" warning for
  each at start, as for `link_custom_attributes_idx`.
- `link.changes` takes `omit`, a list of at most 8 namespace names (#77).
  Each state of the page then has its `customAttributes` without those
  namespaces. The database removes them, and the clocks stay the same.
  A call with no `omit` is as before, so each released client works.
- A mirror server can follow the main server and take over (#86). With
  `ATODE_MIRROR=true`, the server waits while its database is a
  PostgreSQL standby: it answers 503 with `Retry-After: 30` to every
  request but `GET /mirror/status`, which gives the role and the replay
  delay. When the database is promoted, the server starts as the main
  server by itself. `deploy/mirror/` has the compose file and the setup,
  standby, and promote scripts, and `docs/mirror.md` is the guide. The
  main Postgres publishes port 5432 only when `shared/replication.env`
  names the Tailscale address of the host. Without that file and without
  `ATODE_MIRROR`, nothing changes.

## [0.15.0] - 2026-12-15

- The iOS app can sign in with GitHub through the browser hand-off (#22).
  The client `atode-ios` takes only the redirect
  `https://<public host>/app/oauth/ios`. That page tells the person to go
  back to the app, and never shows the code. The Apple file adds
  `applinks` with that path only. Android follows with #67.
- A client with a token can read its newest links and search them:
  `link.recent` and `link.search` (#77). Each gives pages of at most 100
  links that are not archived, newest first, with no `customAttributes`.
  The Chrome extension uses them in place of a full sync.
- `link.putAttributes` merges a write to the `atode` namespace with the
  stored value by highlight, in the transaction that holds the link write
  lock (#83). So two devices that write the note and the highlights of
  one link at the same time keep the work of both. Other namespaces are
  still replaced. Desktop 0.8.0 and 0.9.0 delete a highlight by leaving
  it out, so such a delete no longer removes it from the server.

### Added

- Article text of a link has its own table, `article`, with one row for
  each link (#41 step 3). The new `article` endpoint reads one article
  (`read`), up to 50 (`readMany`), a page of digests for a backup
  (`digests`), and stores up to 50 articles of 1 MiB in all (`put`). An
  article write is not in the sync feed, so no client changes. A link
  that becomes a tombstone loses its article. The server takes requests
  up to 3 MiB, from 512 KiB, so a batch of 1 MiB of Markdown fits.
  Migration `20261215053420144-article-text` adds the table.
- `account.archivedPage(cursor, limit)` gives the archived links one page
  at a time, newest archive first (#69). The cursor holds the archive
  time and the row id, so a delete between two pages skips no row. A new
  index on `link` (`accountId`, `archivedAt`, `id`) keeps a page under
  1 ms with 142,000 archived links. Migration
  `20261215074340835-link-archived-at-index` adds only the index.
  `account.archivedLinks` stays for older web builds.

### Changed

- `atode_core` merges the `atode` namespace of a link by highlight
  (#82). This component does not write the namespace, so nothing changes
  for the user.

## [0.14.0] - 2026-12-15

- Answers go out with gzip when the client asks for it (#79). This covers
  the sync pages, the other API answers, the web app files, and the MCP
  answers of at least 1,024 bytes, of a text, JSON, JavaScript, XML, or
  SVG type. A streamed answer goes out as it is. Every client already asks
  for gzip and decodes it, so no client changes.
- The remote MCP server reports the version of `atode_mcp`, now 0.4.0
  (#69). Its tools do not change, and no tool deletes a link.

### Added

- The setting `ATODE_MIN_CLIENT_VERSIONS` (#77). With it, `link.changes`
  and `link.list` refuse a client build below a minimum version with
  `ClientUpdateRequired` ("Update Atode"), so an old client does not start
  a full pull of a large account. Both calls take the new optional
  parameter `build`. With no setting, nothing changes.
- The index `link_account_saved_at_idx` on `link (accountId, savedAt)`,
  in the migration `20261215022900183-link-saved-at-index` (#77). The
  newest-first lists of the web app and of the MCP tools read it and no
  longer sort every link of the account.

### Fixed

- The remote MCP tools `search_links`, `list_links`, and `get_link` by ref
  no longer load every link of the account for each call (#77). With
  150,000 links, a search took about 5 seconds and the server grew to
  722 MiB. It now takes at most 0.3 seconds, and the server stays at
  70 MiB.

## [0.13.0] - 2026-12-15

- A device reports each backup with `backup.report`, and the web session
  reads the last report of each client with `account.listBackupReports`
  (#71). A report has no link data. The new `backup_report` table keeps one
  row for each client. The migration `20261215001801185-backup-reports`
  adds it.
- Each link has `customAttributes`, a `jsonb` object of namespaces for data
  that has no own column, and an `attributesChangedAt` clock (#41). The
  migration `20261214205842728-custom-attributes` adds both columns and a
  GIN index (`jsonb_path_ops`) to `link`. `save`, `update`, `list`, and
  `changes` carry the field. The new call `link.putAttributes` replaces one
  namespace of stored links and never changes their other fields. Serverpod
  logs one expected warning on start, `Missing Column "customAttributes"`,
  because the column is not in the model.
- The web app in the image has the archive view, with single and bulk
  delete (#69).
- The web app can list the archived links and delete them (#69):
  `account.archivedLinks` and `account.deleteArchivedLinks`. A delete
  takes only archived links, at most 100 in one call. It keeps the row as
  a tombstone, so the other clients drop the link at their next sync.
- The iOS app can sign in with a passkey and get a device session (#22).
  `POST /auth/passkey/options` takes `client_id: atode-ios`, and the
  sign-in of that challenge answers the session in the body, with no
  cookie. It needs an origin from the new `ATODE_IOS_PASSKEY_ORIGINS`.
  Until that setting has one, the server refuses each iOS sign-in, and
  logs the origin that the passkey signed.
- The migration `20261214221021772-ios-passkey-client` adds the optional
  `clientId` column to `auth_challenge`.
- `deploy/compose.yaml` sets `ATODE_IOS_APP_IDS` to
  `SZP43QR59Q.com.nakamadevs.atode`, so
  `/.well-known/apple-app-site-association` names the iOS app (#22). The
  smoke check tests that file, an iOS challenge, and the refusal of a
  made-up iOS answer.

### Added

- The server has a remote MCP endpoint, `POST /mcp`, with the five link
  tools of the local MCP server (#51). An MCP client signs in through the
  browser with MCP authorization: the server publishes protected resource
  metadata, takes Client ID Metadata Documents and Dynamic Client
  Registration, and always shows a consent page for an MCP client. An MCP
  token works only on `/mcp`. The migration
  `20261215003620486-mcp-clients` adds the table `oauth_client` and the
  column `client.oauthClientId`. It changes no row.
  `ATODE_MCP=off` turns the endpoint off.
- `mise run smoke` checks the protected resource metadata of `/mcp`, and
  that a call to `/mcp` with no token gets 401 with the URL of that
  metadata (#51).
- `mise run schema:deployed` checks, read-only, that the production
  database is at the newest migration and keeps the parts of #41, #51,
  and #71 (#51).

## [0.12.0] - 2026-12-14

- The shared client package can now send its server calls through an HTTP
  client that the app selects (#21). Only the mobile app uses that. This
  component does not change what it does.
- The server uses Serverpod 4.2.0, from 3.4.13 (#63). A new migration,
  `20261214102304395-upgrade-4-0`, adds columns, tables, and indexes to the
  tables of Serverpod itself (file storage, future calls, and logs). It
  changes no Atode table.

## [0.11.0] - 2026-12-14

### Changed

- The CSP of the web app, the admin site, and the sign-in pages allows
  `font-src 'self'`, so the pages can use the bundled Inter (#65). The rest of
  the policy does not change, and `connect-src` stays `'self'`.
- Each file of the web app and the admin site has a strong `ETag`, and a
  request with the same `If-None-Match` gets `304` with no body (#65).
- The sign-in pages use the shared theme, `/atode.css` (#65).
- The web app and the admin site in the image have the new look (#65).

## [0.10.1] - 2026-12-14

### Security

- A server with a stub GitHub (`ATODE_GITHUB_WEB_URL` or
  `ATODE_GITHUB_API_URL`, development and test run modes only) answers 403
  to each request that does not come from a loopback address, on the API
  port and on the admin port (#48). Serverpod binds every network
  interface, and the stub signs anybody in. Production does not use a stub,
  so it does not change.

## [0.10.0] - 2026-12-12

### Added

- Account recovery by a one-use email link (#55). An account can have a
  verified recovery email: `POST /auth/email/status`, `/auth/email/set`,
  `/auth/email/remove`, and `/auth/email/verify`. `POST /auth/email/recover`
  sends a link that works one time, for 20 minutes, and adds one passkey.
  The answer is the same for every address.
- The email sender is Cloudflare Email Service (#55). It reads
  `ATODE_EMAIL_FROM`, `ATODE_CLOUDFLARE_ACCOUNT_ID`, and the password
  `cloudflareEmailToken` from `shared/email.env`. With none of them, email
  is off.
- Email limits (#55): 3 messages for one account in one hour, 5 recovery
  requests from one IP in one hour, and `ATODE_EMAIL_DAILY_MAX` messages in
  24 hours (default 200).
- Development errors for `sentry local` (#36): in the development run mode
  with `ATODE_SENTRY_LOCAL=1`, the server posts each exception as a Sentry
  envelope to `http://127.0.0.1:8969` (or `ATODE_SENTRY_LOCAL_PORT`). The
  envelope holds no header, cookie, query, or token. The web app's CSP then
  allows that one origin in `connect-src`. Production does not change.

## [0.9.0] - 2026-12-10

### Added

- The WebAuthn check for passkeys (#53): registration and sign-in by
  WebAuthn Level 3 sections 7.1 and 7.2, for ES256 and RS256 keys with
  `none` attestation.
- Sign-in with a passkey (#53): `POST /auth/passkey/options`,
  `/auth/passkey/register`, and `/auth/passkey/sign-in`. A passkey sign-in
  in the web app sets the session cookie. An account can have 20 passkeys.
- Invite links (#53): the admin site makes a link that works one time for
  7 days (`GET` and `POST /admin/api/invites`, and
  `POST /admin/api/invites/<id>/cancel`). A new person opens the link and
  registers a passkey. A recovery invite adds one passkey to an account
  that exists. The database holds only a hash of the code.
- A recovery code (#53): a new account gets one code of 20 characters. The
  code adds one new passkey, then a new code replaces it.
- The browser hand-off for native clients (#53): `GET /oauth/authorize`,
  `POST /oauth/token`, and `POST /oauth/revoke`, with PKCE S256 and a code
  that works one time for 60 seconds. A client gets a device session and
  never asks for a pasted token. The redirect goes only to
  `https://<id>.chromiumapp.org/oauth` for an ID in `ATODE_EXTENSION_IDS`,
  or to `http://127.0.0.1:<port>/callback` and `http://[::1]:<port>/callback`.
  `GET /.well-known/oauth-authorization-server` names the endpoints.
- GitHub as the second sign-in of the hand-off, with a consent page, and
  "Add GitHub sign-in" for a passkey account
  (`/auth/github/start?for=link`).
- The account endpoint lists, renames, and deletes passkeys, and makes a
  new recovery code. The device list shows the client kind and the sign-in
  method.
- `/.well-known/apple-app-site-association` and
  `/.well-known/assetlinks.json` from `ATODE_IOS_APP_IDS` and
  `ATODE_ANDROID_APPS`. Each answers 404 while its variable is empty.
- The settings `ATODE_PASSKEY_RP_ID`, `ATODE_PASSKEY_ORIGINS`, and
  `ATODE_EXTENSION_IDS`. A bad entry stops the server at start.
- The daily cleanup deletes sign-in challenges after one hour, and ended
  hand-off requests and invites after one day.
- `/oauth/token` and `/oauth/revoke` answer with
  `Access-Control-Allow-Origin: *`, so the extension can read the answer.
  The routes use no cookie.
- The deployed server knows the ID of the Chrome extension
  (`ATODE_EXTENSION_IDS` in `deploy/compose.yaml`).
- `mise run smoke` checks the sign-in metadata, an authorize request of an
  unknown client, and a passkey sign-in with a made-up answer (#53).

### Changed

- The web app answers on `/invite` and `/recover` too.
- Wrong invite codes, recovery codes, passkey answers, and hand-off codes
  count in the failure limit of the client address (`ATODE_RATE_AUTH_FAILURES`).

## [0.8.0] - 2026-12-10

### Added

- Device sessions (#54): the `device.start` call trades an `atode_` token
  for an access token (1 hour) and a refresh token, and `device.refresh`
  rotates the pair. A second use of a refresh token signs the device out.
  One row holds one device, and only hashes are stored.
- A cleanup at start and once a day deletes idle and revoked rows (#54).
  A client that saved a link stays, marked revoked.
- The server's own token (`atodeApiToken`) is not traded and has no idle
  limit, because the deploy checks use it (#54).
- `mise run smoke` checks that `device.refresh` refuses a made-up refresh
  token and that `device.start` does not trade the token of the check
  (#54).
- The admin site starts on Serverpod's web server, port 8090 in
  production (#13). It has its own GitHub sign-in with the "Atode Admin"
  OAuth App (`githubAdminClientId`, `githubAdminClientSecret`) and its own
  cookies, `atode_admin_oauth` and `atode_admin_session`. Only a GitHub id
  on `ATODE_ADMIN_GITHUB_IDS` with an account gets a session. A bad entry
  in that list stops the server at start. Admin routes under `/admin/api/`
  answer 401 without an admin session. Until the owner writes
  `shared/github-admin-oauth.env`, the admin sign-in answers 503.
- Admin sessions have their own scope in the session table, so a public
  `atode_session` value never opens the admin site, and an admin session
  never opens the public app (#13).
- Admin JSON routes: `GET /admin/api/me`, `GET /admin/api/accounts` (login,
  created time, live links, live clients; pages of 500 with a cursor),
  `GET /admin/api/accounts/<id>/clients` (no token, hash, or link), and
  `POST /admin/api/clients/<id>/revoke`. A revoke needs the admin
  `Origin`, logs the admin's login and the client id, and is safe to
  repeat. Every admin answer has the web app's security headers, and JSON
  has `Cache-Control: no-store` (#13).
- The image holds admin app 0.1.0 in `/app/admin`, served on port 8090.
  Compose publishes `127.0.0.1:8090:8090` and reads the optional
  `shared/github-admin-oauth.env` (#13).

### Changed

- Every credential ends 30 days after its last use (#54): device sessions,
  `atode_` tokens, and the web app session. The web app session had a
  fixed 7 days; now a use moves it, and the cookie goes out again. Revoke
  and token rotation delete the rows; no row has an expiry time.
- `mise run smoke` runs `ssh exe.dev share show atode-hdd`, writes
  `share-show-output.txt` to the evidence directory, and fails when a port
  other than 8080 is public, or when 8080 is not public (#13).
- `mise run smoke` checks that `https://atode-hdd.exe.xyz:8090/` with no
  exe.dev login gets 401 with `WWW-Authenticate: Basic realm="exe.dev"`
  (#13).
- The image holds web app 0.1.2: a revoked device reads "last used never ·
  revoked", not "neverrevoked" (#47).

## [0.7.0] - 2026-12-10

### Added

- In the development run mode, with `OTEL_EXPORTER_OTLP_ENDPOINT` set to a
  URL on localhost and `OTEL_EXPORTER_OTLP_PROTOCOL=http/json`, the server
  sends one trace span for each request. `mise run dev` sets both, and the
  Aspire dashboard shows the traces. A span holds the HTTP method, the path,
  the status, and the endpoint and method names. It holds no header, cookie,
  query, or body. Production, staging, and the tests do not trace, and the
  server has no new dependency (#35).

### Fixed

- A GitHub sign-in callback that fails before the code exchange now logs
  why: `no state cookie`, `state mismatch`, `GitHub sent error <code>`, or
  `no code or state in the callback`. The line holds no code, state, or
  cookie value. Before, only a refused code exchange logged a line (#43).

## [0.6.0] - 2026-12-09

### Added

- `ATODE_LEGACY_HOSTS` lists old public host names. On such a name, browser
  paths (`GET` and `HEAD`, and a `POST` under `/auth/`) get `308` to the
  public origin, and endpoint calls and `/livez` are answered as before
  (#31).

### Changed

- `mise run e2e:rate-limit:deployed` writes `<client-ip>`, `<forged-ip>`, and
  `<proxy-ip>` in place of IP addresses, and `mise run release:check` refuses
  evidence that names a public IP address (#31).
- The public origin is `https://atode.nakamadevs.com`, so sign-in sends
  that callback URL. Compose sets `ATODE_LEGACY_HOSTS=atode-hdd.exe.xyz`,
  so the old name redirects browser paths and still answers API calls
  (#31).

## [0.5.0] - 2026-12-09

### Added

- The server image holds the built web app in `/app/web`, and
  `mise run smoke` checks that `/` serves it with its CSP (M10, #12).
- At start the server logs how many web app files it serves, or a
  `WARNING Web app` line when it has none (M10, #12).
- Each account holds at most 250,000 live links. `ATODE_MAX_LINKS_PER_ACCOUNT`
  sets the limit, and `account.maxLinks` sets it for one account. `link.save`
  and `link.update` refuse a call that would pass the limit with
  `LinkQuotaExceeded` (status 400), and store nothing from it. Deletes and
  edits always work (#40).
- The server logs the link count of each account (`link_count`) at start and
  once every 24 hours, and a refused call (`link_quota_refused`) at most once
  in 10 minutes for each account (#40).

### Changed

- The web app's `Referrer-Policy` is `same-origin`, not `no-referrer`, so
  the sign-out form sends its real `Origin` (M10, #12).

## [0.4.0] - 2026-12-08

### Changed

- The deploy and evidence scripts target `https://atode.nakamadevs.com`,
  and ssh to the VM `atode-hdd.exe.xyz`. `scripts/atode-hosts.sh` holds
  both, and `ATODE_PUBLIC_URL` overrides the URL (#31).

### Fixed

- `link.update` sets a clock past the 5-minute limit to the link's `savedAt`
  when that is later than the server's clock. Before, such a state failed
  with error 500 (M11, #7).
- `link.save` sets a `savedAt` more than 5 minutes after the server's clock
  to the server's clock, so a fast client clock cannot win every merge (M11,
  #7).

## [0.3.0] - 2026-12-08

### Added

- The server serves the web app from `ATODE_WEB_DIR` on the API port, with
  a strict Content-Security-Policy. It reads the files once at start (M10,
  #12).
- `account.recentLinks(limit)`: the newest links of the signed-in account,
  for the web app (M10, #12).
- `POST /auth/sign-out` ends the web session and clears its cookie (M10,
  #12).
- Rate limits for each client IP (600 in 60 s) and each token (300 in 60 s),
  and a stricter limit for failed authentication (10 in 600 s for each client
  IP). The server answers `429` with `Retry-After` (M9, #10).
- The client IP comes from the rightmost `X-Forwarded-For` entry, and only
  when the request comes from a trusted proxy address (M9, #10).
- A bot score for each client IP. It logs at 10 points and blocks with `403`
  at 50 points. A token that authenticated in the last 10 minutes passes the
  block and the failed authentication limit (M9, #10).
- Docker rotates the server log at 10 MB and keeps 3 files (M9, #10).
- The server counts each failed token check, from a header, a query or body
  parameter, or `/livez`. A client IP at the failure limit gets 429 for every
  request (M9, #10).
- The M9 settings live in `shared/guard.env`, which an install keeps (M9, #10).
- `mise run deploy` records a GitHub deployment for `production`. Add
  `mise run rollback -- <release>` and `deploy/rollback-exe.sh`, which record
  a rollback deployment too (#15).
- `link.update` merges link states: read, archive, tags, and favorite each
  keep their own change time, and the last write wins for each field (M11,
  #7).
- `link.changes` returns the changed links after a cursor, deleted links
  (tombstones) included (M11, #7).

### Removed

- The websocket paths `/websocket` and `/v1/websocket` answer 404. Atode has
  no streaming endpoints (M9, #10).

### Changed

- A delete keeps the link as a tombstone, so a reset sync cursor does not bring
  it back. `save` brings a deleted link back only when it was saved after the
  delete (M11, #7).
- `link.list` returns a link again after it changes, and skips deleted links.
  Old cursors stay valid (M11, #7).

### Fixed

- The M8-AC5 `lastUsedAt` test reads its own token row, so it passes in
  any test order (#11).

## [0.2.0] - 2026-12-08

### Added

- Accounts and clients (M8, #11). Each API token belongs to one client of one
  account. The server makes `atode_` tokens and stores only their hashes.
- Sign-in with GitHub through the server's own OAuth code flow at
  `/auth/github/start`. Only a GitHub user id on the allowlist can create an
  account (M8, #11).
- The account endpoint for the web app (M8, #11).
- At start, the server gives the owner the M7 links and makes the M7 token the
  owner's "Migrated client" (M8, #11).
- The deploy gives the server the owner and the allowlist (`access.env`) and
  the OAuth App file (`github-oauth.env`) (M8, #11).

## [0.1.0] - 2026-12-07

- First hosted server, on the exe.dev VM `atode-hdd` at
  `https://atode-hdd.exe.xyz`. Every API call needs the Atode API token.
- The image holds the Dart AOT binary on
  `cgr.dev/chainguard/glibc-dynamic`, pinned by digest. Compose runs it with
  Chainguard PostgreSQL 19.0 on the Compose network only.
- Only port 8080 is public. It is published on `127.0.0.1` on the VM and
  reached through the exe.dev HTTPS proxy.
- `mise run deploy` builds, uploads, and installs a release over ssh. The
  install backs up the database first and rolls back when the API does not
  answer.
- A systemd timer writes a nightly database backup and keeps the 7 newest.
