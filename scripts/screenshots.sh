#!/bin/sh
# Make the screenshot gallery in docs/screenshots/ again (GH-46).
#
# Builds the extension and the web app, starts the local Postgres, and runs
# e2e/capture/screenshots_test.dart. The capture uses a local server with a
# new database and synthetic data. It never uses a deployed server, so it
# stops when ATODE_E2E_SERVER_URL is set. Runs on demand, not in verify.
set -eu
if [ -n "${ATODE_E2E_SERVER_URL:-}" ]; then
  echo "screenshots.sh: ATODE_E2E_SERVER_URL is set. The capture never uses a deployed server. Unset it." >&2
  exit 2
fi
cd "$(git rev-parse --show-toplevel)"
mise run extension:build
mise run web:build
mise run admin:build
mise run server:db:up
commit=$(git rev-parse --short HEAD)
# Untracked files count too: a new source file changes what the images show.
if [ -n "$(git status --porcelain)" ]; then
  commit="$commit (with local changes)"
fi
cd e2e
ATODE_SCREENSHOTS_COMMIT=$commit dart test capture/screenshots_test.dart --reporter expanded --concurrency=1
echo "Wrote the gallery. Read each image in docs/screenshots/ before you commit it."
