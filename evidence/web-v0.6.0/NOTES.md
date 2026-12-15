## Evidence

Web app 0.6.0 pages the archive view with a keyset cursor (#69 review fix):
it reads 500 archived links at a time, newest archive first, and a "Show
more" button reads the next page. It needs server 0.15.0, which has
`account.archivedPage`.

| Check | Result |
|---|---|
| `dart test scenarios/gh69_archive_delete_test.dart scenarios/m10_web_app_test.dart` on `437bfaef`, local server | 3 passed: GH69-AC15 (the web app shows 500 archived links, "Show more" reads 1,000 and then 1,001; the web app and the CLI delete archived links, and the other client drops them; 1,003 tombstones, rows kept), M10-AC18, and GH43-AC3 and AC4. See `e2e-output.txt` and `gh69-archive-view.png`. |
| `mise run verify` | Passed in the pre-push hook, and again in the release run. |
| Release started with `mise run release:dispatch web 0.6.0` | The run URL is in the release notes. |

Deployment: the web app ships inside the server image. Production runs
`437bfaef` since the #77 deploy, so its web app already has the paged
archive view and the server already has `account.archivedPage`.

Not checked: the web app against production. The deployed E2E skips the
web scenarios, because it cannot sign in through GitHub.
