## Evidence

This release fixes #43 in the web app. The page reads the `signin` query
once (`failed` or `not-invited`), shows its notice, and then removes the
query from the address with `history.replaceState`. A reload, a bookmark,
or a tab that the browser restores no longer shows an old sign-in result.
Other query parameters and the hash stay.

The web app ships inside the server image `0.7.0-10603fb81334`. See
`evidence/server-v0.7.0/` for the deploy, smoke, the deployed E2E, the
production log line, and `share show`.

| Check | Result | File |
|---|---|---|
| Unit tests of `withoutSignIn` (GH43-AC3) | 3 passed, 22 web tests in all, in `mise run verify` | (in `mise run verify`) |
| Local E2E (`mise run e2e`, commit 10603fb) with the stub GitHub. GH43-AC3 and AC4: signed in, a stale callback lands on `/` with no notice; signed out, it lands on `/` with "Sign-in with GitHub failed. Try again." | passed (32 passed in all) | `e2e-output.txt` |
| The same test fails without the fix (on the address check) | checked by hand before the fix | (text only) |

Known limit: the deployed E2E cannot sign in with real GitHub, so it does
not cover this change. No screenshot, because the change shows only in the
address bar.
