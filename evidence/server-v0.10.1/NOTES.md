## Evidence

This release ships the first admin app
([admin-v0.1.0](https://github.com/NakamaDevs/atode/releases/tag/admin-v0.1.0),
[#13](https://github.com/NakamaDevs/atode/issues/13)) on the admin port
8090, and the loopback rule for a stub GitHub
([#48](https://github.com/NakamaDevs/atode/issues/48)). The server reads
the "Atode Admin" OAuth App from `shared/github-admin-oauth.env` and the
admin list from `ATODE_ADMIN_GITHUB_IDS` in `shared/access.env`. The owner
wrote both on 2026-12-14.

| Check | Result | File |
|---|---|---|
| `mise run deploy` of `032a474`: image `0.10.1-032a474ed283` on `https://atode.nakamadevs.com`, GitHub deployment 8529892301 | deployed | `deploy-output.txt` |
| `mise run smoke`, including `share show marks only port 8080 public` and `the admin port asks for the exe.dev login (401)` | passed | `smoke-output.txt` |
| `mise run e2e:deployed`, first run after the deploy | 19 passed, 1 failed, 19 skipped | `e2e-deployed-run1-output.txt` |
| `mise run e2e:deployed`, second run | 20 passed, 19 skipped | `e2e-deployed-output.txt` |
| Local E2E (`mise run e2e`) | 67 passed, 2 skipped | admin-v0.1.0 `e2e-output.txt` |
| #48: `mise run dev:check`, including GH48-AC14 (403 on both ports through a non-loopback address) | passed (57 checks), on 2026-12-13 | — |

The first deployed E2E run failed one test, M5-AC9 (1): the client got
`HTTP connection timed out after 0:00:20` from `atode.nakamadevs.com:443`.
The run started a few seconds after the server container restarted. The
second run passed every test without a change. The deployed E2E of the
same code before the version bump (`0.10.0-dc0c6a76f61a`) also passed.

The #48 change does not change production: production has no stub GitHub,
so the loopback rule is off. The #48 issue comment records the `dev:check`
result. Its output file is not in this folder.

Not checked:

- The cause of the one timeout. It did not come back in the second run.
