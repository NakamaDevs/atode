## Evidence

This folder collects the evidence for #38 (batch changes and back off from
the proxy limit). The release notes are not complete yet: the extension E2E
output follows when the release is cut.

### Proxy POST probe (GH38-AC2)

`mise run probe:proxy-post` ran from the Mac on 2026-12-09, once for each
public host. Each run made a test account with a random token, sent 50
`save` calls of one link each back to back, and deleted the account and its
links after.

| Host | 200 | 429 | Other | Time for 50 calls |
|---|---|---|---|---|
| `https://atode.nakamadevs.com` | 50 | 0 | 0 | 19 s |
| `https://atode-hdd.exe.xyz` | 50 | 0 | 0 | 19 s |

At about 2.6 calls each second, the proxy refused no successful,
authenticated POST. The measurement in #38 (2026-12-08) sent POSTs from the
VM that the server answered with `401`, `403`, or `429`; at a steady 2 each
second, only about 1 each second passed. So the proxy does not limit
successful POSTs the same way, at least at this rate and from this address.
A faster burst was not tried. The proxy's own `429` was not seen, so its
headers are still not known.

Files:

- `proxy-post-probe-atode.nakamadevs.com.txt`
- `proxy-post-probe-atode-hdd.exe.xyz.txt`

No file holds a token or an IP address.
