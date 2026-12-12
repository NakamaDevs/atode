#!/bin/sh
# Build the Atode web app (M10-AC15).
#
# Compiles apps/web/web/main.dart with dart2js (-O2, no source map) and
# copies index.html and styles.css next to it. Writes to build/web/, or to
# the directory in ATODE_WEB_OUT (scripts/server-image.sh sets it). The
# result holds no .dart file, no source map, and no dart2js .deps file.
#
# With ATODE_SENTRY_LOCAL=1 it is a development build that reports errors
# to `sentry local` on 127.0.0.1 (GH36-AC5): it passes the defines
# ATODE_SENTRY_LOCAL and ATODE_SENTRY_LOCAL_PORT (default 8969), and writes
# to build/web-dev/ by default. A release build must not hold the reporter,
# so it fails when main.dart.js names the envelope route (GH36-AC7).
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/web/web
if [ "${ATODE_SENTRY_LOCAL:-}" = 1 ]; then
  port=${ATODE_SENTRY_LOCAL_PORT:-8969}
  case $port in
    '' | *[!0-9]*)
      echo "web-build.sh: ATODE_SENTRY_LOCAL_PORT must be a number, not \"$port\"." >&2
      exit 1
      ;;
  esac
  if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
    echo "web-build.sh: ATODE_SENTRY_LOCAL_PORT must be from 1 to 65535, not $port." >&2
    exit 1
  fi
  out=${ATODE_WEB_OUT:-build/web-dev}
  set -- -DATODE_SENTRY_LOCAL=true "-DATODE_SENTRY_LOCAL_PORT=$port"
else
  out=${ATODE_WEB_OUT:-build/web}
  set --
fi
rm -rf "$out"
mkdir -p "$out"
dart compile js -O2 --no-source-maps "$@" --output "$out/main.dart.js" "$app/main.dart"
cp "$app/index.html" "$app/styles.css" "$out/"
rm -f "$out/main.dart.js.deps" "$out/main.dart.js.map"
for needed in index.html main.dart.js styles.css; do
  if [ ! -s "$out/$needed" ]; then
    echo "web-build.sh: $out/$needed is missing or empty." >&2
    exit 1
  fi
done
if [ "${ATODE_SENTRY_LOCAL:-}" != 1 ] &&
  grep -q -e 'api/0/envelope' -e 'atode@127\.0\.0\.1' "$out/main.dart.js"; then
  echo "web-build.sh: the release build holds the sentry local reporter (GH36-AC7)." >&2
  exit 1
fi
echo "Built the web app in $out"
