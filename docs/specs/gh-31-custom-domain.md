# GH-31 spec: Serve Atode from atode.nakamadevs.com

Issue: [#31](https://github.com/NakamaDevs/atode/issues/31).
Releases: the next server minor after `0.4.0` and the next Chrome extension
minor, whatever numbers are free when they ship.

## Goal

People use Atode at `https://atode.nakamadevs.com`. Sign-in with GitHub, the
web session cookie, the extension's suggested server URL, and every deploy
and evidence script use that name. During the move, the old name
`https://atode-hdd.exe.xyz` keeps answering API calls, so an extension that
still has the old URL keeps syncing.

## Scope and non-goals

In scope:

- The server's public origin (`apiServer.publicHost`), and so the GitHub
  OAuth `redirect_uri`, the sign-out origin check, and the web session
  cookie.
- Browser paths on the old name (sign-in, sign-out, the web app) redirect to
  the new name, because their cookies belong to one host.
- The extension's options page suggests the new URL.
- Deploy, rollback, smoke, deployed E2E, the M9 deployed check, and the
  GitHub deployment record use the new public URL. ssh still goes to the VM
  name `atode-hdd.exe.xyz`.
- `deploy/oauth-apps.toml`, the OAuth runbook, `docs/deployment.md`, and the
  `e2e/README.md` name the new host.

Non-goals:

- Removing the old name. It stays until a later issue removes it.
- The apex `nakamadevs.com`. It is reserved for a landing page.
- Cloudflare settings. `atode.nakamadevs.com` stays DNS only (grey cloud),
  per the #33 decision (`docs/specs/gh-33-cloudflare-zone.md`).
- Changing the OAuth App. That is the owner's step (see "Owner steps").
- Old specs. They stay as written. `m7-exe-dev-deploy.md` gets one note that
  points here.

## Facts this spec rests on

- `atode.nakamadevs.com` is a DNS-only CNAME to `atode-hdd.exe.xyz`, and
  `ssh exe.dev domain add` registered it (issue #31). exe.dev documents custom
  domains as a CNAME to the VM name
  ([exe.dev CNAMEs](https://exe.dev/docs/cnames)).
- Checked on 2026-12-08: `https://atode.nakamadevs.com/livez` answers 200
  through the same proxy address (`<proxy-ip>`). The M9 deployed check
  passed against the new name: the log lines show the VM's address
  `<client-ip>`, not the forged `X-Forwarded-For` value. So the proxy appends
  the client IP the same way for the custom name, and the M9 guard needs no
  change.
- The proxy sends the public name in `Host` and `X-Forwarded-Host`
  (`docs/deployment.md`, proxy facts). The M9 guard reads neither. Its
  counters are for each client IP, so one client shares one budget across
  both names.
- The `redirect_uri` that the server sends must match a callback URL of the
  OAuth App
  ([GitHub: redirect URLs](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#redirect-urls)).
  On 2026-12-08 the owner gave the "Atode" OAuth App both callback URLs,
  the old and the new, without wildcard matching (#31 comment). So sign-in
  works on both names, and a deploy does not need the owner.
- Today `/auth/github/start` on the new name still sends
  `redirect_uri=https://atode-hdd.exe.xyz/auth/github/callback`, because
  `publicHost` is the old name.
- The server's cookies have no `Domain` attribute, so each belongs to the
  host that set it
  ([RFC 6265 section 5.3](https://www.rfc-editor.org/rfc/rfc6265#section-5.3),
  step 6). A sign-in started on one name cannot finish on the other.
- The extension has no host permissions and no built-in server URL
  (M5-AC8). The options page shows the placeholder
  `https://atode.example.com/`. The sync state belongs to one server URL:
  a new URL starts a new sync state (`link_syncer.dart`).

## Acceptance criteria

### Server

**GH31-AC1.** Given the production config, when the server builds its public
origin, then it is `https://atode.nakamadevs.com`, and `/auth/github/start`
sends `redirect_uri=https://atode.nakamadevs.com/auth/github/callback`.
Proof: unit test on `production.yaml` and `publicOrigin` (fails first, as the
config names the old host).

**GH31-AC2.** Given `ATODE_LEGACY_HOSTS=atode-hdd.exe.xyz`, when a `GET` or
`HEAD` request with `Host: atode-hdd.exe.xyz` asks for `/auth/...` or a web
app path, then the server answers `308` with `Location` on
`https://atode.nakamadevs.com` and the same path and query.
Proof: integration test over HTTP.

**GH31-AC3.** Given the same setting, when a Serverpod endpoint call (`POST`
to an endpoint path) or `/livez` comes with `Host: atode-hdd.exe.xyz`, then
the server answers it as before, with no redirect.
Proof: integration test over HTTP.

**GH31-AC4.** Given the same setting, when `POST /auth/sign-out` comes with
`Host: atode-hdd.exe.xyz`, then the server answers `308` to the new name.
The sign-out does not complete there: see the risk "Sign-out from an old-name
tab".
Proof: integration test over HTTP (status and `Location` only).

**GH31-AC5.** Given no `ATODE_LEGACY_HOSTS`, then no request is redirected.
Given a `Host` that is neither the public host nor a legacy host, then the
server answers as before (a process on the VM can send any `Host`).
Proof: unit test.

**GH31-AC6.** Given the M9 guard, when the same client IP calls both names,
then it uses one budget. The guard reads no `Host` header.
Proof: integration test (two calls with different `Host` values count in
one window).

### Extension

**GH31-AC7.** Given an extension with no settings, when the options page
opens, then the server URL field holds `https://atode.nakamadevs.com/` as its
value (see question 2), and the person can change it.
Proof: unit test on the options view, then the E2E options scenario.

**GH31-AC8.** Given an extension that stores `https://atode-hdd.exe.xyz/`,
when it updates, then it keeps that URL and keeps syncing (AC3).
Proof: unit test on the stored settings; the deployed E2E with the old URL
(AC12).

### Scripts and deploy

**GH31-AC9.** Given the scripts, then the public URL defaults to
`https://atode.nakamadevs.com` and the ssh host to `atode-hdd.exe.xyz`, in
one place (`scripts/atode-hosts.sh`), and each script can still override
them (`ATODE_PUBLIC_URL`, `ATODE_DEPLOY_HOST`). `ATODE_SMOKE_URL` stays as an
alias of `ATODE_PUBLIC_URL`.
Proof: script unit tests (`scripts/test_*.py`) for deploy, rollback, smoke,
the deployed E2E, the M9 check, and the GitHub deployment record.

**GH31-AC10.** Given `mise run deploy`, then the GitHub deployment records
`environment_url` `https://atode.nakamadevs.com`, and `deploy/compose.yaml`
sets `ATODE_LEGACY_HOSTS=atode-hdd.exe.xyz` for the server.
Proof: `scripts/test_deploy_records.py`, `scripts/test_deploy_files.py`.

**GH31-AC11.** Given `mise run smoke`, then it checks the new name in full,
and also checks that the old name (`ATODE_LEGACY_URL`) answers a token call
with 200 and `/auth/github/start` with 308 to the new name. An empty
`ATODE_LEGACY_URL` skips those checks.
Proof: `scripts/test_smoke.py` with the fake curl; the deployed run.

**GH31-AC12.** Given `mise run e2e:deployed`, then it runs against the new
name with `ATODE_E2E_SSH_HOST=atode-hdd.exe.xyz`. The old URL is not run
through the whole E2E a second time: AC11's token call on the old name
proves that a client with the old URL keeps working, and a second run
would restart the server twice more.
Proof: `scripts/test_e2e_deployed.py`; the deployed run.

**GH31-AC13.** Given `deploy/oauth-apps.toml`, then its homepage and
callback URLs name the new host, and `scripts/test_oauth_app.py` checks
them against `production.yaml`.
Proof: script unit test (fails first).

### Production

**GH31-AC14.** Given the deployed release and the owner's callback change,
when the owner signs in with GitHub at `https://atode.nakamadevs.com`, then
sign-in ends on the new name with the session cookie of that host.
Proof: manual, by the owner, in a real browser. Recorded as a redacted
screenshot or a redacted header dump (no cookie value).

**GH31-AC15.** Given the deployed release, then smoke, the deployed E2E, and
`mise run e2e:rate-limit:deployed` pass against the new name.
Proof: their output files in `evidence/server-v<version>/`.

## Owner steps

1. Done on 2026-12-08: the "Atode" OAuth App (id 4094009) has both callback
   URLs. Its homepage URL can move to `https://atode.nakamadevs.com` at any
   time. Remove the old callback together with the old name, in a later
   issue.
2. Sign in once at `https://atode.nakamadevs.com` (AC14).
3. In the extension options, change the server URL to the new name when
   convenient (AC8 keeps the old one working).

## End outputs

- The server release: config, legacy host redirects, deploy script changes.
  Changelog lines under `packages/atode_server/CHANGELOG.md`.
- The Chrome extension release: the options page default. Its zip, as the
  release workflow builds it. Changelog lines under
  `apps/chrome_extension/CHANGELOG.md`.
- `evidence/server-v<version>/`: deploy output, smoke (both names), the
  deployed E2E, the M9 check on the new name, the owner's sign-in record,
  and `NOTES.md`.
- `evidence/chrome-extension-v<version>/`: local E2E output and a
  screenshot of the options page.
- `docs/deployment.md` and `docs/runbooks/github-oauth-app.md` name the new
  host, with the move date and the legacy host behavior.

## Validation plan

Tests that fail first, in this order:

1. AC1 and AC13: config tests, which fail while the config names the old
   host.
2. AC5, then AC2 to AC4: unit, then HTTP integration tests for the legacy
   host middleware.
3. AC6: an integration test for one M9 budget across `Host` values. It may
   pass at once (the guard reads no `Host`). Then it is a guard, not a
   failing test, and the notes say so.
4. AC9 to AC12: script tests with fake `curl`, `ssh`, and `gh`.
5. AC7 and AC8: extension unit tests, then the local E2E.

Full proof: deploy, then smoke (both names), the deployed E2E, the M9 check,
and the owner's sign-in, all on the deployed release.

Not automatic: the real GitHub sign-in (AC14) needs the owner's GitHub
account and browser.

## Design notes

- **Public origin.** `production.yaml` sets `publicHost:
  atode.nakamadevs.com`. Nothing else derives the origin. `publicOrigin()`
  stays as it is.
- **Legacy host middleware.** A Relic middleware added before the M9 guard
  in `_build`. It reads `Host` only, and only when `ATODE_LEGACY_HOSTS`
  lists hosts (comma separated, case-insensitive, no port). It redirects
  with `308`, because `308` keeps the method and the body
  ([RFC 9110 section 15.4.9](https://www.rfc-editor.org/rfc/rfc9110#section-15.4.9)).
  Redirected: every `GET` and `HEAD` except `/livez` and the websocket
  paths (so `/auth/...`, `/`, and the web app files), and a `POST` under
  `/auth/` (sign-out). Not redirected: Serverpod endpoint calls (`POST`),
  `OPTIONS` preflights, `/livez`, and the websocket paths.
  The redirected answer has `cache-control: no-store`, so a later removal of
  the redirect is not cached.
- **Why the M9 guard runs after it.** A redirect costs nothing, and the new
  name's request then counts once. The guard still counts every API call on
  either name.
- **Security.** `Host` comes from the client, but the proxy routes by it, so
  through the proxy it is the name the client used. A process on the VM can
  send any `Host`; the worst result is a redirect to the public origin. The
  `Location` host never comes from the request.
- **Scripts.** `scripts/atode-hosts.sh` sets `ATODE_PUBLIC_URL` and
  `ATODE_DEPLOY_HOST` defaults; each script sources it. `deploy.sh` stops
  deriving the environment URL from the ssh host.
- **Extension.** The controller's first state holds the default URL, so the
  field shows it at once, and a late storage read cannot overwrite what the
  person typed. Stored settings replace it as before. No stored URL is
  rewritten.

## Dependencies and order

- #33's decision: DNS only. Done.
- #12 (web app): its files are among the redirected paths. Production does
  not serve them yet; the redirect list includes `/` so it works when it
  does.
- #38 (proxy POST limit) does not block this. It applies to both names the
  same way.
- #27 (client sign-in) may add browser paths under `/auth/`; they are covered
  by the `/auth/` prefix.

## Risks

- **Sign-out from an old-name tab.** A web app tab that was open on the old
  name before the deploy gets `403` when the person clicks Sign out. After the
  cross-site `308`, the browser sends `Origin: null`, which fails the sign-out
  origin check, and it does not send the new name's `SameSite=Strict` cookie.
  The old-name session is not deleted, but no page on the old name opens with
  it any more, because every `GET` there redirects. It expires within 7 days
  (`sessionLifetime`). Found in the local review; accepted, because only a tab
  kept open across the deploy sees it.
- **Removing the old callback too early.** While the OAuth App has both
  callbacks, a rollback to an older release keeps sign-in working. Once the
  old callback goes, a rollback to a release with the old `publicHost`
  breaks sign-in. Remove it only with the old name.
- **Cached redirects.** A browser could cache a `308`. `no-store` avoids
  that for the redirect answer itself.
- **Two sync states.** If the owner switches the extension to the new URL,
  the extension starts a new sync state and pulls all links again. The
  server keeps one link for each account and normalized URL (the unique
  index `link_account_normalized_url_idx`), so no duplicates, but the first
  sync is longer and can meet the proxy POST limit (#38).

## Open questions for the owner

State on 2026-12-08: question 3 is answered (both callbacks, no owner wait).
Questions 1 and 2 are open; nothing else depends on them, so the build
follows the recommendations, (a) and (a), until the owner says otherwise.

1. **The old name after the move.** (a) Keep API calls on the old name and
   redirect browser paths to the new name (this spec). (b) Redirect every
   request, API calls included, with `308`. (c) Stop serving the old name at
   once. Recommendation: (a). It keeps an un-updated extension syncing and
   costs one small middleware. We remove the old name in a later issue.
2. **The extension's server URL field.** (a) Fill it with
   `https://atode.nakamadevs.com/` when empty (this spec). (b) Only change
   the placeholder text. Recommendation: (a). There is one production server
   today, and a self-hosted user can still type another URL.
3. **When you change the OAuth callback.** The deploy needs you within a few
   minutes of it. (a) The agent deploys when you say you are ready, and
   waits. (b) The agent deploys at once and you change the callback when you
   can, with sign-in down until then. Recommendation: (a).
