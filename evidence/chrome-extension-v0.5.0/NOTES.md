## Evidence

This release holds the extension changes of #31, #40, #38, and #12:

- #31: the options page suggests `https://atode.nakamadevs.com/` when no
  server URL is stored. A stored URL, such as the old
  `https://atode-hdd.exe.xyz/`, stays and keeps working.
- #40: the popup shows when the account on the server is full, keeps the
  queue, and sends deletes first.
- #38: sync waits for more saves, backs off after a `429`, and paces a
  long sync. The extension now asks for the `alarms` permission.
- #12: `package:atode_client` exports `UuidValue`.

The local E2E ran on commit `93dbf77`, which has every extension change in
this release.

| Check | Result | File |
|---|---|---|
| Unit tests (`apps/chrome_extension`, in `mise run verify`) | passed | none |
| Local E2E (`mise run e2e`, real Chrome and a local server) | 24 passed, with GH38-AC11 and GH40-AC19 | `e2e-output.txt` |
| GH31-AC7 and GH31-AC8: the default URL, and a stored old URL stays | passed | `options_controller_test.dart` in verify |
| Version 0.5.0 in the manifest and the pubspec | passed | `manifest_test.dart` and `test_extension_build.py` in verify |

#40 link limit: the popup shows the full-account status with the server's limit, keeps the queue, and sends deletes first. Proof: GH40-AC19 in e2e-output.txt (local server with a limit of 3). Not verified against production: the extension status with the real limit of 250,000.

#38: the local E2E has GH38-AC11. A local proxy answers `429`, and the
extension waits, shows "Sync waits", and sends the link after the retry. That
test covers a retry by timer only, not by alarm. The #38 proxy probe
(`mise run probe:proxy-post`, 2026-12-09) sent 50 saves to each public name at
about 2.6 calls each second, and all 50 got `200`. I did not check the #38
behavior (debounce, backoff, pacing) against production.

Open risk: nobody knows if the exe.dev proxy's own `429` has
`Access-Control-Allow-Origin`. If it does not, the extension sees that `429`
as a network error and does not back off. The probe got no `429`, so its
headers were not seen.

No screenshot of the options page: the owner chose to skip it. The extension
evidence is the local E2E.

What I did not check:

- The upgrade from an installed 0.4.0 in a real browser profile. Chrome
  shows no install warning for the new `alarms` permission.
- This exact build against the production server. The deployed E2E of
  `server-v0.6.0` ran the extension at `de7f287`, before the 429 fix
  `b007909`. See `evidence/server-v0.6.0/e2e-deployed-output.txt`.
