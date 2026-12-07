# Atode E2E

Local end-to-end checks. They run with `mise run e2e`, never in `verify` or
CI. The checks live in `scenarios/`, not `test/`, so the workspace test runner
skips them.

`mise run e2e` builds the extension, installs it in the local Google Chrome
with `puppeteer` 3.29.0, and writes the output to `build/evidence/`. Set
`CHROME_EXECUTABLE` to use another Chrome.
