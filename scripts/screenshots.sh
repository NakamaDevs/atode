#!/bin/sh
# Make the screenshot gallery in docs/screenshots/ again (GH-46, GH-66).
#
# Builds the extension, the web app, and the admin site, and starts the
# local Postgres. Then it runs the two widget tests of e2e/capture/flutter,
# which draw the desktop app and the mobile app with no window and no
# device, and e2e/capture/screenshots_test.dart, which opens the browser
# surfaces in headless Chrome and writes the gallery. The capture uses a
# local server with a new database and synthetic data. It never uses a
# deployed server, so it stops when ATODE_E2E_SERVER_URL is set. Runs on
# demand, not in verify.
#
# The checkout must have no local change (GH66-AC7): the gallery page names
# the commit, and that commit must be the one that made the images.
# ATODE_SCREENSHOTS_DIRTY=1 allows a local change for a trial run. Then the
# page says so, and its images must not be committed.
set -eu
if [ -n "${ATODE_E2E_SERVER_URL:-}" ]; then
  echo "screenshots.sh: ATODE_E2E_SERVER_URL is set. The capture never uses a deployed server. Unset it." >&2
  exit 2
fi
cd "$(git rev-parse --show-toplevel)"
root=$PWD
commit=$(git rev-parse --short HEAD)
# Untracked files count too: a new source file changes what the images show.
if [ -n "$(git status --porcelain)" ]; then
  if [ "${ATODE_SCREENSHOTS_DIRTY:-}" != 1 ]; then
    echo "screenshots.sh: the checkout has local changes. Commit them first, so that the gallery names the commit of its images." >&2
    exit 3
  fi
  commit="$commit (with local changes)"
fi
mise run extension:build
mise run web:build
mise run web:demo
mise run admin:build
mise run server:db:up

# The Flutter apps. Each test runs in the folder of its app, with the
# Flutter pin and the packages of that app, and it changes no file there.
export FLUTTER_SUPPRESS_ANALYTICS=true
flutter_shots=$(mktemp -d)
trap 'rm -rf "$flutter_shots"' EXIT
flutter_version=
for app in desktop mobile; do
  (
    cd "$root/apps/$app"
    mise install --quiet http:flutter
    export MISE_EXEC_AUTO_INSTALL=false
    mise exec -- flutter --disable-analytics >/dev/null
    mise exec -- flutter pub get --enforce-lockfile --suppress-analytics
    # `flutter test` does not see that a file left an asset folder.
    rm -rf build/unit_test_assets
    ATODE_GALLERY_OUT=$flutter_shots mise exec -- flutter test --suppress-analytics \
      "../../e2e/capture/flutter/${app}_gallery_test.dart"
  )
  flutter_version=$(cd "$root/apps/$app" && mise exec -- flutter --version --machine --suppress-analytics |
    sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p')
done

cd e2e
ATODE_SCREENSHOTS_COMMIT=$commit ATODE_FLUTTER_SHOTS=$flutter_shots ATODE_FLUTTER_VERSION=$flutter_version \
  dart test capture/screenshots_test.dart --reporter expanded --concurrency=1
echo "Wrote the gallery. Read each image in docs/screenshots/ before you commit it."
