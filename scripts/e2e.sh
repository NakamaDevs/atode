#!/bin/sh
# Build the extension, start the local Postgres (the M5 sync checks run a
# real Serverpod server against it), and run the local E2E checks in e2e/scenarios.
# Writes the output, with a header that names the commit, the tools, and the
# Chrome build, to build/evidence/e2e-output.txt for the release, or to
# ATODE_E2E_OUTPUT. With ATODE_E2E_SERVER_URL set, the M5 checks run against
# that deployed server (scripts/e2e-deployed.sh sets it).
set -eu
cd "$(git rev-parse --show-toplevel)"
mkdir -p build/evidence
out=${ATODE_E2E_OUTPUT:-build/evidence/e2e-output.txt}
chrome=${CHROME_EXECUTABLE:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
mise run extension:build
mise run server:db:up
{
  echo "Atode E2E run"
  echo "date:   $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit: $(git rev-parse HEAD)$(git diff --quiet HEAD || echo ' (with local changes)')"
  echo "dart:   $(dart --version 2>&1)"
  echo "chrome: $("$chrome" --version 2>&1)"
  echo "server: ${ATODE_E2E_SERVER_URL:-local (packages/atode_server)}"
  echo
} >"$out"
set +e
(cd e2e && dart test scenarios --reporter expanded --concurrency=1) >>"$out" 2>&1
status=$?
set -e
cat "$out"
exit "$status"
