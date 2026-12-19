## Evidence

**Draft.** The rows that say "pending" wait for the deploy of server 0.16.0.

Web app 0.7.0 adds the page `/delete-account` with the backup of all data
(#105, #106), the Sessions page (#109), the search and the filters of all
links (#99), and the full link list (#108). It needs server 0.16.0.

The web app ships inside the server image, so the deploy of server 0.16.0
puts it in production.

| Check | Result | File |
|---|---|---|
| Local E2E in Chrome of the pages that changed: #99, #105, #106, #108, #109 | 12 passed | `e2e-output.txt` |
| `mise run verify` | passed before the push | none |
| Production: `/delete-account` opens, and the session, export, and deletion calls work in the synthetic E2E account | pending | `evidence/server-v0.16.0/account-deployed-output.txt` |
| Production: `mise run smoke` and `mise run e2e:deployed` | pending | `evidence/server-v0.16.0/` |

Earlier local evidence: `evidence/gh99-web-search-2026-12-15/`,
`evidence/gh105-account-deletion-2026-12-19/`, and
`evidence/gh108-large-lists-2026-12-19/`.

Not checked: the web app in a browser against production with a real GitHub
account or a real passkey, except the delete view that `e2e:deployed` opens
with a synthetic session.
