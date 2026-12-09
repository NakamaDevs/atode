## Evidence

This release holds one extension change, from #38. When the server refuses
one change in a sync, the other changes still sync. The extension sends the
queue in chunks of 100 states. When the server refuses a chunk with
`InvalidUpdateRequest`, the extension sends each half again until it finds
the refused change. It drops that change from the queue, keeps the link in
the extension, and the popup says "Synced at HH:MM. 1 link could not sync."
A new change of that link tries again. The owner chose this on 2026-12-09
(#38 question 4, option b).

| Check | Result | File |
|---|---|---|
| GH38-AC12 to AC14: split, drop, count, and no drop on a `429` or another error | passed | `link_syncer_test.dart` in `mise run verify` |
| GH38-AC13: the popup text | passed | `popup_controller_test.dart` in verify |
| Local E2E (`mise run e2e`, real Chrome and a local server) on commit `7f8a539` | 25 passed | `e2e-output.txt` |
| Version 0.6.0 in the manifest and the pubspec | passed | `manifest_test.dart` and `test_extension_build.py` in verify |

The E2E ran on local commit `7f8a539`, before the push, and holds both
commits of this release. A rebase before the push changed only the commit
ids; it brought no extension changes.

Not verified:

- No E2E covers a refused state in Chrome. The proof is the unit tests,
  which use the real `ServerpodSyncBackend` and an endpoint that refuses one
  URL. The production server has no state that it refuses today.
- No test covers a change that the user makes while a sync runs: that link
  is queued again, so it is not counted. The code handles it.
- A refused change does not reach the server. The link stays only in this
  extension until the user changes it again. The popup count says so.

The probe below was also done for #38, before this release. Its result is
in the 0.5.0 notes too.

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

- `e2e-output.txt`
- `proxy-post-probe-atode.nakamadevs.com.txt`
- `proxy-post-probe-atode-hdd.exe.xyz.txt`

No file holds a token or an IP address.
