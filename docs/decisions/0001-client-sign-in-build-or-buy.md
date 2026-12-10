# ADR 0001: client sign-in, build or buy

Status: **rejected, 2026-12-10.** The owner chose WorkOS AuthKit (option a)
on 2026-12-08 and reversed that on 2026-12-10:

> I would never EVER want to use WorkOS AuthKit, let's cancel that ticket
> and redo it.

[ADR 0002](0002-sign-in-on-our-own-dart-server.md) replaces this record.
Issue [#27](https://github.com/NakamaDevs/atode/issues/27) is closed as not
planned, and [#53](https://github.com/NakamaDevs/atode/issues/53) replaces
it. The spec is now
[gh-53-client-sign-in.md](../specs/gh-53-client-sign-in.md).

The text below is the record as it was on 2026-12-08. It stays for its
comparison table and its sources. Its decision, its spike list, and its
"What changes" section no longer apply.

## Context

The #27 spec designs our own OAuth authorization server on top of the M8
GitHub flow. On 2026-12-08 the owner added a requirement:

> It should support Google and Apple sign-in later. I'd prefer something that
> makes it easier for me, since implementing from scratch and keeping it
> working and up to date is a pain.

What any option must do:

1. Identity providers: GitHub now, Google and Apple later, with no new custom
   code for each.
2. Public clients with PKCE: the Chrome extension
   (`https://<id>.chromiumapp.org/…`), loopback clients (CLI, Alfred,
   desktop, local MCP; RFC 8252), and mobile.
3. The remote MCP server (#29): MCP authorization 2026-07-28 (RFC 8414 or
   OIDC discovery with `S256`, RFC 9728 on our side, CIMD or DCR, RFC 8707).
4. Per-device credentials that the person can see and revoke in the web app
   (#12), and the allowlist.
5. Works with Serverpod, Dart, and Flutter. Runs on the exe.dev VM
   (2 vCPU, 4 GB) or as a hosted service.
6. Low upkeep for one owner, low cost, and an exit path.

## Options and facts

Facts come from the vendors' own docs, pricing pages, pub.dev, and GitHub
release pages, read on 2026-12-08. "Not found" means the pages we read do not
say it. It does not mean the feature is missing.

| Option | Providers (GitHub, Google, Apple) | Public clients | MCP (#29) | Per-device list and revoke | Runs where, cost | Upkeep for us | Exit |
|---|---|---|---|---|---|---|---|
| **Build** (current #27 spec) | GitHub done. Google and Apple are new code each | Yes, as designed | We build CIMD, RFC 8707, 9728 | Yes, M8 clients | Our VM, $0 | All of it: protocol, providers, Apple key rotation, security fixes | n/a |
| **Serverpod auth 4.x** | Google, Apple, GitHub, email [1] | Social flows need Flutter (`flutter_web_auth_2`). Plain Dart gets only the session manager [2] | Not found: no authorize or token endpoint for other clients | Server API `listTokens`, `revokeToken`; we build the UI [3] | Our VM, $0 | Low for providers, but we still build the client OAuth server. Atode is on 3.4.13; 4.x is a major upgrade | Open source |
| **Keycloak** 26.8.2 (2026-11-05) | GitHub, Google built in. Apple not in the built-in list [4] | PKCE, device grant, DCR supported [5] | Yes, but 2025-06-18 and later are "Experimental"; CIMD and RFC 8707 need feature flags [6] | Sessions in admin console | Our VM: "base memory ... 1250 MB" per pod [7] | High: Java server, upgrades, realm config | Open source, Apache-2.0 |
| **authentik** 2026.8.7 (2026-11-25) | GitHub, Google, Apple sources [8] | PKCE, regex redirects, device code [9] | DCR needs a bearer token, not open; MCP not found [10] | Admin UI | Our VM: "at least 2 CPU cores and 2 GB of RAM" [11]. No hosted version | Medium-high | MIT |
| **Ory** Hydra and Kratos v26.2.0 (2026-03-20) | Kratos: Apple, Google evidenced [12] | PKCE, DCR, device grant [13] | DCR; no MCP page found | We build | Self-host: we build login and consent apps [13]. Network: free plan has 0 production environments [14] | High: we build the UI | Apache-2.0 |
| **Zitadel** v4.20.8 (2026-12-01) | Google, GitHub, Apple [15] | PKCE, device grant [16]. Loopback any port not found | Not found | Console | Self-host ~512 MB plus Postgres [17]. Cloud free: 100 daily active users, 3 IdPs [18] | Medium (self-host) or low (cloud) | AGPL-3.0 |
| **Logto** v1.46.0 (2025-11-05; v1.47.0 is 1 day old) | GitHub, Google, Apple connectors [19] | Chrome extension guide with `https://<id>.chromiumapp.org/callback` [20]. Loopback any port documented for CIMD apps only [21] | CIMD yes [21], DCR not found. RFC 8707 audience on JWTs [22] | Grants and sessions API per user, not per device [23] | Self-host minimum "vCPU 2, Memory 8 GiB" [24]: too big for our VM. Cloud free: 50,000 MAU, **3 applications**, 3 social connectors, 1 custom domain [25]. Pro from $24/mo; third-party apps $8 each [26] | Low (cloud) | MPL-2.0, so we can self-host later on a bigger VM |
| **WorkOS AuthKit** (hosted) | GitHub, Google, Apple with our own credentials [27] | PKCE public apps [28]. Production redirects must be HTTPS, "sole exception" `http://127.0.0.1`, wildcard port allowed [29]. Device flow for CLIs [30]. chromiumapp.org and custom schemes not found | **Yes**: RFC 8414 with `S256`, CIMD, DCR, RFC 8707 `aud`, RFC 9728 example [31] | Sessions API: list with IP and user agent, revoke one [32] | Hosted. "First 1 million monthly active users free" [33]. Custom domain $99/mo, which we do not need | Lowest: no server to run | Profile CSV export only [34]. Hosted only |
| **Clerk** | GitHub, Google; up to 3 social on Hobby [35] | Chrome extension guide uses its own SDK [36]. Loopback not found | Not found | "Device tracking and revocation" | Hosted, 50,000 MRU free [35] | Low | "Full data exports" |
| **Auth0** | Unlimited social connections on free [37] | Not verified | Not verified | Management API sessions | Hosted, 25,000 MAU free [37] | Low | Export page exists |
| **Stytch** | Apple, GitHub, Google [38] | Public clients. Loopback not found | RFC 9728, RFC 8414, DCR (opt in). CIMD not found [39] | Session JWTs valid up to 5 min after revoke | Hosted, 10,000 MAU free [40] | Low | Passwordless users only via search API |
| **Descope** | Social login on free [41] | Loopback not found | CIMD and DCR, `aud` with MCP URL [42] | Not found | Hosted, 7,500 MAU free [41] | Low | Not found |

The 7-day rule: hosted services have no version to pin. For self-hosted
products the table names the newest release that is at least 7 days old.
Serverpod 4.2.0 is 3 days old, so 4.1.2 is the candidate. Logto 1.47.0 and
authentik 2026.11.0 are too new.

## Decision (recommended)

**Use WorkOS AuthKit as the authorization server for every client. The
Atode server becomes a resource server that checks AuthKit's access tokens.
Keep M8's `atode_` tokens as the paste fallback.**

Why:

- It is the only option whose docs cover all four client shapes we need:
  loopback with any port in production [29], a device flow for terminals
  [30], PKCE public apps [28], and the MCP authorization spec with CIMD, DCR,
  and RFC 8707 audiences [31]. #29 then needs only RFC 9728 metadata on our
  side.
- GitHub, Google, and Apple are configuration, with our own credentials
  [27]. Apple's private key and its rules stay in the vendor's hands.
- No server to run, no upgrades, and the free tier is far above our size.
- The sessions API lists each sign-in with IP and user agent and revokes one
  [32], which is the per-device list the web app needs.
- The exit is cheap for us: Atode has no passwords. Every account is a
  GitHub (later Google or Apple) identity that our `account` table also
  stores. Moving to another OIDC provider means a new issuer and one sign-in
  for each person. Links never leave our database.

Runner-up: **Logto Cloud**. It is open source (MPL-2.0), so the exit is
better, and it documents the chromiumapp.org redirect [20]. We rank it
second because the free plan allows only 3 applications [25] (web,
extension, native would use all three), third-party MCP apps cost $8 each
[26], loopback with any port is documented only for CIMD apps [21], and
self-hosting needs 8 GiB [24].

Not chosen: building it ourselves (the upkeep the owner wants to avoid);
Serverpod auth (no OAuth server for non-Flutter clients or MCP); Keycloak,
authentik, Ory, and self-hosted Zitadel (we would run and upgrade an identity
server, and none fits as well on 4 GB with MCP support); Clerk, Auth0,
Stytch, Descope (MCP or loopback support not confirmed in their docs).

## Risks to check first (a spike, before the #27 build)

1. **chromiumapp.org redirect.** The AuthKit docs say production redirects
   must be HTTPS. `https://<id>.chromiumapp.org/oauth` is HTTPS, but no page
   names it. The spike registers it and signs in from the extension.
2. **Mobile redirect.** Custom schemes are not documented. #22 may need a
   claimed HTTPS link (universal link or app link) instead.
3. **The provider identity.** The allowlist and the M8 accounts key on the
   numeric GitHub user id. The spike checks that the AuthKit user or token
   gives the upstream GitHub id, or else we key on the AuthKit user id and
   check the allowlist once at first sign-in.
4. **Consent every time.** The owner chose a consent screen at every
   sign-in. The spike checks what AuthKit shows. If it skips consent for
   first-party apps, we show our own one-click confirm in each client, or
   the owner accepts AuthKit's behavior.
5. **Revocation delay.** A revoked session stops refreshes, but an access
   token lives until it expires: 5 minutes by default on the WorkOS MCP
   page [31]. Our own `revokedAt` check on `sid` closes that gap for the
   Atode API.
6. **Which redirect rules apply.** The loopback rule [29] is on the AuthKit
   sign-in page. The OAuth apps page [28] does not repeat it. The spike
   checks that a public OAuth app accepts `http://127.0.0.1:<port>/callback`.
7. **Vendor change.** Pricing or terms can change. The exit above bounds it.

## What changes in the M8 accounts and tokens code

Kept as is:

- `account`, `client`, `api_token`, and the `atode_` token format. Pasted
  tokens keep working (the fallback, and scripts).
- `web_session` and the M8 GitHub routes. #12 continues on them. Moving the
  web app to AuthKit is a later issue.
- The M9 limits and the failure count.

Added:

- **AuthKit bearer tokens on every endpoint.** The authentication handler
  takes either an `atode_` token (as today) or a JWT. It checks the JWT
  signature against the cached JWKS (`https://<authkit domain>/oauth2/jwks`
  [28]), `iss`, `aud`, and `exp`. A failure counts in the M9 failure limit.
  This needs a pinned Dart JOSE library at least 7 days old; the implementer
  picks it with sources.
- **`account.authSubject`**, the AuthKit user id, unique and nullable. The
  first sign-in links it to the account of the same GitHub user id, or
  creates an account when the id is on the allowlist.
- **`client.kind` and `client.sessionId`** (the AuthKit `sid` claim). The
  first call with a new `sid` creates a client with the label the client
  sends. The web app lists clients as today. "Revoke" calls the AuthKit
  revoke-session API [32] and sets `revokedAt`, so the handler refuses that
  `sid` at once, without waiting for expiry.
- **Configuration:** the AuthKit issuer, the JWKS URL, the expected
  audience, and the public client ids. No client secret on the clients. The
  server's WorkOS API key goes in `shared/workos.env` (mode 600), never in
  the repository.

Dropped from the #27 build: the `authorization_request` table, the
`/oauth/*` endpoints, the consent page, the one-time codes, and our own
metadata. The redirect allowlist moves into the AuthKit dashboard.

Owner steps (settings and secrets are the owner's): create the WorkOS
account and a production environment; set GitHub as a provider with our own
OAuth credentials (add AuthKit's callback to the "Atode" OAuth App, which
allows up to 10); register the redirect URIs; put the API key on the VM.

## Open questions for the owner

1. **Which option?** (a) WorkOS AuthKit, (b) Logto Cloud, (c) build as the
   current spec says. Recommendation: (a), after the spike passes risks 1
   and 3. If the spike fails risk 1, take (b).
2. **Allowlist for Google and Apple.** GitHub uses numeric ids. For later
   providers: (a) an allowlist of verified email addresses, (b) an invite
   link that binds the provider identity at first use. Recommendation: (b).
   Apple can hide the real email behind a relay address.
3. **Move the web app sign-in too?** (a) Later, in its own issue, so there
   is one sign-in for all clients. (b) Keep the M8 GitHub routes for the web
   app. Recommendation: (a), after #27 ships.

## Sources

1. https://docs.serverpod.dev/concepts/authentication/setup
2. https://docs.serverpod.dev/concepts/authentication/basics ;
   https://pub.dev/packages/serverpod_auth_idp_flutter
3. https://docs.serverpod.dev/concepts/authentication/token-managers/server-side-sessions-token-manager ;
   versions: https://pub.dev/packages/serverpod_auth_idp_server/versions
4. https://www.keycloak.org/docs/latest/server_admin/index.html ;
   https://github.com/keycloak/keycloak/releases
5. https://www.keycloak.org/securing-apps/specifications
6. https://www.keycloak.org/securing-apps/mcp-authz-server
7. https://www.keycloak.org/high-availability/multi-cluster/concepts-memory-and-cpu-sizing
8. https://docs.goauthentik.io/users-sources/sources/social-logins/ ;
   https://github.com/goauthentik/authentik/releases
9. https://docs.goauthentik.io/add-secure-apps/providers/oauth2/
10. https://docs.goauthentik.io/add-secure-apps/providers/oauth2/dynamic-client-registration/
11. https://docs.goauthentik.io/install-config/install/docker-compose/ ;
    https://goauthentik.io/pricing
12. https://github.com/ory/kratos/releases
13. https://github.com/ory/hydra ; https://github.com/ory/hydra/releases
14. https://www.ory.com/pricing
15. https://zitadel.com/docs/guides/integrate/identity-providers/introduction ;
    https://github.com/zitadel/zitadel/releases
16. https://zitadel.com/docs/guides/integrate/login/oidc/device-authorization
17. https://zitadel.com/docs/self-hosting/manage/production
18. https://zitadel.com/pricing
19. https://docs.logto.io/connectors/social-connectors ;
    https://github.com/logto-io/logto/releases
20. https://docs.logto.io/quick-starts/chrome-extension
21. https://docs.logto.io/integrate-logto/third-party-applications/dynamic-apps
22. https://docs.logto.io/authorization/global-api-resources
23. https://docs.logto.io/sessions/grants-management
24. https://docs.logto.io/logto-oss/get-started-with-oss
25. https://logto.io/pricing ; https://docs.logto.io/logto-cloud/custom-domain
26. https://docs.logto.io/logto-cloud/billing-and-pricing
27. https://workos.com/docs/integrations/github-oauth ;
    https://workos.com/docs/integrations/google-oauth ;
    https://workos.com/docs/integrations/apple
28. https://workos.com/docs/authkit/connect/oauth
29. https://workos.com/docs/reference/authkit/authentication/get-authorization-url/redirect-uri
30. https://workos.com/docs/authkit/cli-auth
31. https://workos.com/docs/authkit/mcp
32. https://workos.com/docs/reference/user-management/session
33. https://workos.com/pricing
34. https://workos.com/docs/migrate/export-from-workos
35. https://clerk.com/pricing
36. https://clerk.com/docs/chrome-extension/getting-started/quickstart
37. https://auth0.com/pricing
38. https://stytch.com/docs/consumer-auth/authentication/oauth/overview
39. https://stytch.com/docs/connected-apps/guides/mcp-auth-overview
40. https://stytch.com/pricing
41. https://www.descope.com/pricing
42. https://docs.descope.com/agentic-identity-hub/mcp-servers
