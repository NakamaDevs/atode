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
  Serverpod 4 (#63) reads a token only from the `Authorization` header of an
  endpoint call. It reads no token from the `auth` parameter of the query or
  the body, and `/livez` checks only the service secret of Serverpod. So
  those requests start no token check, and M9 has no failure to count for
  them.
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
| The client IP is in `ATODE_BLOCKED_RANGES` | the block score |

The exe.dev proxy always appends a valid IP, so only a process on the VM can
send a bad `X-Forwarded-For`. Those points go to the peer key, which is the
Docker gateway.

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

```gherkin
Scenario: M9-AC1 Read the address added by a trusted proxy
  Given a trusted proxy peer sends X-Forwarded-For: 203.0.113.7, 198.51.100.4
  When the server identifies the client IP
  Then it uses 198.51.100.4
```

Proof: unit test.

```gherkin
Scenario: M9-AC2 Ignore forwarding information from other peers
  Given the peer is not a trusted proxy and sends any X-Forwarded-For value
  When the server identifies the client IP
  Then it uses the peer address
```

Proof: unit test.

```gherkin
Scenario: M9-AC3 Ignore alternative forwarding headers
  Given a trusted proxy sends X-Real-IP or Forwarded without X-Forwarded-For
  When the server identifies the client IP
  Then it ignores both alternative headers and uses the peer address
```

Proof: unit test.

```gherkin
Scenario: M9-AC4 Score an invalid forwarded address
  Given the rightmost X-Forwarded-For entry from a trusted proxy is not an IP address
  When the server identifies the client IP
  Then it uses the peer address and adds 5 points to that peer's bot score
```

Proof: unit test.

```gherkin
Scenario: M9-AC5 Group addresses by protocol
  Given two IPv6 clients share a /64 and two IPv4 clients have different addresses
  When they send requests
  Then the IPv6 clients share one rate limit key
  And each IPv4 address has its own key
```

Proof: unit test.

```gherkin
Scenario: M9-AC6 Diagnose bad configuration
  Given ATODE_TRUSTED_PROXIES, ATODE_BLOCKED_RANGES, ATODE_BOT_MODE or a limit variable is invalid
  When the server starts
  Then it stops with an error naming the variable
```

Proof: unit test.

### Rate limits

```gherkin
Scenario: M9-AC7 Limit requests by IP
  Given the IP limit is N requests per window
  When one client IP sends N + 1 requests in one window
  Then the first N pass and request N + 1 gets 429
  And Retry-After is the remaining seconds rounded up to at least 1
```

Proof: unit test and integration test.

```gherkin
Scenario: M9-AC8 Limit a token across client IPs
  Given the token limit is N requests per window
  When one token sends N + 1 requests from different IPs in one window
  Then all header forms of that token count together
  And request N + 1 gets 429 with Retry-After
```

Proof: unit test and integration test.

```gherkin
Scenario: M9-AC9 Start a fresh window
  Given the previous limit window ended
  When the client sends a request
  Then the request passes and starts a new window
```

Proof: unit test.

```gherkin
Scenario: M9-AC10 Apply the IP failure limit
  Given N token checks failed for one IP in a window with failure limit N
  When the IP sends another request with or without a token
  Then the server returns 429 with Retry-After without checking the token

Scenario: M9-AC10 Count failed checks consistently
  Given the server receives a request
  When it accounts for failed token checks
  Then failures count for the Authorization header
  And the server does not check a token in the auth query or body parameter, and does not check a token on /livez
  And a missing token does not count as a failure
  And websocket paths answer 404

Scenario: M9-AC10 Include concurrent checks
  Given the failures plus running checks for an IP reach N
  When another token check starts
  Then the server rejects the check immediately without a database lookup
```

Proof: unit test and integration test.

```gherkin
Scenario: M9-AC11 Allow a recently authenticated token
  Given the IP failure limit blocks a client IP
  When it presents a token authenticated within the last 600 s
  Then the request passes
```

Proof: unit test and integration test.

```gherkin
Scenario: M9-AC12 Bound counter storage
  Given a counter table has ATODE_RATE_MAX_KEYS keys
  When a new key arrives
  Then the server evicts expired keys first and then the oldest ones
  And the count stays at or below the cap
```

Proof: unit test.

### Bot detection

```gherkin
Scenario: M9-AC13 Sum bot signals in one window
  Given each signal has a point value in a 600 s window
    | Signal                                              | Points          |
    | Failed token check                                  | 1               |
    | 429 response                                        | 2               |
    | Missing User-Agent                                  | 1               |
    | Unknown path (404)                                  | 1               |
    | Invalid X-Forwarded-For address from a trusted peer | 5               |
    | Client IP in ATODE_BLOCKED_RANGES                   | The block score |
  When one client IP collects signals in a window
  Then its score equals the sum of their points
```

Proof: unit test.

```gherkin
Scenario: M9-AC14 Log the bot score once
  Given the score reaches the log threshold
  When the request ends
  Then the server writes one bot_score line with the client IP, score and count of each signal
  And it writes that line only once per window
```

Proof: unit test.

```gherkin
Scenario: M9-AC15 Block a high score
  Given ATODE_BOT_MODE=block and a client IP reaches the block threshold
  When the IP sends its next request
  Then it gets 403 with Retry-After until the window ends
  And the server writes one bot_blocked line
  And a known-good token still passes
```

Proof: unit test and integration test.

```gherkin
Scenario: M9-AC16 Observe a high score without blocking
  Given ATODE_BOT_MODE=log
  When the score reaches the block threshold
  Then the server writes the bot_score line and allows the request
```

Proof: unit test.

```gherkin
Scenario: M9-AC17 Enforce a blocked range
  Given block mode is active and the client IP belongs to ATODE_BLOCKED_RANGES
  When the IP sends a request
  Then it gets 403
```

Proof: unit test.

### Logs

```gherkin
Scenario: M9-AC18 Record a refusal without secrets
  Given M9 returns its first 429 or 403 for a key in a window
  When the server logs the response
  Then one JSON object contains event, ip, scope and retryAfter, plus score for a bot block
  And later responses for that key in the window write no line
  And no line includes a bearer token, token hash or cookie value
```

Proof: unit test that scans the log lines for the token and its hash.

```gherkin
Scenario: M9-AC19 Keep normal traffic out of the limit log
  Given a normal request stays under every limit
  When the request ends
  Then M9 writes no log line
```

Proof: unit test.

```gherkin
Scenario: M9-AC20 Rotate production logs
  Given Docker uses the production Compose file
  When the server runs
  Then the server log rotates at 10 MB and keeps 3 files
```

Proof: `scripts/test_deploy_files.py` reads `docker compose config`.

### Deployed check

```gherkin
Scenario: M9-AC21 Check the deployed IP limit
  Given the first probe of the deployed server returns 200
  And requests go through https://atode-hdd.exe.xyz
  When the VM sends the IP limit plus 10 GET /livez requests in one window
  Then some requests receive 429 with Retry-After
  And the bot score stays below the block threshold

Scenario: M9-AC21 Stop when an earlier window still applies
  Given an earlier run still limits the VM address
  When the first probe returns a status other than 200
  Then the script reports how long to wait and sends nothing more
```

Proof: `mise run e2e:rate-limit:deployed` output in the release notes.

```gherkin
Scenario: M9-AC22 Check the deployed failure limit
  Given the burst's IP window ended on the deployed server
  When the VM check sends more wrong tokens than the failure limit
  Then early requests receive 401 and later requests receive 429 with Retry-After
  And a proxy 429 without Retry-After causes a retry because that call never reached the server
```

Proof: the same output.

```gherkin
Scenario: M9-AC23 Check the logged client address
  Given the deployed checks ran
  When I read the M9 server log lines
  Then they show only one client IP, the VM address seen by the proxy
  And they exclude the Docker gateway (172.16.0.0/12) and loopback
  And they also exclude the test's forged X-Forwarded-For value
```

Proof: the log lines in the `mise run e2e:rate-limit:deployed` output.

```gherkin
Scenario: M9-AC24 Confirm normal access after limit checks
  Given the deployed checks finished
  When the owner's token calls list from the Mac
  Then the call succeeds and mise run smoke and mise run e2e:deployed pass
  And smoke accepts 429 for refused calls
```

Four smoke runs in 10 minutes reach the failure limit. It took six before
GH-53 added a refused call to each run.

Proof: smoke and deployed E2E output in the release notes.

## Out of scope

- Counters shared by more than one server process.
- A list of bad ranges from an outside feed.
- Limits for each endpoint. All endpoints share the limits above.
- Serverpod's diagnostic events keep their `remoteInfo` value. Atode does not
  read or ship those events.
