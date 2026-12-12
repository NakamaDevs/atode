## Evidence

This release adds development errors for `sentry local`
([#36](https://github.com/NakamaDevs/atode/issues/36)). In the
development run mode with `ATODE_SENTRY_LOCAL=1`, the server posts each
exception as a Sentry envelope to `http://127.0.0.1:8969`. Production does
not change: the run mode is `production`, the server sends nothing, and
the web app CSP keeps `connect-src 'self'`. The spec is
`docs/specs/gh-36-sentry-local.md`, and the guide is
`docs/local-debugging.md`.

**Email recovery is included but turned off.** This version also holds
the code of [#55](https://github.com/NakamaDevs/atode/issues/55), account
recovery by an email link. The `Added` lines for #55 above describe that
code. It stays off until the owner validates it: the server has no
`shared/email.env`, so each email call answers 503. A later version turns
it on after that validation.

| Check | Result | File |
|---|---|---|
| `mise run deploy` of `8b74d81`: image `0.10.0-8b74d8137236` on `https://atode.nakamadevs.com`, GitHub deployment 8491317028 | deployed | `deploy-output.txt` |
| `mise run smoke` against the deployed server, including "recovery email is off" (503) | passed | `smoke-output.txt` |
| `mise run e2e:deployed` (commit `8b74d81`) | 20 passed, 19 skipped | `e2e-deployed-output.txt` |
| Local E2E (`mise run e2e`) | 67 passed, 2 skipped | `e2e-output.txt` |
| `mise run acceptance:sentry-local` (GH36-AC4 to AC6): a real `sentry local` 4.0.0 got one forced error each from the development server, the web app, the extension worker, and the popup | 4 passed | `sentry-local-check.txt` |
| Production CSP after the deploy (GH36-AC10): `connect-src 'self'` | checked with `curl` | — |

The no-egress check of the CLI (GH36-AC1) is in the
[chrome-extension-v0.9.0](https://github.com/NakamaDevs/atode/releases/tag/chrome-extension-v0.9.0)
release.

Known limits:

- The server reports at most 100 errors in one run, and each post has a
  2-second limit. Refused sign-ins (401, 403) are not reported. Other
  client errors, such as a 400 for a bad list limit, are.
- The envelope writer removes tokens, cookies, authorization values, URL
  queries and fragments, URL credentials, and recovery codes. It cannot
  know every secret form. It runs in development only.

Not checked:

- The #55 email recovery in production. It is off. Its validation is the
  owner's step on #55.
