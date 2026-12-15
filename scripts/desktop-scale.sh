#!/bin/sh
# GH-77 on macOS: start the local Postgres and run
# e2e/scenarios/gh77_desktop_scale_test.dart, which seeds a local server
# with 150,000 links and drives the desktop app window on it with
# `flutter test integration_test -d macos`. A measurement, local only: it
# needs an Apple Silicon Mac, Docker (OrbStack), and the Flutter pin.
#
# Writes the output to build/evidence/desktop-scale-output.txt.
set -eu
cd "$(git rev-parse --show-toplevel)"
mkdir -p build/evidence
out=build/evidence/desktop-scale-output.txt
mise run server:db:up
{
  echo "Atode desktop scale run (GH-77)"
  echo "date:    $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit:  $(git rev-parse HEAD)$(git diff --quiet HEAD || echo ' (with local changes)')"
  echo "macOS:   $(sw_vers -productVersion) $(uname -m)"
  echo "flutter: $(cd apps/desktop && FLUTTER_SUPPRESS_ANALYTICS=true mise exec -- flutter --version --suppress-analytics 2>/dev/null | head -n 1)"
  echo "server:  local (packages/atode_server), 150,000 synthetic links"
  echo "build:   debug (flutter test integration_test -d macos)"
  echo
} >"$out"
status_file=$(mktemp)
trap 'rm -f "$status_file"' EXIT
set +e
{
  (cd e2e && ATODE_E2E_DESKTOP_SCALE=1 dart test scenarios/gh77_desktop_scale_test.dart --reporter expanded) 2>&1
  echo $? >"$status_file"
} | sh scripts/redact.sh >>"$out"
status=$(cat "$status_file")
set -e
cat "$out"
exit "$status"
