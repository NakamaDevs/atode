## Evidence

This release is mostly M9 (#10): rate limits, the client IP from the proxy
header, and the bot score. It also ships #7's M11 server changes: link
state merges in `link.update`, the `link.changes` feed, and tombstones for
deleted links. They are in the changelog lines above. No deployed scenario
checks M11 yet. The deployed E2E below passed with the M11 code in, but it
does not call `link.update` or `link.changes`.

Deployed `0.3.0-1c97beeeb674` to https://atode-hdd.exe.xyz on 2026-12-08 at
about 08:47 UTC (GitHub deployment 8373299486). See `deploy-output.txt`. The
VM runs the default limits: no `shared/guard.env` yet.

| Check | Result | File |
|---|---|---|
| Smoke against production | passed | `smoke-output.txt` |
| Deployed E2E (`mise run e2e:deployed`, extension against production) | 14 passed, 2 skipped (they need the local stub GitHub) | `e2e-deployed-output.txt` |
| M9-AC21: a burst gets 429 with `Retry-After` | 11 of 610 GET `/livez` got 429, `scope: ip` in the log | `rate-limit-deployed-output.txt` |
| M9-AC22: wrong tokens slow down | the first 10 got 401, the next 2 got 429 with `Retry-After` 585 | `rate-limit-deployed-output.txt` |
| M9-AC23: the log shows the real client IP | every M9 line has `<client-ip>`, not the forged `203.0.113.66` and not the Docker gateway | `rate-limit-deployed-output.txt` |
| Bot block in production | an earlier run reached score 50 and logged `bot_blocked` | `proxy-limit-measurements.txt` |
| The owner is not locked out | the checks ran from the VM; 6 requests from the owner's Mac during a flood all got 200 | `proxy-limit-measurements.txt` |

The checks run on the VM through the public URL, so the client IP is the
VM's outgoing address. After a run, the failed authentication limit holds
that address for 10 minutes. Nothing else uses it.

One finding from the testing: the exe.dev proxy has its own limit. It allows
about one POST each second for each source address, after a first burst of
10 to 30, and answers its own 429 with no `Retry-After`. It does not limit
GET. So the burst check uses GET `/livez`. Whether this slows a real sync
with many saves is open in #38.

What I did not check in production:

- The token limit (300 in 60 s) and the known-good token bypass. The
  integration tests cover them (M9-AC8, AC10, AC11, AC17).
- IPv6 clients and the `/64` key. The proxy sent IPv4 addresses.
- A blocked range from `ATODE_BLOCKED_RANGES`. It is empty in production.
- M11 behavior itself. The deployed E2E passed with it in, but no scenario
  tests `link.update` or `link.changes` against production.
- That `<client-ip>` is the VM's address by a second source. It is what the
  proxy put in `X-Forwarded-For` for requests from the VM.

The smoke and E2E ran on `1c97bee`. The commits after it and before the tag
change only the deployed check script, its tests, and docs, so the server
image is the same.
