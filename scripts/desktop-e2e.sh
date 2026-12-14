#!/bin/sh
# GH30-AC15 on macOS: build the desktop app, start the local Postgres, and
# run e2e/scenarios/gh30_desktop_test.dart, which drives the app with
# `flutter test integration_test -d macos` against a local server and then
# checks the bundled `atode mcp serve`. Local only: it needs an Apple
# Silicon Mac, Docker (OrbStack), and the Flutter pin.
#
# Writes the output to build/evidence/desktop-e2e-output.txt and the
# screenshots to build/evidence/desktop/.
set -eu
cd "$(git rev-parse --show-toplevel)"
mkdir -p build/evidence
out=build/evidence/desktop-e2e-output.txt
scripts/desktop-build.sh macos
mise run server:db:up
{
  echo "Atode desktop E2E run (GH30-AC15)"
  echo "date:    $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit:  $(git rev-parse HEAD)$(git diff --quiet HEAD || echo ' (with local changes)')"
  echo "macOS:   $(sw_vers -productVersion) $(uname -m)"
  echo "flutter: $(cd apps/desktop && FLUTTER_SUPPRESS_ANALYTICS=true mise exec -- flutter --version --suppress-analytics 2>/dev/null | head -n 1)"
  echo "server:  local (packages/atode_server)"
} >"$out"
# GH59-AC1: the built app has the owner's app ID.
app_id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' \
  apps/desktop/build/macos/Build/Products/Release/Atode.app/Contents/Info.plist)
echo "app ID:  $app_id" >>"$out"
if [ "$app_id" != com.nakamadevs.atode.desktop ]; then
  echo "desktop-e2e.sh: the app ID is $app_id, not com.nakamadevs.atode.desktop." >>"$out"
  cat "$out"
  exit 1
fi
echo >>"$out"
status_file=$(mktemp)
trap 'rm -f "$status_file"' EXIT
set +e
{
  (cd e2e && ATODE_E2E_DESKTOP=1 dart test scenarios/gh30_desktop_test.dart --reporter expanded) 2>&1
  echo $? >"$status_file"
} | sh scripts/redact.sh >>"$out"
status=$(cat "$status_file")
set -e
cat "$out"
exit "$status"
