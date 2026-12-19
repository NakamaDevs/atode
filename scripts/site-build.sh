#!/bin/sh
# Build the GitHub Pages site for developers into <out>, or build/site.
# The pages are in site/. The fonts, the icon, and the screenshots stay in
# their own places in the repository, and this script copies them.
set -eu
cd "$(git rev-parse --show-toplevel)"
out=${1:-build/site}
fonts=packages/atode_theme/fonts
rm -rf "$out"
mkdir -p "$out/fonts" "$out/shots"
cp -R site/. "$out/"
cp "$fonts/Inter-Regular.ttf" "$fonts/Inter-Medium.ttf" "$fonts/Inter-SemiBold.ttf" "$fonts/OFL.txt" "$out/fonts/"
cp apps/chrome_extension/icon/atode.svg "$out/icon.svg"
cp docs/screenshots/desktop-links-light.png "$out/shots/desktop.png"
cp docs/screenshots/mobile-links-light.png "$out/shots/mobile.png"
