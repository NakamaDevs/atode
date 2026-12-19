#!/bin/sh
# Build the Atode admin app (#13), as scripts/web-build.sh builds the web app.
#
# Compiles apps/admin/web/main.dart with dart2js (-O2, no source map) and
# copies index.html and styles.css next to it. Writes to build/admin/, or to
# the directory in ATODE_ADMIN_OUT (scripts/server-image.sh sets it). The
# result holds no .dart file, no source map, and no dart2js .deps file.
set -eu
cd "$(git rev-parse --show-toplevel)"
app=apps/admin/web
out=${ATODE_ADMIN_OUT:-build/admin}
sh scripts/dart-packages-check.sh
rm -rf "$out"
mkdir -p "$out"
dart compile js -O2 --no-source-maps --output "$out/main.dart.js" "$app/main.dart"
cp "$app/index.html" "$app/styles.css" "$out/"
# The shared theme and Inter (GH-65).
sh scripts/web-theme-copy.sh "$out"
rm -f "$out/main.dart.js.deps" "$out/main.dart.js.map"
for needed in index.html main.dart.js styles.css atode.css; do
  if [ ! -s "$out/$needed" ]; then
    echo "admin-build.sh: $out/$needed is missing or empty." >&2
    exit 1
  fi
done
echo "Built the admin app in $out"
