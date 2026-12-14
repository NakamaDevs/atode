# GH-33 spec: Cloudflare zone baseline, and Atode stays DNS only

Issue: [#33](https://github.com/NakamaDevs/atode/issues/33).
Release: none. No Atode component ships from this change. The zone settings
are owner dashboard work. The record of them goes in `docs/deployment.md`.

This spec has two parts:

1. An architecture decision record (ADR): `atode.nakamadevs.com` stays a
   DNS-only (grey cloud) record.
2. A checklist of zone settings for the owner to apply, with the command that
   proves each one.

Agents do not change Cloudflare, exe.dev, or GitHub settings. The owner
applies every item of the checklist. An agent can run the read-only proof
commands and record the output.

## Goal

The `nakamadevs.com` zone has a known, recorded TLS baseline. Atode keeps
working through exe.dev, with its own TLS certificate and its own rate limits
(#10). Nothing in the zone breaks Atode, and nothing in the zone breaks the
future landing page.

## Scope and non-goals

In scope:

- The decision for `atode.nakamadevs.com` (option (a) of the issue).
- The zone baseline: SSL/TLS mode, minimum TLS version, TLS 1.3, Always Use
  HTTPS, Automatic HTTPS Rewrites, HSTS, DNSSEC, CAA, and the WAF and bot
  defaults.
- The order of the steps against the Namecheap parking records and the
  landing page.

Non-goals:

- Option (b), a Worker that proxies Atode. The owner decided against it on
  2026-12-08. The [Reopen conditions](#reopen-conditions) list what a later
  spec must cover.
- The landing page itself (the owner and Kei).
- Paid features: Snippets, Advanced Certificate Manager, Total TLS.
- The move of Atode to `atode.nakamadevs.com`. That is
  [#31](https://github.com/NakamaDevs/atode/issues/31).

## State on 2026-12-08

Measured from this Mac at 09:34 UTC with `dig`, `curl`, and `openssl`:

| Name | DNS | Who answers | Certificate |
|---|---|---|---|
| `nakamadevs.com` | Proxied A (`104.21.27.57`, `172.67.141.120`) | Cloudflare (`cf-ray`), then Namecheap: `302` to `http://www.nakamadevs.com/`, `X-Served-By: Namecheap URL Forward` | Universal SSL, Let's Encrypt `YE1`, SAN `nakamadevs.com`, `*.nakamadevs.com` |
| `www.nakamadevs.com` | Proxied (same addresses) | Cloudflare: HTTP gets `301` to HTTPS. HTTPS gets `200` with the Namecheap parking page | Universal SSL (same) |
| `atode.nakamadevs.com` | DNS only, CNAME `atode-hdd.exe.xyz.` | exe.dev | Let's Encrypt `YE2`, subject `atode.nakamadevs.com`, issued by exe.dev |

Other facts:

- Name servers: `greg.ns.cloudflare.com`, `paris.ns.cloudflare.com`.
- The zone has no CAA record.
- SSL/TLS mode is **Full**, set by Cloudflare's automatic SSL/TLS
  (owner comment on #33).
- **The apex and `www` still point to Namecheap parking.** The apex goes
  through Namecheap URL Forward. Their origin certificate is unknown. Full
  (strict) can break both names until the parking records go away.

## ADR: Atode stays DNS only

**Status:** accepted by the owner on 2026-12-08.

**Context.** exe.dev says that a proxied record "replaces your desired
CNAME/ALIAS targets with Cloudflare IP addresses and therefore breaks
exe.dev's custom domain support". The fix it gives is a Cloudflare Snippet or
Worker that rewrites the request to `vmname.exe.xyz`. Snippets are a paid
feature ([exe.dev custom domains](https://exe.dev/docs/cnames)). A Worker
would put Cloudflare between the client and the exe.dev proxy. Then the
server sees Cloudflare addresses in `X-Forwarded-For`, and the M9 client IP
rule (the rightmost entry, from a trusted peer) gives the wrong address. The
public origin, the GitHub OAuth callback, the cookies, and the cache rules
would all need new work and new tests.

**Decision.** `atode.nakamadevs.com` stays a DNS-only CNAME to
`atode-hdd.exe.xyz`. exe.dev issues and renews its certificate. The server's
own M9 rate limits and bot score protect it. No Worker, no Snippet, and no
Cloudflare rule targets it.

**Consequences.**

- Cloudflare does not route, cache, or protect HTTP traffic for a DNS-only
  record ([proxy status](https://developers.cloudflare.com/dns/proxy-status/)).
  So the WAF, Bot Fight Mode, Always Use HTTPS, the minimum TLS version, and
  DDoS protection at layer 7 do not apply to Atode.
- The Universal SSL certificate is served only for proxied records
  ([limitations](https://developers.cloudflare.com/ssl/edge-certificates/universal-ssl/limitations/)).
  Atode keeps the exe.dev certificate.
- Two zone settings still reach Atode: **DNSSEC** (it signs the CNAME) and
  **CAA** (a CAA record at the zone apex applies to every name, and a CA
  checks it before it issues a certificate for `atode.nakamadevs.com`). The
  HSTS `includeSubDomains` flag also reaches Atode, in the browser. See the
  checklist.
- The exe.dev proxy limits POST for each source address (see
  [deployment.md](../deployment.md#proxy-facts-for-issue-10)). That stays.

### Reopen conditions

A new spec is needed before Atode goes behind Cloudflare. It must cover the
list in #33 option (b): the client IP (`CF-Connecting-IP` trusted only from
Cloudflare ranges, and the effect on M9), `Host` and `X-Forwarded-Host` in
`public_origin.dart`, the GitHub OAuth callback and cookies, cache rules that
never cache API or authenticated answers, WAF and Bot Fight Mode effects on
the extension and the API, and Worker free-tier limits. Reasons to reopen: an
attack that the M9 limits cannot absorb, or an exe.dev outage of its TLS.

## Acceptance criteria

Each criterion names its proof. "Owner" marks a step that only the owner can
do in the Cloudflare dashboard. The proof is read-only output that an agent
or the owner records in `docs/deployment.md` and on #33.

```gherkin
Scenario: GH33-AC1 Keep Atode on DNS only
  Given the zone contains the Atode record
  When I check its DNS target and certificate issuer
  Then atode.nakamadevs.com is a DNS-only CNAME to atode-hdd.exe.xyz
  And exe.dev supplies its certificate and Cloudflare does not
```

Proof: manual, `dig +short atode.nakamadevs.com CNAME` and
`openssl s_client ... | openssl x509 -noout -issuer -subject`. Today: passes.

```gherkin
Scenario: GH33-AC2 Enforce the TLS minimum
  Given checklist step C3 sets minimum TLS 1.2
  When a client offers TLS 1.1 and then TLS 1.3 to nakamadevs.com
  Then the TLS 1.1 handshake fails and the TLS 1.3 handshake succeeds
```

Proof: manual, the `curl --tls-max 1.1` and `openssl -tls1_3`
commands of C3 and C4.

```gherkin
Scenario: GH33-AC3 Redirect HTTP to HTTPS
  Given step C5 enables Always Use HTTPS
  When a client opens http://nakamadevs.com/ or http://www.nakamadevs.com/
  Then Cloudflare returns 301 to the corresponding https:// URL
```

Proof: manual, `curl -sI`.

```gherkin
Scenario: GH33-AC4 Check strict origin TLS
  Given step C2 enables Full (strict)
  When a client opens https://nakamadevs.com/ and https://www.nakamadevs.com/
  Then neither host returns Cloudflare 526 (invalid origin certificate) or 525 (handshake failed)
```

Proof: manual, `curl -sI`. C2 waits for the parking records to go
(see the order).

```gherkin
Scenario: GH33-AC5 Permit certificate renewal
  Given the zone has a CAA record under step C8
  When I check its allowed issuers and Atode renewal
  Then the record allows letsencrypt.org
  And atode.nakamadevs.com can still renew its exe.dev certificate
```

Proof: manual, `dig CAA nakamadevs.com +short`, and the issuer
check of GH33-AC1 after the next renewal. If the owner skips C8, this
criterion does not apply.

```gherkin
Scenario: GH33-AC6 Check Atode after each zone change
  Given a checklist setting changed
  When I run mise run smoke and mise run e2e:deployed
  Then both pass against https://atode.nakamadevs.com after #31
  And before #31 both pass against https://atode-hdd.exe.xyz
```

Proof: deployed E2E.

```gherkin
Scenario: GH33-AC7 Record the applied settings
  Given the zone settings are in place
  When I read the "Cloudflare zone" section in docs/deployment.md
  Then it records the date, each setting and value, and proof of issuer, TLS version and redirect
  And it names Cloudflare as DNS host and Atode as DNS only
```

Proof: review of the doc.

## Checklist for the owner

Apply in this order. Each step names the dashboard path, the value, and the
proof. Paths are from the Cloudflare docs on 2026-12-08.

### Before the landing page (safe now)

| Step | Setting | Path | Value | Proof |
|---|---|---|---|---|
| C1 | Automatic SSL/TLS | SSL/TLS > Overview | Keep **Automatic** until C2. The recommender "will not change your setting to a less secure encryption mode" ([recommender](https://developers.cloudflare.com/ssl/origin-configuration/ssl-tls-recommender/)). | Screenshot of the mode |
| C3 | Minimum TLS Version | SSL/TLS > Edge Certificates | **TLS 1.2** ([minimum TLS](https://developers.cloudflare.com/ssl/edge-certificates/additional-options/minimum-tls/)) | `curl https://nakamadevs.com -svo /dev/null --tls-max 1.1` fails |
| C4 | TLS 1.3 | SSL/TLS > Edge Certificates | **On** ([TLS 1.3](https://developers.cloudflare.com/ssl/edge-certificates/additional-options/tls-13/)) | `openssl s_client -connect nakamadevs.com:443 -servername nakamadevs.com -tls1_3 </dev/null` connects |
| C5 | Always Use HTTPS | SSL/TLS > Edge Certificates | **On** ([Always Use HTTPS](https://developers.cloudflare.com/ssl/edge-certificates/additional-options/always-use-https/)) | `curl -sI http://nakamadevs.com` gives `301` to `https://` |
| C6 | Automatic HTTPS Rewrites | SSL/TLS > Edge Certificates | **On** ([rewrites](https://developers.cloudflare.com/ssl/edge-certificates/additional-options/automatic-https-rewrites/)) | Screenshot |
| C7 | WAF and DDoS defaults | Security > Settings | Keep the Free Managed Ruleset ("deployed by default on Free plans", [managed rules](https://developers.cloudflare.com/waf/managed-rules/)) and the automatic DDoS protection ([DDoS](https://developers.cloudflare.com/ddos-protection/)). Leave **Bot Fight Mode off** for now: it "may challenge API or mobile app traffic" and WAF rules cannot skip it ([Bot Fight Mode](https://developers.cloudflare.com/bots/get-started/bot-fight-mode/)). It does not touch Atode today, but it would if Atode is ever proxied. Do not turn on Under Attack mode except during an attack. | Screenshot |
| C8 | CAA (optional) | DNS > Records | If added: `0 issue "letsencrypt.org"` at the apex. Cloudflare then adds CAA records for its own Universal SSL CAs ([CAA](https://developers.cloudflare.com/ssl/edge-certificates/caa-records/)). exe.dev's certificate for Atode is Let's Encrypt (`YE2`, measured 2026-12-08), so `letsencrypt.org` must stay allowed. | `dig CAA nakamadevs.com +short` |
| C9 | DNSSEC (optional) | DNS > Settings > Enable DNSSEC, then the DS record at Namecheap | On. Turn off any old DNSSEC at Namecheap first, or resolvers can answer `SERVFAIL` ([DNSSEC](https://developers.cloudflare.com/dns/dnssec/)). | `dig DS nakamadevs.com +short`, `dig +dnssec nakamadevs.com A @1.1.1.1` shows `ad` |

### When the parking records go

| Step | Setting | Path | Value | Proof |
|---|---|---|---|---|
| C2 | SSL/TLS mode | SSL/TLS > Overview > Custom | **Full (strict)**. It needs an origin certificate that is not expired, is publicly trusted or from Cloudflare Origin CA, and matches the host name ([Full (strict)](https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/)). Set it only when the landing page origin replaces the Namecheap records, or after the owner deletes the parking records. Choosing Custom stops the automatic scans. | GH33-AC4 |

### After every proxied name serves valid HTTPS

| Step | Setting | Path | Value | Proof |
|---|---|---|---|---|
| C10 | HSTS | SSL/TLS > Edge Certificates > Enable HSTS | Start with `max-age` 1 month, **no** `includeSubDomains`, **no** preload. HSTS is hard to undo: a browser keeps it until `max-age` ends ([HSTS](https://developers.cloudflare.com/ssl/edge-certificates/additional-options/http-strict-transport-security/)). Raise it later. `includeSubDomains` would make browsers use HTTPS for every subdomain, Atode and any future name included. Atode serves HTTPS, so it would not break Atode, but it locks every future subdomain to HTTPS. Preload needs 12 months and a browser list submission. | `curl -sI https://nakamadevs.com \| grep -i strict-transport` |

## End outputs

- This spec, with the ADR.
- A "Cloudflare zone" section in `docs/deployment.md`, written after the
  owner applies the settings (GH33-AC7).
- The proof output of each step, on #33 and under `evidence/` with a dated
  file name, for example `evidence/2026-12-xx-cloudflare-zone.txt`.

## Validation plan

There is no code, so there is no failing test first. The proofs are the
read-only commands in the checklist:

1. Before any change, an agent records the state table above again (done on
   2026-12-08).
2. After each group of steps, an agent runs the proof commands and records
   the output.
3. After the last change, run `mise run smoke` and `mise run e2e:deployed`
   (GH33-AC6).

Not verified automatically: every dashboard setting. The screenshots and the
command output are the evidence. GH33-AC5 needs a certificate renewal, so it
can take up to 90 days to prove.

## Design notes

- No secrets. The checklist uses no API token. If the owner later wants these
  settings as code (Terraform or the Cloudflare API), that is a new issue and
  a token that only the owner holds.
- The M9 trust rule does not change: the server trusts `X-Forwarded-For` only
  from loopback and `172.16.0.0/12`. Cloudflare addresses are not trusted.

## Dependencies and order

- #31 (Atode at `atode.nakamadevs.com`) is open. The ADR does not wait for
  it. GH33-AC6 runs against the new name once #31 is done.
- C2 and C10 wait for the landing page, or for the owner to delete the
  parking records.
- #10 (done) is the protection that the ADR relies on.

## Risks

- **Full (strict) breaks the parking page.** A `526` on the apex and `www`.
  Mitigation: the order above.
- **HSTS lock-in.** A long `max-age` with `includeSubDomains` blocks plain
  HTTP on every subdomain for months. Mitigation: start short, no
  `includeSubDomains`.
- **A CAA record that omits Let's Encrypt** stops exe.dev from renewing the
  Atode certificate. The failure shows only at renewal. Mitigation: C8 text,
  and GH33-AC5.
- **DNSSEC at the wrong time** gives `SERVFAIL` for the whole zone, Atode
  included. Mitigation: C9 order.
- **No layer-7 protection for Atode.** A flood reaches the exe.dev proxy and
  the server. M9 limits each IP, and the exe.dev proxy limits POST. A large
  distributed attack is not covered. That is the accepted cost of the ADR.

## Open questions for the owner

1. **CAA and DNSSEC (C8, C9): now, later, or never?** Both add safety, and
   both can break Atode if done wrong. Recommendation: DNSSEC now, with the
   C9 order; CAA with `letsencrypt.org` now, because the zone has no CAA
   today and any CA can issue for it.
2. **Delete the Namecheap parking records before the landing page ships?**
   Options: (a) delete them now and let the apex and `www` return nothing or
   a Cloudflare redirect, then set C2; (b) wait for the landing page.
   Recommendation: (b), unless the parking page is a problem, because
   deleting gives visitors an error page.
3. **HSTS start value (C10).** Recommendation: 1 month, no
   `includeSubDomains`, raise to 6 months after one month with no problem.
