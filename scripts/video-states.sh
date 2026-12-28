#!/bin/sh
# Capture the real states of the extension and the web app for the product
# video (GH-170), into the folder ATODE_VIDEO_OUT.
#
# Builds the release ZIP files and the web app, and starts the local Postgres.
# Then e2e/capture/video_states_test.dart loads the exact Store ZIP in
# headless Chrome, against a local server with a new database and synthetic
# data. It never uses a deployed server. Runs on demand, not in verify.
#
# ATODE_VIDEO_BUILT=1 uses the ZIP files and the web app of build/ with no
# new build.
set -eu
if [ -n "${ATODE_E2E_SERVER_URL:-}" ]; then
  echo "video-states.sh: ATODE_E2E_SERVER_URL is set. The capture never uses a deployed server. Unset it." >&2
  exit 2
fi
if [ -z "${ATODE_VIDEO_OUT:-}" ]; then
  echo "video-states.sh: set ATODE_VIDEO_OUT to a folder outside the repository." >&2
  exit 2
fi
cd "$(git rev-parse --show-toplevel)"
if [ "${ATODE_VIDEO_BUILT:-}" != 1 ]; then
  mise run extension:release
  mise run web:build
fi
mise run server:db:up
cd e2e
dart test capture/video_states_test.dart --reporter expanded --concurrency=1
echo "Wrote the states of the video to $ATODE_VIDEO_OUT."
