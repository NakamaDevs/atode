#!/bin/sh
# Build the extension and run the local E2E checks in e2e/scenarios.
# Writes the output to build/evidence/e2e-output.txt for the release.
set -eu
cd "$(git rev-parse --show-toplevel)"
mkdir -p build/evidence
out=build/evidence/e2e-output.txt
mise run extension:build
set +e
(cd e2e && dart test scenarios --reporter expanded --concurrency=1) >"$out" 2>&1
status=$?
set -e
cat "$out"
exit "$status"
