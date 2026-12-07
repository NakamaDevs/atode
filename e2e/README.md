# Atode E2E

Local end-to-end checks. They run with `mise run e2e`, never in `verify` or
CI. The checks live in `scenarios/`, not `test/`, so the workspace test runner
skips them.

`mise run e2e` builds the extension, installs it in the local Google Chrome
with `puppeteer` 3.29.0, and writes the output to `build/evidence/`. Set
`CHROME_EXECUTABLE` to use another Chrome.

The M5 sync checks also need Docker (OrbStack on macOS). `mise run e2e` runs
`mise run server:db:up` first. Then `lib/atode_server_harness.dart` starts the
real Serverpod server (`packages/atode_server`, development run mode) on a
free port, against a fresh `atode_e2e` database and with a random token. It
drops the database at the end.
