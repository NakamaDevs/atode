#!/bin/sh
# Build the Atode web app (M10-AC15).
#
# Compiles apps/web/web/main.dart with dart2js (-O2, no source map) and
# copies index.html and styles.css next to it. Writes to build/web/, or to
# the directory in ATODE_WEB_OUT (scripts/server-image.sh sets it). The
# result holds no .dart file, no source map, and no dart2js .deps file.
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/web/web
out=${ATODE_WEB_OUT:-build/web}
rm -rf "$out"
mkdir -p "$out"
dart compile js -O2 --no-source-maps --output "$out/main.dart.js" "$app/main.dart"
cp "$app/index.html" "$app/styles.css" "$out/"
rm -f "$out/main.dart.js.deps" "$out/main.dart.js.map"
for needed in index.html main.dart.js styles.css; do
  if [ ! -s "$out/$needed" ]; then
    echo "web-build.sh: $out/$needed is missing or empty." >&2
    exit 1
  fi
done
echo "Built the web app in $out"
