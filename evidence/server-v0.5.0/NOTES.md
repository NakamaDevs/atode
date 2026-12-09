## Evidence

This release puts the web app (M10, #12) into the server image. The server
serves it at `/` on the API port, with its strict Content-Security-Policy.
It also changes the web app's `Referrer-Policy` to `same-origin`, so the
sign-out form sends its real `Origin`. At start the server logs how many web
app files it serves (`Web app: 3 files from web.`), or a `WARNING Web app`
line when it has none.

It also holds the per-account link limit of #40 (migration
`20261209154305139`, `account."maxLinks"`). The #40 section at the end
covers that part.

Deployed twice on 2026-12-09. See `deploy-output.txt`.

1. `0.5.0-e7de5db46703` at 16:42 UTC (GitHub deployment 8416123834). That
   was #12 only. The owner's M10-AC19 check ran on it.
2. `0.5.0-558f2b2384f3` at 17:01 UTC (GitHub deployment 8416654021). That is
   main with #40, the commit before the #40 evidence and the release commit.
   Smoke and the deployed E2E below ran on it.

Each deploy wrote a `before-<release>.dump` database backup first.

After `558f2b2`, main changed only the extension and the sync code of
`packages/atode_client` (#38) before this release. Neither the server nor
the web app uses that code. I built the web app again at `f84da8a`: its
`index.html`, `main.dart.js`, and `styles.css` have the same SHA-256 as the
deployed ones (`5b920147…` for `main.dart.js`). So the deployed image
matches what this release holds.

| Check | Result | File |
|---|---|---|
| Smoke against https://atode.nakamadevs.com, with the new M10-AC17 check (`/` answers with the exact web app CSP) | passed | `smoke-output.txt` |
| Deployed E2E (`mise run e2e:deployed`, M3, M5, M6, M11 against production) | 19 passed, 4 skipped (M8 and M10 sign-in need the local stub GitHub; GH40-AC19 needs a local server with a limit of 3) | `e2e-deployed-output.txt` |
| `ssh exe.dev share show atode-hdd`, after the second deploy: only port 8080 is public | passed | `share-show-output.txt` |
| M10-AC19: the owner signs in with real GitHub on https://atode-hdd.exe.xyz/ | passed, checked by the owner on 2026-12-09 at about 16:43 UTC: the page showed the owner's devices and saved links. No screenshot here, because the repository is public. | (text only) |
| The web app flow with the stub GitHub (M10-AC18) | passed locally | `evidence/web-v0.1.0/e2e-output.txt` |

Known limits:

- GitHub sign-in works only on `https://atode-hdd.exe.xyz` until the GH-31
  OAuth App change. See `docs/deployment.md`.
- No ETag: each page load downloads the web app again, about 330 KB.
- During the owner's check the first address was `/?signin=failed`, while
  the old session was still valid. No new session was made at that time, so
  a stale callback URL failed, most likely a tab that Chrome restored after
  the Mac restarted. That failure path logs nothing. #43 tracks the fix.
- A rollback to `server-v0.4.0` or older removes the web app. Run smoke
  after a rollback. See `docs/deployment.md`.

What I did not check in production:

- Add, rotate, and revoke a device through the web app. The local E2E
  covers them with the stub GitHub. The production check did not change the
  owner's devices.
- The M9 rate limits. This release does not change them.

## #40 link limit

Checked on the second deploy (`0.5.0-558f2b2384f3`), on 2026-12-09 at
17:06 UTC. Spec: `docs/specs/gh-40-link-quota.md`.

| Check | Result | File |
|---|---|---|
| GH40-AC20: `mise run e2e:link-quota:deployed`. A test account with a limit of 3 links saves 3 links (200), gets `LinkQuotaExceeded` with the limit 3 for 1 more link (400), and sends one delete with one new link (200) | 7 passed, 0 failed | `link-quota-deployed-output.txt` |
| The test account, its client, its token hash, and its links are deleted. A count in the database after the run gave 0 test accounts, 0 test links, and 1 account | passed | `link-quota-deployed-output.txt` (last line), and this note |
| GH40-AC21: the server log holds a `link_count` line for the owner's account, with the production limit 250000, and one `link_quota_refused` line for the test account. The lines hold ids and numbers only | passed | `link-quota-log-lines.txt` |
| GH40-AC19: the extension with a local server that has a limit of 3 | passed locally in Chrome on 2026-12-09, before the push. It goes into the evidence of the next `chrome-extension-v` release | (text only) |
| Unit and integration tests of GH40-AC1 to AC18 | passed in `mise run verify` | (text only) |

What this check did not prove:

- A refusal at the real limit of 250,000 links. The tests use limits of 2
  to 5 links, and the `link_count` line shows the limit that production
  uses.
- The cost of the count with 150,000 links. The spec lists it as a risk,
  for the GoodLinks import (#32).
- The message that the extension 0.4.0 shows for the new error. It is not
  tested. The extension that knows the error is the next
  `chrome-extension-v` release.

Known limits:

- Tombstones have no limit. The M9 rate limits are the only bound for them.
- A refused call writes its rows and then rolls back. The spec lists the
  cost under Risks.
