## Evidence

This release moves the public address to `https://atode.nakamadevs.com`
(#31). Sign-in now sends that callback URL to GitHub. The old name
`https://atode-hdd.exe.xyz` still works: browser paths (`GET` and `HEAD`,
and a `POST` under `/auth/`) get `308` to the new name, and endpoint calls
and `/livez` are answered as before. Compose sets
`ATODE_LEGACY_HOSTS=atode-hdd.exe.xyz`. The DNS record stays DNS-only.

It also changes two release tools. `mise run e2e:rate-limit:deployed`
writes `<client-ip>`, `<forged-ip>`, and `<proxy-ip>` in place of IP
addresses. `mise run release:check` refuses evidence that names a public IP
address. The repository is public, so no evidence file holds an IP address.

Deployed on 2026-12-09, before the smoke run at 17:45 UTC: `0.6.0-de7f2875fe79` (GitHub
deployment 8417808243, `environment_url` https://atode.nakamadevs.com). The
deploy wrote the `before-0.6.0-de7f2875fe79.dump` database backup first.
See `deploy-output.txt`.

After `de7f287`, main changed no server code and no deploy file before this
release. The server changes are only a test
(`test/integration/gh38_batch_http_test.dart`) and the changelog. So the
deployed image matches what this release holds.

| Check | Result | File |
|---|---|---|
| Smoke against both names: the new name answers, the old name answers a token call (200) and sends sign-in to the new name (308) | passed | `smoke-output.txt` |
| Deployed E2E (`mise run e2e:deployed`) | 19 passed, 4 skipped (M8 and M10 sign-in need the local stub GitHub; GH40-AC19 needs a local server with a limit of 3) | `e2e-deployed-output.txt` |
| Sign-in start on the new name sends `redirect_uri=https://atode.nakamadevs.com/auth/github/callback`; on the old name it gets `308` to the new name | passed | `redirect-check.txt` |
| M9 rate limits on the new deploy: a burst gets 429 with `Retry-After` (11 of 610), wrong tokens get 401 ten times and then 429 (2 of 2), and the log lines show `<client-ip>`, which matched the caller | passed | `rate-limit-deployed-output.txt` |
| GH31-AC14: the owner signs in with real GitHub on https://atode.nakamadevs.com | passed, checked by the owner on 2026-12-09: the owner reached the signed-in web app. No screenshot, because the repository is public. | (text only) |

Known limits:

- A sign-out from a tab that is still on the old name fails with `403`.
  The `308` makes the browser send `Origin: null` and no `SameSite=Strict`
  cookie. The session expires within 7 days. Sign in again on the new name
  to get a tab there. See `docs/specs/gh-31-custom-domain.md`.
- A rollback to `server-v0.5.0` or older sends the old callback URL. The
  OAuth App holds both callback URLs, so sign-in still works on the old
  name.

What I did not check in production:

- A sign-out on the old name. The `403` above comes from the spec analysis,
  not from a run.
- The proxy behavior for the new name past what smoke and the E2E cover.
- Old-name links in other clients past the extension. The extension keeps a
  stored URL; the local E2E covers that (`evidence/chrome-extension-v0.5.0`).
