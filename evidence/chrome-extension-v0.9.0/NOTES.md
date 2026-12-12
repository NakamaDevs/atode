## Evidence

This release adds a development build that sends uncaught errors to
`sentry local`, the local error view of Sentry CLI 4.0.0
([#36](https://github.com/NakamaDevs/atode/issues/36)). The release build
in this zip does not change: it has no reporter, and the build check fails
when one is in it. The spec is `docs/specs/gh-36-sentry-local.md`, and the
guide is `docs/local-debugging.md`.

`mise run extension:build:dev` writes `build/extension-dev/`. Load that
folder unpacked. It posts each uncaught error of the service worker, the
popup, and the options page to `http://127.0.0.1:8969`, with no new
permission. The post is `no-cors` and `text/plain`, and it goes to loopback
only. A post that fails is dropped.

| Check | Result | File |
|---|---|---|
| The release zip holds no reporter: no `api/0/envelope` and no `atode@127.0.0.1` in any file (GH36-AC7) | 0 files | (checked on `atode-chrome-extension-0.9.0.zip`) |
| `mise run acceptance:sentry-local` (GH36-AC4 to AC6): a real `sentry local` 4.0.0, a development server, the dev web app, and the dev extension in headless Chrome. One forced error in the server, the web app, the extension worker, and the popup each arrived | 4 passed | `sentry-local-check.txt` |
| `mise run sentry-local:egress` (GH36-AC1): the linux-x64 CLI in a container with no network. With the CLI defaults (90 s) it looked up `o1.ingest.us.sentry.io`, `api.github.com`, and `release-registry.services.sentry.io`. With `SENTRY_CLI_NO_TELEMETRY=1`, `DO_NOT_TRACK=1`, and `SENTRY_CLI_NO_UPDATE_CHECK=1` (360 s) it looked up nothing, connected nowhere, and still printed the test event | PASS | `sentry-local-egress.txt` |
| Local E2E (`mise run e2e`) | 67 passed, 2 skipped | `e2e-output.txt` |

The unit and browser tests of `atode_core` (the envelope writer, the
scrubber, and the browser hook) and the extension tests passed in
`mise run verify`.

Known limits:

- The events show in the terminal of `mise run sentry-local` only. The
  owner chose that on 2026-12-11. The hosted viewer at `local.sentry.dev`
  loads analytics from a third party, so the task hides its link.
- Without the three opt-out variables, the CLI itself sends its usage data
  to Sentry and checks for updates. `mise run sentry-local` always sets
  them. A person who runs `sentry local serve` by hand does not get them.
- The dev build has the port compiled in. Another port needs a new build
  with `ATODE_SENTRY_LOCAL_PORT`.
- The checks forced errors through DevTools. A throw from a DevTools
  evaluation shows as "Script error." in Chrome, so the check dispatches the
  error event that a script of the extension raises.
- Stack frames from Firefox and from `eval` code do not parse. The dev
  builds are for Chrome.
- `scripts/test_gitleaks_rule.py` failed once at random during this work.
  It is not part of this change:
  [#56](https://github.com/NakamaDevs/atode/issues/56).

Not checked:

- A dev build that is loaded by hand in the Chrome profile of the owner.
  The checks used headless Chrome with a new profile.
- The options page. The check covers the worker and the popup. The options
  page uses the same hook.
