## Evidence

The first release of the Atode web app (`apps/web`, Jaspr, M10, #12). It
ships inside the server image of `server-v0.5.0`. See
`evidence/server-v0.5.0/` for the deploy, smoke, and `share show`.

| Check | Result | File |
|---|---|---|
| Local E2E (`mise run e2e`, commit e7de5db) with the stub GitHub: M10-AC18 signs in, sees links, adds a device and copies its token once, rotates, revokes, and signs out | passed (22 passed in all) | `e2e-output.txt` |
| Screenshots of that run, every token blurred | looked at | `m10-sign-in.png`, `m10-signed-in.png`, `m10-token-panel.png` |
| Production page signed out, in a fresh headless Chrome profile, https://atode.nakamadevs.com/ | renders under the CSP | `production-sign-in.png` |
| Deployed E2E against production (`0.5.0-558f2b2384f3`) | 19 passed, 4 skipped (M8 and M10 sign-in need the local stub GitHub; GH40-AC19 needs a local server) | `e2e-deployed-output.txt` |
| M10-AC19: the owner signs in with real GitHub on https://atode-hdd.exe.xyz/ | passed, checked by the owner on 2026-12-09 at about 16:43 UTC. No screenshot, because the repository is public. | (text only) |

The screenshots show synthetic E2E data (`atode-e2e-owner`,
`M10 saved page`), not the owner's links.

Known limits:

- The address can keep `?signin=failed` after a stale callback, also when
  the user is signed in. The page shows no error then. #43 removes the
  query and logs the reason on the server.
- Sign-in works only on `https://atode-hdd.exe.xyz` until the GH-31 OAuth
  App change.
- The page shows the newest 500 links, and it cannot change them (M10-AC6).
