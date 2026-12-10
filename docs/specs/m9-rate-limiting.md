# M9 spec: rate limiting, client IP detection, and bot detection

Issue: [#10](https://github.com/NakamaDevs/atode/issues/10).
Release: the next `server-v` release after M8 (`server-v0.2.0`).

Since M7 the API is public at `https://atode-hdd.exe.xyz`. A token stops
strangers from reading or writing links. Nothing stops them from sending many
requests or from guessing tokens. M9 adds three protections to the Serverpod
server:

- a rate limit for each client IP and for each token, with a stricter limit
  for failed authentication;
- a client IP that comes only from the exe.dev proxy header;
- a bot score for each client IP that logs first and blocks above a
  threshold.

Each criterion names its proof. A test proves a criterion when its name starts
with the criterion ID. Unit tests use a fake clock. Integration tests run the
real server against the real Postgres in Docker.

## Research

### Serverpod 3.4 has middleware but no rate limiting

We read the 3.4.13 source in the pub cache (`serverpod-3.4.13`, `relic-1.2.0`,
`relic_core-1.2.0`).

- There is no rate limiter. A search for `rate limit`, `ratelimit`, and
  `too many requests` in `serverpod-3.4.13/lib` finds nothing. Relic has the
  typed `Retry-After` header (`relic_core/lib/src/headers/typed/headers/retry_after_header.dart`),
  and no limiter.
- `Server.addMiddleware(Middleware)` (`lib/src/server/server.dart:160`) adds a
  Relic middleware on `/`. It wraps every API call and every web route,
  including the M8 sign-in routes. A middleware sees the request before
  Serverpod dispatches it and sees the response after. M8 already uses this
  hook for GitHub sign-in.
- A `401` answer does not show every token check. Serverpod reads a token
  from the `Authorization` header, else from an `auth` parameter in the query
  or the JSON body (`server.dart:468-469`). `/livez` checks a header token
  and answers `200` either way (`server.dart:314-334`). A websocket `auth`
  message checks a token for each message. So M9 counts failures in the
  authentication handler, which every token check calls. The middleware runs
  Serverpod in a zone that holds the client of the request, so the handler
  knows whose check failed. Atode has no streaming endpoints, so the
  websocket paths answer `404`.
- Serverpod unwraps a header in many forms (`Bearer`, `bearer`, `Basic` with
  base64, or the bare token: `unwrapAuthHeaderValue`). M9 keys a token by the
  unwrapped value, so one token has one count.
- **Serverpod's own client address is not safe behind exe.dev.**
  `Request.remoteInfo` (`lib/src/util/request_extension.dart`) takes the first
  `Forwarded` element, then the **first** `X-Forwarded-For` entry, then the
  TCP peer. The first entry is the one a client can forge (see the next
  section). Serverpod uses `remoteInfo` only in its diagnostic events. M9 must
  not use it.

Decision: our own Relic middleware, added with `addMiddleware`. No new
dependency.

### The exe.dev proxy and the client IP

The probe of 2026-12-07 is in [deployment.md](../deployment.md#proxy-facts-for-issue-10)
(evidence: `proxy-headers.txt` in the `server-v0.1.0` release):

- The proxy appends the client IP to `X-Forwarded-For`. A value that the
  client sends stays at the front. **Only the rightmost entry is trusted.**
- The proxy does not set `X-Real-IP`. A client value passes through. The
  server ignores `X-Real-IP` and `Forwarded`.
- No header proves that a request came through the proxy. The network path
  does: the VM has no public address, and the server port is published on
  `127.0.0.1` only. Inside Docker, the TCP peer of every request is the
  bridge gateway (`172.18.0.1`).

MDN states the same rule for a proxy chain: use the rightmost entry that a
trusted proxy added, because "the leftmost values are not trustworthy"
([X-Forwarded-For](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/X-Forwarded-For#security_and_privacy_concerns)).

Decision: the server reads `X-Forwarded-For` only when the TCP peer is a
trusted proxy address. The default trusted set is loopback (`127.0.0.0/8`,
`::1`) and the private Docker range (`172.16.0.0/12`). The client IP is then
the rightmost entry. Otherwise the client IP is the TCP peer.

An IPv6 client can use many addresses from one `/64`. The server keys an IPv6
client by its `/64` prefix, so one host cannot get a fresh limit for each
address.

### Where the counters live

One VM runs one server process, so counters live in memory. Postgres would add
a write to every request. Redis would add a service. Both make sense only with
more than one server process. When that happens, a later issue moves the
counters.

Effects: a restart resets all counters. That is acceptable, because the
windows are short (at most 10 minutes). The number of tracked keys has a cap,
so a flood of new addresses cannot use up the memory.

### What we log and how long we keep IPs

An IP address is personal data in the EU when the operator can link it to a
person (CJEU, [Breyer, C-582/14](https://curia.europa.eu/juris/liste.jsf?num=C-582/14)).
GDPR Article 5(1)(c) and (e) ask for data minimization and storage
limitation ([Regulation 2016/679](https://eur-lex.europa.eu/eli/reg/2016/679/oj)).
So M9 keeps the least it needs:

- The server writes one log line for an event only: the first `429` of a key
  in a window, a bot score that reaches the log threshold, and a bot block.
  It writes no line for a normal request. So a burst gives one line, not one
  line for each request.
- A line holds the event, the client IP, the scope, and the `Retry-After`
  value or the score signals. It never holds a token, a token hash, or a
  cookie.
- The counters are in memory only. The server forgets a key when its window
  ends. No IP goes into Postgres.
- Docker rotates the server log at 10 MB and keeps 3 files.

### Status codes

- `429 Too Many Requests` with `Retry-After` in seconds
  ([RFC 6585, section 4](https://www.rfc-editor.org/rfc/rfc6585#section-4);
  [RFC 9110, section 10.2.3](https://www.rfc-editor.org/rfc/rfc9110#section-10.2.3)).
- `403 Forbidden` with `Retry-After` for a bot block.

## Limits

The defaults are below. Each limit is an environment variable, so a test can
make it small. Production uses the defaults.

| Limit | Key | Default | Variable |
|---|---|---|---|
| Requests | client IP | 600 in 60 s | `ATODE_RATE_IP` |
| Requests | token | 300 in 60 s | `ATODE_RATE_TOKEN` |
| Failed authentication | client IP | 10 in 600 s | `ATODE_RATE_AUTH_FAILURES` |
| Bot score: log | client IP | 10 | `ATODE_BOT_LOG_SCORE` |
| Bot score: block | client IP | 50 | `ATODE_BOT_BLOCK_SCORE` |
| Bot score window and known-good time | client IP, token | 600 s | `ATODE_BOT_WINDOW` |
| Tracked keys | each counter table | 50000 | `ATODE_RATE_MAX_KEYS` |

A rate limit has the form `<count>/<seconds>`, for example `600/60`. The bot
scores and the window are positive whole numbers. A window is fixed: it starts
with the first event of the key and ends after its length.

`ATODE_TRUSTED_PROXIES` is a comma-separated list of CIDR ranges. Its default
is `127.0.0.0/8,::1/128,172.16.0.0/12`. `ATODE_BLOCKED_RANGES` is a
comma-separated list of CIDR ranges that are known to be bad. Its default is
empty. `ATODE_BOT_MODE` is `block` (default) or `log`.

The token key is the SHA-256 hash of the unwrapped token. The server never
keeps the token itself.

Limits are for each IPv4 address and each IPv6 `/64`. A client with many
addresses gets more requests and more guesses. That is acceptable: a token
is 32 random bytes, so guessing it is not possible, and the limits are there
to keep one client from using up the server.

Bot score signals for one client IP, in one 600 s window:

| Signal | Points |
|---|---|
| A failed token check | 1 |
| A `429` answer | 2 |
| A request with no `User-Agent` | 1 |
| An unknown path (`404`) | 1 |
| An `X-Forwarded-For` value from a trusted proxy that is not an IP | 5 |

The exe.dev proxy always appends a valid IP, so only a process on the VM can
send a bad `X-Forwarded-For`. Those points go to the peer key, which is the
Docker gateway.
| The client IP is in `ATODE_BLOCKED_RANGES` | the block score |

### Owner safety

The owner must not lose access when a client of the owner misbehaves, or when
we test production.

- A token that authenticated in the last 600 s (`ATODE_BOT_WINDOW`) is a
  **known-good token**. Each authentication starts the 600 s again. A
  request with a known-good token passes the failed-authentication limit and
  a bot block. It still counts against the IP and token request limits. An
  attacker cannot use this, because the attacker does not have a valid token.
- The request limits are much higher than the extension needs. A sync of 500
  links is at most a few list pages (up to 500 links each) and 1 save for
  each new link.
- The deployed burst check runs from the VM through the public URL. Its client
  IP is the VM's outgoing address, not the owner's address.
- The exe.dev proxy has its own limit (measured 2026-12-08). It allows about
  one POST each second for each source address, after a first burst of 10 to
  30, and answers its own `429` with no `Retry-After` and the body
  `Too Many Requests`. It did not limit GET: 1,500 GET requests at 32 in
  parallel all passed. A second source was not slowed during a flood. So a
  POST burst stops at the proxy before the server's IP limit, and the
  deployed burst check uses GET `/livez`. The measured POSTs got `401`,
  `403`, or `429` from the server; whether the proxy treats a `200` POST the
  same is not known (#38).

## Criteria

### Client IP

**M9-AC1.** Given a request from a trusted proxy peer with
`X-Forwarded-For: 203.0.113.7, 198.51.100.4`, when the server finds the client
IP, then the client IP is `198.51.100.4`.
Proof: unit test.

**M9-AC2.** Given a request from a peer that is not a trusted proxy, with any
`X-Forwarded-For`, when the server finds the client IP, then the client IP is
the peer address.
Proof: unit test.

**M9-AC3.** Given a request from a trusted proxy peer with `X-Real-IP` or
`Forwarded` and no `X-Forwarded-For`, when the server finds the client IP,
then the client IP is the peer address. The server ignores both headers.
Proof: unit test.

**M9-AC4.** Given a trusted proxy peer whose rightmost `X-Forwarded-For` entry
is not an IP address, when the server finds the client IP, then the client IP
is the peer address and the bot score of the peer gets 5 points.
Proof: unit test.

**M9-AC5.** Given two IPv6 clients in one `/64`, when they send requests, then
they share one rate limit key. Given IPv4 clients, then each address is its
own key.
Proof: unit test.

**M9-AC6.** Given a bad value in `ATODE_TRUSTED_PROXIES`,
`ATODE_BLOCKED_RANGES`, `ATODE_BOT_MODE`, or a limit variable, when the server
starts, then it stops with an error that names the variable.
Proof: unit test.

### Rate limits

**M9-AC7.** Given an IP limit of N per window, when one client IP sends N + 1
requests in the window, then the first N pass and request N + 1 gets `429`
with `Retry-After` equal to the seconds left in the window, rounded up, and at
least 1.
Proof: unit test and integration test.

**M9-AC8.** Given a token limit of N per window, when one token sends N + 1
requests in the window from different client IPs, then request N + 1 gets
`429` with `Retry-After`. Every header form of one token counts as one
token.
Proof: unit test and integration test.

**M9-AC9.** Given a window that ended, when the client sends a request, then
the request passes and a new window starts.
Proof: unit test.

**M9-AC10.** Given an IP failure limit of N, when token checks for one client
IP fail N times in the window, then its next request gets `429` with
`Retry-After`, with or without a token, and the server checks no token. A
failure is a token check that fails, whatever carried the token: the
`Authorization` header, the `auth` query or body parameter, or `/livez`. A
request with no token is not a failure. Checks that run at the same time
count too: when failures plus running checks reach N, a new check fails at
once, with no database lookup. The websocket paths answer `404`.
Proof: unit test and integration test.

**M9-AC11.** Given a client IP that the failure limit blocks, when it sends a
known-good token, then the request passes. A token stays known-good for 600 s
after its last authentication.
Proof: unit test and integration test.

**M9-AC12.** Given the keys of one counter table reach `ATODE_RATE_MAX_KEYS`,
when a new key arrives, then the server drops expired keys first, then the oldest keys, and
the count stays at or below the cap.
Proof: unit test.

### Bot detection

**M9-AC13.** Given the signals in the table, when a client IP collects them in
one window, then its score is the sum of their points.
Proof: unit test.

**M9-AC14.** Given a score that reaches the log score, when the request ends,
then the server writes one `bot_score` line with the client IP, the score, and
the count of each signal. It writes the line once for each window.
Proof: unit test.

**M9-AC15.** Given `ATODE_BOT_MODE=block` and a score that reaches the block
score, when the client IP sends its next request, then it gets `403` with
`Retry-After` until the window ends, and the server writes one `bot_blocked`
line. A known-good token passes.
Proof: unit test and integration test.

**M9-AC16.** Given `ATODE_BOT_MODE=log`, when a score reaches the block score,
then the server writes the `bot_score` line and does not block.
Proof: unit test.

**M9-AC17.** Given a client IP in `ATODE_BLOCKED_RANGES` and block mode, when
it sends a request, then it gets `403`.
Proof: unit test.

### Logs

**M9-AC18.** Given the first `429` or `403` answer from M9 for a key in a
window, when the server logs it, then the line is one JSON object with
`event`, `ip`, `scope`, and `retryAfter` (and `score` for a bot block). Later
answers in the same window write no line. No line holds the bearer token, its hash, or a cookie value.
Proof: unit test that scans the log lines for the token and its hash.

**M9-AC19.** Given a normal request under every limit, when it ends, then M9
writes no log line.
Proof: unit test.

**M9-AC20.** Given the production Compose file, when Docker runs the server,
then the server log rotates at 10 MB with 3 files.
Proof: `scripts/test_deploy_files.py` reads `docker compose config`.

### Deployed check

**M9-AC21.** Given the deployed server, when a script on the VM sends more
GET `/livez` requests than the IP limit through `https://atode-hdd.exe.xyz`
within one window, then some get `429` with `Retry-After`. The burst is the
IP limit plus 10, so the bot score stays under the block score. When a first
probe does not get `200`, an earlier run still limits the VM's address: the
script says how long to wait and sends nothing more.
Proof: `mise run e2e:rate-limit:deployed` output in the release notes.

**M9-AC22.** Given the deployed server and the end of the burst's IP window,
when a script on the VM sends more wrong tokens than the failure limit, then
the first ones get `401` and the later ones `429` with `Retry-After`. A proxy
`429` (no `Retry-After`) never reaches the server, so the script sends that
token again.
Proof: the same output.

**M9-AC23.** Given the deployed checks above, when we read the server log,
then the M9 lines show one client IP: the address that the proxy saw for the
VM. It is not the Docker gateway (`172.16.0.0/12`), not loopback, and not the
forged `X-Forwarded-For` value that the script sends.
Proof: the log lines in the `mise run e2e:rate-limit:deployed` output.

**M9-AC24.** Given the deployed checks ran, when the owner's token calls
`list` from the Mac, then the call works. `mise run smoke` and
`mise run e2e:deployed` pass after M9. Smoke accepts `429` for its refused
calls, because four smoke runs in 10 minutes reach the failure limit
(six before GH-53 added one refused call to a run).
Proof: smoke and deployed E2E output in the release notes.

## Out of scope

- Counters shared by more than one server process.
- A list of bad ranges from an outside feed.
- Limits for each endpoint. All endpoints share the limits above.
- Serverpod's diagnostic events keep their `remoteInfo` value. Atode does not
  read or ship those events.
