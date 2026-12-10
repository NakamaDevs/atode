## Evidence

This release holds two changes.

- #43: a GitHub sign-in callback that fails before the code exchange now
  logs why, as one `WARNING` line: `no state cookie`, `state mismatch`,
  `GitHub sent error <code>`, or `no code or state in the callback`. The
  line holds no code, state, or cookie value. The web app part of #43 ships
  in this image too. See `evidence/web-v0.1.1/`.
- #35: development traces for the Aspire dashboard (869679e, e81a9da). The
  server traces only in run mode `development`, with
  `OTEL_EXPORTER_OTLP_ENDPOINT` on localhost and
  `OTEL_EXPORTER_OTLP_PROTOCOL=http/json`. In every other case it adds no
  middleware and makes no outbound connection. It has no new dependency.
  The #35 change adds a feature, so this is a minor version.

Deployed on 2026-12-10 at about 02:13 UTC: `0.7.0-10603fb81334` (GitHub
deployment 8428919093, `environment_url` https://atode.nakamadevs.com). The
deploy wrote the `before-0.7.0-10603fb81334.dump` database backup first.
See `deploy-output.txt`. A first deploy try at f540201 stopped before the
upload, because the SSH agent could not sign. It changed nothing on the VM.

| Check | Result | File |
|---|---|---|
| Smoke against production (`mise run smoke`) | passed, 10 checks | `smoke-output.txt` |
| Deployed E2E against production (`mise run e2e:deployed`, commit 10603fb) | 19 passed, 7 skipped (they need the local stub GitHub, the local test proxy, or a local server) | `e2e-deployed-output.txt` |
| Local E2E (`mise run e2e`, commit 10603fb) with the stub GitHub, including GH43-AC3 and AC4 | 32 passed | `e2e-output.txt` |
| GH43-AC1 in production: a callback with no state cookie redirects to `/?signin=failed` and logs `WARNING GitHub sign-in failed: no state cookie`, with no value from the request | passed | `gh43-log-check.txt` |
| #35 in production: the server container has no `OTEL_` variable, so it does not trace | passed (0 variables) | `gh43-log-check.txt` |
| `ssh exe.dev share show atode-hdd`: port 8080 is the one public port | passed | `share-show-output.txt` |

The server sign-in integration tests (GH43-AC1, GH43-AC2, and the error
cases) and the full `mise run verify` ran before the push of e48193a and
f540201. The version bump 10603fb changed only `pubspec.yaml`.

Known limits:

- GH43-AC3 and AC4 (the page drops the `signin` query) need a real sign-in,
  so only the local E2E with the stub GitHub proves them. The deployed E2E
  skips the stub GitHub checks.
- The log line for `state mismatch` and `GitHub sent error` is proved by
  the integration tests only, not in production.
