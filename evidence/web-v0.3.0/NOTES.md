## Evidence

This release adds a development build for `sentry local`
([#36](https://github.com/NakamaDevs/atode/issues/36)).
`mise run web:build:dev` (`scripts/web-build.sh --dev`) writes
`build/web-dev/`, which reports uncaught errors to `http://127.0.0.1:8969`.
The release build does not change. The build fails if it holds the
reporter. It ships in the server image `0.10.0-8b74d8137236`. See
`evidence/server-v0.10.0/`.

**Email recovery is included but turned off.** This version also holds
the pages of [#55](https://github.com/NakamaDevs/atode/issues/55):
"Recovery email" on the account page, "Or get a link by email" on
`/recover`, `/verify-email`, and `/recover-email`. The `Added` lines for
#55 above describe them. The server keeps email off until the owner
validates it, so these pages get an "off" answer (503). A later version
turns it on after that validation.

| Check | Result | File |
|---|---|---|
| The deployed `main.dart.js` holds no reporter: no `api/0/envelope` and no `atode@127.0.0.1` (GH36-AC7) | 0 matches | checked with `curl` |
| A release build made with `ATODE_SENTRY_LOCAL=1` in the shell holds no reporter. Only `--dev` makes a dev build | 0 matches | — |
| `mise run acceptance:sentry-local`: the dev web app, under the development CSP, sent a forced error to a real `sentry local` | passed | `sentry-local-check.txt` |
| Local E2E (`mise run e2e`) | 67 passed, 2 skipped | `e2e-output.txt` |

Known limits:

- The dev build has the port compiled in. Another port needs a new build
  with `ATODE_SENTRY_LOCAL_PORT`.
- Stack frames from Firefox and from `eval` code do not parse.

Not checked:

- The #55 pages with email on. It is off. Its validation is the owner's
  step on #55.
