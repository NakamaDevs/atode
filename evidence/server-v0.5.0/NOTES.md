## Evidence

This release puts the web app (M10, #12) into the server image. The server
serves it at `/` on the API port, with its strict Content-Security-Policy.
It also changes the web app's `Referrer-Policy` to `same-origin`, so the
sign-out form sends its real `Origin`. At start the server logs how many web
app files it serves (`Web app: 3 files from web.`), or a `WARNING Web app`
line when it has none.

Deployed `0.5.0-e7de5db46703` on 2026-12-09 at 16:42 UTC (GitHub deployment
8416123834). That is the commit before this evidence and the release
commit. See `deploy-output.txt`. The deploy wrote the database backup
`before-0.5.0-e7de5db46703.dump` first.

| Check | Result | File |
|---|---|---|
| Smoke against https://atode.nakamadevs.com, with the new M10-AC17 check (`/` answers with the exact web app CSP) | passed | `smoke-output.txt` |
| Deployed E2E (`mise run e2e:deployed`, M3, M5, M6, M11 against production) | 19 passed, 3 skipped (M8 and M10 sign-in need the local stub GitHub) | `e2e-deployed-output.txt` |
| `ssh exe.dev share show atode-hdd`: only port 8080 is public | passed | `share-show-output.txt` |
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
