## Evidence

Web app 0.5.0 carries the archive delete of #69 and the "Backups" section of #71.

| Check | Result |
|---|---|
| `dart test scenarios/gh69_archive_delete_test.dart scenarios/m10_web_app_test.dart` on `fc7aaaa2`, local server | 3 passed: M10-AC18 (sign in, list, add, rotate, revoke, sign out) and GH69-AC15 (the web app and the CLI delete archived links, and the other client drops them; 1,003 tombstones, rows kept). See `e2e-output.txt`. |
| `mise run verify` | Passed in the pre-push hook of this commit, and again in the release run. |
| Release started with `mise run release:dispatch web 0.5.0` (#78) | The run URL is in the release notes and on #78. |

Deployment: the web app ships inside the server image, so this release changes nothing in production by itself. Production runs server image `0.13.0-ddb3d5ce1f2f`. Its web app already has the #69 archive delete. It does not have the #71 "Backups" section or the server endpoints that the section reads. Both reach production with the next server deploy.

Not checked: the web app against production. The deployed E2E skips the web scenarios, because it cannot sign in through GitHub. This release has no E2E check of the #71 "Backups" section; only its unit tests ran, in `verify`.
