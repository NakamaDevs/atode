#!/bin/sh
# Build the GitHub Pages site for contributors into <out>, or build/site.
# The pages are in site/, and scripts/site_build.py renders them. The fonts,
# the icon, and the screenshots stay in their own places in the repository,
# and this script copies them.
set -eu
cd "$(git rev-parse --show-toplevel)"
out=${1:-build/site}
fonts=packages/atode_theme/fonts
rm -rf "$out"
mkdir -p "$out/fonts" "$out/shots"
python3 scripts/site_build.py "$out"
cp site/fonts.css site/site.css "$out/"
cp "$fonts/Inter-Regular.ttf" "$fonts/Inter-Medium.ttf" "$fonts/Inter-SemiBold.ttf" "$fonts/OFL.txt" "$out/fonts/"
cp apps/chrome_extension/icon/atode.svg "$out/icon.svg"
cp docs/screenshots/web-signed-in-light.png "$out/shots/web-light.png"
cp docs/screenshots/web-signed-in-dark.png "$out/shots/web-dark.png"
