#!/bin/sh
# Render the extension icon PNGs from the SVG source (M6-AC2).
#
# Writes apps/chrome_extension/web/icons/atode-<size>.png for each size, and
# the SHA-256 of the SVG next to the SVG, so a test can see a stale render.
set -eu
cd "$(git rev-parse --show-toplevel)"

svg=apps/chrome_extension/icon/atode.svg
out=apps/chrome_extension/web/icons
mkdir -p "$out"

for size in 16 32 48 128; do
  resvg --width "$size" --height "$size" "$svg" "$out/atode-$size.png"
done

if command -v sha256sum >/dev/null 2>&1; then
  (cd "$(dirname "$svg")" && sha256sum atode.svg) >"$svg.sha256.tmp"
else
  (cd "$(dirname "$svg")" && shasum -a 256 atode.svg) >"$svg.sha256.tmp"
fi
mv "$svg.sha256.tmp" "$svg.sha256"
echo "Rendered $out/atode-{16,32,48,128}.png from $svg."
