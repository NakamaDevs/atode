#!/bin/sh
# Make the Chrome Web Store images in apps/chrome_extension/store/images/
# again (GH84-AC6): five screenshots and two promo tiles.
#
# Builds the release ZIP files and starts the local Postgres. Then
# e2e/capture/store_images_test.dart loads the exact Store ZIP in headless
# Chrome, against a local server with a new database and synthetic data. It
# never uses a deployed server, and it uploads nothing. Runs on demand, not
# in verify.
#
# ATODE_STORE_IMAGES_OUT writes to another folder, for a trial run.
# ATODE_STORE_IMAGES_BUILT=1 uses the ZIP files of build/ with no new build.
set -eu
if [ -n "${ATODE_E2E_SERVER_URL:-}" ]; then
  echo "store-images.sh: ATODE_E2E_SERVER_URL is set. The capture never uses a deployed server. Unset it." >&2
  exit 2
fi
cd "$(git rev-parse --show-toplevel)"
if [ "${ATODE_STORE_IMAGES_BUILT:-}" != 1 ]; then
  mise run extension:release
fi
mise run server:db:up
cd e2e
dart test capture/store_images_test.dart --reporter expanded --concurrency=1
echo "Wrote the Store images. Look at each image before you commit it."
