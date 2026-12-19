## Evidence

Production serves this version since 2026-12-19, 13:25 UTC.

The deployed build is `0.16.0-b7c52b546956`. The tag is on a later commit,
because the release workflow runs only on the newest `main`. Between the two,
no source file of the server, the web app, the admin app, or their shared
packages changed. The changes are changelog lines, a guard in the build
scripts, the smoke check, the docs, the CLI, and the Chrome extension.

Web app 0.7.0 adds the page `/delete-account` with the backup of all data
(#105, #106), the Sessions page (#109), the search and the filters of all
links (#99), and the full link list (#108). It needs server 0.16.0.

The web app ships inside the server image, so the deploy of server 0.16.0
put it in production.

| Check | Result | File |
|---|---|---|
| Local E2E in Chrome of the pages that changed: #99, #105, #106, #108, #109 | 12 passed | `e2e-output.txt` |
| `mise run verify` | passed before the push | none |
| Production: `/delete-account` opens, and the session, export, and deletion calls work in the synthetic E2E account | 21 checks passed | `evidence/server-v0.16.0/account-deployed-output.txt` |
| Production: `mise run e2e:deployed` | 26 tests passed and 48 were skipped | `evidence/server-v0.16.0/` |
| Production: `mise run smoke` | passed in the second run. The first run failed because of a fault in the check; the notes of server 0.16.0 tell why | `evidence/server-v0.16.0/` |

Earlier local evidence: `evidence/gh99-web-search-2026-12-15/`,
`evidence/gh105-account-deletion-2026-12-19/`, and
`evidence/gh108-large-lists-2026-12-19/`.

Not checked: the web app in a browser against production with a real GitHub
account or a real passkey, except the delete view that `e2e:deployed` opens
with a synthetic session.
