#!/bin/sh
# Build the extension and the web app, start the local Postgres (the M5 sync
# checks run a real Serverpod server against it), and run the local E2E
# checks in e2e/scenarios.
# Writes the output, with a header that names the commit, the tools, and the
# Chrome build, to build/evidence/e2e-output.txt for the release, or to
# ATODE_E2E_OUTPUT. With ATODE_E2E_SERVER_URL set, the M5 checks run against
# that deployed server (scripts/e2e-deployed.sh sets it).
set -eu
cd "$(git rev-parse --show-toplevel)"
mkdir -p build/evidence
out=${ATODE_E2E_OUTPUT:-build/evidence/e2e-output.txt}
chrome=${CHROME_EXECUTABLE:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
# extension:release builds the extension, the GitHub ZIP, and the Store ZIP
# with its SHA256SUMS: GH84-AC10 loads the exact Store ZIP.
mise run extension:release
mise run web:build
mise run web:demo
mise run admin:build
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
# A deployed run knows the real token (ATODE_E2E_TOKEN) and a web session
# value (ATODE_E2E_WEB_SESSION, GH69-AC16). A failed check could print
# them, so the output passes through scripts/redact.sh before it is
# written or shown. A pipe loses the exit status in POSIX sh, so the status
# goes through a file.
status_file=$(mktemp)
trap 'rm -f "$status_file"' EXIT
set +e
{
  (cd e2e && dart test scenarios --reporter expanded --concurrency=1) 2>&1
  echo $? >"$status_file"
} | ATODE_REDACT=${ATODE_E2E_TOKEN:-} sh scripts/redact.sh \
  | ATODE_REDACT=${ATODE_E2E_WEB_SESSION:-} sh scripts/redact.sh >>"$out"
status=$(cat "$status_file")
set -e
cat "$out"
exit "$status"
