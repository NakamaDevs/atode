## Evidence

The popup only archives
([#69](https://github.com/NakamaDevs/atode/issues/69), spec
`docs/specs/gh-69-archive-delete.md`). It has no Delete button. The
worker refuses to delete a link that is not archived. Delete archived
links in the web app, the desktop app, the mobile app, or with
`atode delete`. The extension drops them at its next sync.

This release also carries the client changes of #21, #63 (Serverpod
client 4.2.0), and #41 (the local copy keeps `customAttributes`). The
deployed check below ran them against the production server.

| Check | Result | File |
|---|---|---|
| GH69-AC13: the worker refuses a delete of a live link, and the popup has no Delete (`worker_commands_test`, `popup_controller_test`) | passed in `mise run verify` | — |
| The new tests failed before the code | failed first (commit with `--no-verify`, then the change) | — |
| Local E2E (`mise run e2e`) on `b3326425` | 68 passed, 2 skipped | `e2e-output.txt` |
| Deployed E2E (`mise run e2e:deployed`) against server image `0.13.0-ddb3d5ce1f2f`, which contains #69 | 20 passed, 20 skipped | `e2e-deployed-output.txt` |

The M3, M11, and GH-40 checks now archive a link in the popup and then
delete it through a worker message, because the popup has no Delete.

The deployed E2E makes a synthetic test account
(`00000000-0000-4000-8000-000000006101`) and removes it at the end with
SQL `DELETE` on the production database. The coordinator allowed this
exception on 2026-12-14: it touches only that test account, never the
links of a person.

Not checked: the scenarios that skip against a deployed server (the CLI,
the MCP server, and the GH-69 web check, which needs the local stub
GitHub). No new popup screenshots: the only change in the popup is that
the Delete button is gone.
