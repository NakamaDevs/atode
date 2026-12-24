#!/bin/sh
# Render the extension icon PNGs from the SVG sources (M6-AC2, GH131-AC2).
#
#   atode.svg      the default icon, to apps/chrome_extension/web/icons/
#   atode-dev.svg  the icon of an unpacked build, to
#                  apps/chrome_extension/icon/dev/
#
# Each folder gets atode-<size>.png for each size. The SHA-256 of each SVG
# goes next to the SVG, so a test can see a stale render.
set -eu
cd "$(git rev-parse --show-toplevel)"

icon=apps/chrome_extension/icon

render() {
  svg=$1
  out=$2
  mkdir -p "$out"
  for size in 16 32 48 128; do
    resvg --width "$size" --height "$size" "$icon/$svg" "$out/atode-$size.png"
  done
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "$icon" && sha256sum "$svg") >"$icon/$svg.sha256.tmp"
  else
    (cd "$icon" && shasum -a 256 "$svg") >"$icon/$svg.sha256.tmp"
  fi
  mv "$icon/$svg.sha256.tmp" "$icon/$svg.sha256"
  echo "Rendered $out/atode-{16,32,48,128}.png from $icon/$svg."
}

render atode.svg apps/chrome_extension/web/icons
render atode-dev.svg "$icon/dev"
